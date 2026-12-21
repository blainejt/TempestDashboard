// Tempest Dashboard
// FB Changed (20261220): created this file. It reads the official NOAA/NWS
// NEXRAD Level 2 Archive II volume files and draws the super-resolution base
// reflectivity at tilt 1 (the lowest elevation cut). The code has no new
// packages: the file uses the existing http and archive packages, and dart:io
// for the PNG compression.
//
// Source: NOAA Open Data Dissemination (NODD) bucket of NEXRAD Level 2 data.
// Format: NOAA/NWS WSR-88D Interface Control Document for Archive II and
// Message 31 (Digital Radial Data).

import 'dart:async';
import 'dart:convert';
// FB Changed (20261220): old import kept for history. TimeoutException comes
// from dart:async.
// import 'dart:io' show TimeoutException, ZLibCodec;
import 'dart:io' show ZLibCodec;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;

import '../../core/rate_limit.dart';
import 'nws_radar.dart';
import 'registry.dart';

/// The NOAA NODD S3 bucket that holds the public NEXRAD Level 2 archive.
const String nexradLevel2BucketUrl =
    'https://unidata-nexrad-level2.s3.amazonaws.com';

/// The user agent uses the Tempest Dashboard name, as the other clients do.
const String nexradLevel2UserAgent = 'TempestDashboard/1.0';

/// Limits that keep a bad or hostile file from using too much memory.
const int nexradMaxVolumeBytes = 40 * 1024 * 1024;
const int nexradMaxBlocks = 512;
const int nexradMaxBlockBytes = 8 * 1024 * 1024;
const int nexradMaxDecodedBytes = 64 * 1024 * 1024;
const int nexradMaxRadials = 20000;
const int nexradMaxGates = 4096;

/// The lowest elevation cut in a volume is tilt 1.
const int nexradTiltNumber = 1;

/// 900 px is the local radar frame width in this app.
const int nexradFrameWidth = 900;

class NexradLevel2Exception implements Exception {
  NexradLevel2Exception(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One volume file in the bucket. [timeUtc] comes from the file name.
class NexradVolumeRef {
  const NexradVolumeRef({
    required this.key,
    required this.station,
    required this.timeUtc,
  });

  final String key;
  final String station;
  final DateTime timeUtc;
}

final RegExp _volumeKeyPattern = RegExp(
  r'^(\d{4})/(\d{2})/(\d{2})/([A-Z0-9]{3,4})/([A-Z0-9]{3,4})(\d{8})_(\d{6})_V(\d{2})$',
);

/// Reads a bucket key such as 2026/12/20/KTLX/KTLX20261220_202647_V06.
/// Returns null when the key is not a Level 2 volume file.
NexradVolumeRef? parseNexradVolumeKey(String key) {
  final match = _volumeKeyPattern.firstMatch(key.trim());
  if (match == null) {
    return null;
  }
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final dirStation = match.group(4)!;
  final fileStation = match.group(5)!;
  if (dirStation != fileStation) {
    return null;
  }
  final date = match.group(6)!;
  final time = match.group(7)!;
  if (int.parse(date.substring(0, 4)) != year ||
      int.parse(date.substring(4, 6)) != month ||
      int.parse(date.substring(6, 8)) != day) {
    return null;
  }
  final hour = int.parse(time.substring(0, 2));
  final minute = int.parse(time.substring(2, 4));
  final second = int.parse(time.substring(4, 6));
  if (hour > 23 || minute > 59 || second > 59) {
    return null;
  }
  final when = DateTime.utc(year, month, day, hour, minute, second);
  if (when.year != year ||
      when.month != month ||
      when.day != day ||
      when.hour != hour ||
      when.minute != minute ||
      when.second != second) {
    return null;
  }
  return NexradVolumeRef(key: key.trim(), station: fileStation, timeUtc: when);
}

String _unescapeXml(String text) => text
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

/// Reads the S3 ListBucketResult XML and returns the volume files, oldest
/// first. A small pattern reader is enough for this fixed list format and
/// cannot resolve external entities.
List<NexradVolumeRef> nexradVolumeRefsFromListXml(String xml) {
  final refs = <NexradVolumeRef>[];
  final contents = RegExp(
    r'<Contents>(.*?)</Contents>',
    dotAll: true,
  ).allMatches(xml);
  for (final item in contents) {
    if (refs.length >= 2000) {
      break;
    }
    final body = item.group(1) ?? '';
    final keyMatch = RegExp(r'<Key>(.*?)</Key>', dotAll: true).firstMatch(body);
    if (keyMatch == null) {
      continue;
    }
    final ref = parseNexradVolumeKey(_unescapeXml(keyMatch.group(1) ?? ''));
    if (ref != null) {
      refs.add(ref);
    }
  }
  refs.sort((a, b) {
    final byTime = a.timeUtc.compareTo(b.timeUtc);
    return byTime != 0 ? byTime : a.key.compareTo(b.key);
  });
  return refs;
}

/// The list URL for one station and one UTC day.
String nexradListUrl({required String stationCode, required DateTime dayUtc}) {
  final code = stationCode.trim().toUpperCase();
  if (!RegExp(r'^[A-Z0-9]{3,4}$').hasMatch(code)) {
    throw NexradLevel2Exception('The radar code is not valid');
  }
  final day = dayUtc.toUtc();
  final y = day.year.toString().padLeft(4, '0');
  final m = day.month.toString().padLeft(2, '0');
  final d = day.day.toString().padLeft(2, '0');
  return '$nexradLevel2BucketUrl?list-type=2&prefix=$y/$m/$d/$code/'
      '&max-keys=1000';
}

/// Lists and downloads the official NEXRAD Level 2 volume files.
class NexradLevel2Client {
  NexradLevel2Client({http.Client? client, DateTime Function()? now})
    : _client = client ?? http.Client(),
      _now = now ?? (() => DateTime.now().toUtc());

  final http.Client _client;
  final DateTime Function() _now;

  /// The newest volume file for the station. It looks at today and yesterday
  /// in UTC, because shortly after midnight the newest file is from yesterday.
  /// Returns null when the bucket has no file for the station.
  Future<NexradVolumeRef?> latestVolumeRef(String stationCode) async {
    final code = stationCode.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{3,4}$').hasMatch(code)) {
      throw NexradLevel2Exception('The radar code is not valid');
    }
    final now = _now().toUtc();
    final today = DateTime.utc(now.year, now.month, now.day);
    for (var daysBack = 0; daysBack < 2; daysBack++) {
      final day = today.subtract(Duration(days: daysBack));
      final refs = await _listDay(code, day);
      if (refs.isNotEmpty) {
        return refs.last;
      }
    }
    return null;
  }

  Future<List<NexradVolumeRef>> _listDay(String code, DateTime day) async {
    final uri = Uri.parse(nexradListUrl(stationCode: code, dayUtc: day));
    final response = await _client
        .get(
          uri,
          headers: const <String, String>{
            'User-Agent': nexradLevel2UserAgent,
            'Accept': 'application/xml',
          },
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 429) {
      throw RateLimited(
        'The NEXRAD Level 2 list asked us to slow down',
        retryAfterFrom(response),
      );
    }
    if (response.statusCode != 200) {
      throw NexradLevel2Exception(
        'The NEXRAD Level 2 list returned HTTP ${response.statusCode}',
      );
    }
    final String text;
    try {
      text = utf8.decode(response.bodyBytes);
    } on FormatException {
      throw NexradLevel2Exception('The NEXRAD Level 2 list is not text');
    }
    return nexradVolumeRefsFromListXml(text)
        .where((ref) => ref.station == code)
        .toList(growable: false);
  }

  /// Downloads one volume file. The size is capped before the bytes are kept.
  Future<Uint8List> fetchVolume(
    NexradVolumeRef ref, {
    int maxBytes = nexradMaxVolumeBytes,
  }) async {
    final uri = Uri.parse('$nexradLevel2BucketUrl/${ref.key}');
    final request = http.Request('GET', uri)
      ..headers['User-Agent'] = nexradLevel2UserAgent;
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 429) {
      await response.stream.drain<void>();
      throw RateLimited(
        'The NEXRAD Level 2 download asked us to slow down',
        retryAfterFrom(response),
      );
    }
    if (response.statusCode != 200) {
      await response.stream.drain<void>();
      throw NexradLevel2Exception(
        'The NEXRAD Level 2 download returned HTTP ${response.statusCode}',
      );
    }
    final length = response.contentLength;
    if (length != null && length > maxBytes) {
      await response.stream.drain<void>();
      throw NexradLevel2Exception('The NEXRAD Level 2 file is too large');
    }
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 60),
      )) {
        builder.add(chunk);
        if (builder.length > maxBytes) {
          throw NexradLevel2Exception('The NEXRAD Level 2 file is too large');
        }
      }
    } on TimeoutException {
      throw NexradLevel2Exception('The NEXRAD Level 2 download timed out');
    }
    final bytes = builder.takeBytes();
    if (bytes.isEmpty) {
      throw NexradLevel2Exception('The NEXRAD Level 2 file is empty');
    }
    return bytes;
  }

  void close() {
    try {
      _client.close();
    } catch (_) {
      // A closed client is not an error.
    }
  }
}

/// One radial (half degree beam) of the reflectivity tilt.
class NexradRadial {
  const NexradRadial({
    required this.azimuthDeg,
    required this.elevationDeg,
    required this.elevationNumber,
    required this.wordSize,
    required this.firstGateMeters,
    required this.gateSpacingMeters,
    required this.scale,
    required this.offset,
    required this.data,
  });

  final double azimuthDeg;
  final double elevationDeg;
  final int elevationNumber;

  /// 8 or 16 bits for each gate value.
  final int wordSize;

  /// Distance from the radar to the centre of the first gate, in metres.
  final int firstGateMeters;
  final int gateSpacingMeters;

  /// dBZ = (raw - offset) / scale.
  final double scale;
  final double offset;

  /// Raw gate values, big endian for 16 bit gates.
  final Uint8List data;

  int get gateCount => wordSize == 16 ? data.length ~/ 2 : data.length;
}

/// The reflectivity data of one elevation cut (tilt), with the site position.
class NexradTilt {
  const NexradTilt({
    required this.elevationNumber,
    required this.elevationDeg,
    required this.radials,
    required this.radarLatitude,
    required this.radarLongitude,
  });

  final int elevationNumber;

  /// Average elevation angle of the radials, in degrees.
  final double elevationDeg;

  /// The radials, sorted by azimuth from 0 to 360 degrees.
  final List<NexradRadial> radials;
  final double radarLatitude;
  final double radarLongitude;
}

/// Decodes the Archive II volume and returns the super-resolution base
/// reflectivity at tilt 1. If tilt 1 has too few radials, the lowest cut with
/// at least 180 radials is used, so a partial scan still shows something.
NexradTilt decodeNexradLevel2Tilt1(Uint8List bytes) {
  if (bytes.length < 24) {
    throw NexradLevel2Exception('The NEXRAD Level 2 file is too short');
  }
  final magic = String.fromCharCodes(bytes.sublist(0, 4));
  if (magic != 'AR2V') {
    throw NexradLevel2Exception('The file is not a NEXRAD Level 2 archive');
  }
  final bd = ByteData.sublistView(bytes);
  final byElevation = <int, List<NexradRadial>>{};
  var blockCount = 0;
  var decodedBytes = 0;
  var radialCount = 0;
  double? radarLat;
  double? radarLon;

  var pos = 24;
  while (pos + 4 <= bytes.length && blockCount < nexradMaxBlocks) {
    final size = bd.getInt32(pos);
    final length = size < 0 ? -size : size;
    if (length <= 0) {
      break;
    }
    if (length > nexradMaxBlockBytes) {
      throw NexradLevel2Exception('A NEXRAD Level 2 data block is too large');
    }
    if (pos + 4 + length > bytes.length) {
      // A short last block can happen when a download was cut. Stop there if
      // some data was already read.
      break;
    }
    blockCount++;
    final List<int> decoded;
    try {
      decoded = BZip2Decoder().decodeBytes(
        Uint8List.sublistView(bytes, pos + 4, pos + 4 + length),
      );
    } catch (_) {
      throw NexradLevel2Exception('A NEXRAD Level 2 data block is damaged');
    }
    pos += 4 + length;
    decodedBytes += decoded.length;
    if (decoded.length > nexradMaxBlockBytes ||
        decodedBytes > nexradMaxDecodedBytes) {
      throw NexradLevel2Exception('The NEXRAD Level 2 data is too large');
    }
    final block = Uint8List.fromList(decoded);
    if (block.length < 28) {
      continue;
    }
    final view = ByteData.sublistView(block);
    var p = 0;
    var sawOtherElevation = false;
    while (p + 28 <= block.length) {
      // The tail of a block is padded with zero bytes.
      var allZero = true;
      for (var i = p; i < p + 28 && i < block.length; i++) {
        if (block[i] != 0) {
          allZero = false;
          break;
        }
      }
      if (allZero) {
        break;
      }
      final halfWords = view.getUint16(p + 12);
      final type = block[p + 15];
      final total = type == 31
          ? 12 + halfWords * 2
          : math.max(12 + halfWords * 2, 2432);
      if (total <= 0 || p + total > block.length) {
        break;
      }
      if (type == 31) {
        final m = p + 12 + 16;
        if (m + 72 <= p + total) {
          final message = _parseMessage31(
            block,
            view,
            m,
            messageEnd: p + total,
            radialCount: radialCount,
          );
          if (message != null) {
            if (radarLat == null &&
                message.radarLatitude != null &&
                message.radarLongitude != null) {
              radarLat = message.radarLatitude;
              radarLon = message.radarLongitude;
            }
            if (message.radial != null) {
              radialCount++;
              final elevation = message.radial!.elevationNumber;
              if (elevation != nexradTiltNumber) {
                sawOtherElevation = true;
              }
              (byElevation[elevation] ??= <NexradRadial>[]).add(
                message.radial!,
              );
            }
          }
        }
      }
      p += total;
    }
    // The volume lists the elevation cuts in order. Tilt 1 is complete as
    // soon as the next cut starts, so the higher cuts are not decoded. This
    // keeps the decode short on a Pi.
    if (sawOtherElevation &&
        (byElevation[nexradTiltNumber]?.length ?? 0) >= 180) {
      break;
    }
  }
  if (byElevation.isEmpty) {
    throw NexradLevel2Exception('The NEXRAD Level 2 file has no radar data');
  }
  final elevationNumber = _chooseElevation(byElevation);
  final radials =
      byElevation[elevationNumber]!
          .where((radial) => radial.gateCount > 0)
          .toList()
        ..sort((a, b) => a.azimuthDeg.compareTo(b.azimuthDeg));
  if (radials.isEmpty) {
    throw NexradLevel2Exception('The NEXRAD Level 2 file has no radar data');
  }
  if (radarLat == null || radarLon == null) {
    throw NexradLevel2Exception(
      'The NEXRAD Level 2 file has no radar site position',
    );
  }
  var sum = 0.0;
  for (final radial in radials) {
    sum += radial.elevationDeg;
  }
  return NexradTilt(
    elevationNumber: elevationNumber,
    elevationDeg: sum / radials.length,
    radials: List<NexradRadial>.unmodifiable(radials),
    radarLatitude: radarLat,
    radarLongitude: radarLon,
  );
}

int _chooseElevation(Map<int, List<NexradRadial>> byElevation) {
  final sorted = byElevation.keys.toList()..sort();
  // Prefer tilt 1 when it has at least half of the 360 radials.
  if ((byElevation[nexradTiltNumber]?.length ?? 0) >= 180) {
    return nexradTiltNumber;
  }
  for (final number in sorted) {
    if ((byElevation[number]?.length ?? 0) >= 180) {
      return number;
    }
  }
  return sorted.first;
}

class _ParsedMessage {
  const _ParsedMessage({this.radial, this.radarLatitude, this.radarLongitude});

  final NexradRadial? radial;
  final double? radarLatitude;
  final double? radarLongitude;
}

_ParsedMessage? _parseMessage31(
  Uint8List block,
  ByteData view,
  int m, {
  required int messageEnd,
  required int radialCount,
}) {
  if (radialCount >= nexradMaxRadials) {
    throw NexradLevel2Exception('The NEXRAD Level 2 file has too many radials');
  }
  final elevationNumber = block[m + 22];
  final elevationDeg = view.getFloat32(m + 24);
  final azimuthDeg = view.getFloat32(m + 12);
  if (!elevationDeg.isFinite ||
      elevationDeg < -1.0 ||
      elevationDeg > 90.0 ||
      !azimuthDeg.isFinite) {
    return null;
  }
  var azimuth = azimuthDeg % 360.0;
  if (azimuth < 0.0) {
    azimuth += 360.0;
  }

  double? radarLat;
  double? radarLon;
  final volPtr = view.getInt32(m + 32);
  if (volPtr > 0) {
    final r = m + volPtr;
    if (r + 16 <= messageEnd &&
        block[r] == 0x52 &&
        String.fromCharCodes(block.sublist(r + 1, r + 4)) == 'VOL') {
      final lat = view.getFloat32(r + 8);
      final lon = view.getFloat32(r + 12);
      if (lat.isFinite &&
          lon.isFinite &&
          lat >= -90.0 &&
          lat <= 90.0 &&
          lon >= -180.0 &&
          lon <= 180.0) {
        radarLat = lat;
        radarLon = lon;
      }
    }
  }

  NexradRadial? radial;
  final refPtr = view.getInt32(m + 44);
  if (refPtr > 0) {
    final r = m + refPtr;
    if (r + 28 <= messageEnd &&
        block[r] == 0x44 &&
        String.fromCharCodes(block.sublist(r + 1, r + 4)) == 'REF') {
      final wordSize = block[r + 19];
      final scale = view.getFloat32(r + 20);
      final offset = view.getFloat32(r + 24);
      final gates = view.getUint16(r + 8);
      final firstGate = view.getInt16(r + 10);
      final gateSpacing = view.getInt16(r + 12);
      if ((wordSize == 8 || wordSize == 16) &&
          gates > 0 &&
          gates <= nexradMaxGates &&
          scale.isFinite &&
          scale.abs() > 1e-9 &&
          offset.isFinite &&
          firstGate >= 0 &&
          gateSpacing > 0) {
        final dataLength = wordSize == 16 ? gates * 2 : gates;
        if (r + 28 + dataLength <= messageEnd) {
          final data = Uint8List.fromList(
            block.sublist(r + 28, r + 28 + dataLength),
          );
          radial = NexradRadial(
            azimuthDeg: azimuth,
            elevationDeg: elevationDeg,
            elevationNumber: elevationNumber,
            wordSize: wordSize,
            firstGateMeters: firstGate,
            gateSpacingMeters: gateSpacing,
            scale: scale,
            offset: offset,
            data: data,
          );
        }
      }
    }
  }
  if (radial == null && radarLat == null) {
    return null;
  }
  return _ParsedMessage(
    radial: radial,
    radarLatitude: radarLat,
    radarLongitude: radarLon,
  );
}

/// The colour stops of the NWS super-resolution reflectivity legend, in dBZ.
/// They were read from the official NWS GeoServer legend image for the
/// {station}_sr_bref layer. Values below 5 dBZ are not drawn.
const List<double> nexradRampDbz = <double>[
  5.0,
  10.4,
  15.8,
  21.2,
  26.5,
  31.9,
  34.6,
  37.3,
  40.0,
  42.7,
  45.4,
  48.1,
  50.8,
  53.5,
  56.2,
  58.9,
  61.5,
  64.2,
  66.9,
  69.6,
  72.3,
  75.0,
];

const List<int> nexradRampRgb = <int>[
  0x4B64A1,
  0x5798C2,
  0x55CBAD,
  0x20D639,
  0x0B9C10,
  0x09690A,
  0x498006,
  0xBFBF02,
  0xF9D60C,
  0xEFBF22,
  0xEFB222,
  0xF9B10B,
  0xE70404,
  0xBA0C0C,
  0xA50B0C,
  0xAD0404,
  0xF8DBFE,
  0xEA98FD,
  0xEA74FC,
  0xF774FE,
  0x9600F1,
  0x6E00DD,
];

/// The RGB colour for a reflectivity value in dBZ. Null means no colour: the
/// echo is below 5 dBZ and stays transparent.
int? reflectivityColorRgb(double dbz) {
  if (!dbz.isFinite || dbz < nexradRampDbz.first) {
    return null;
  }
  if (dbz >= nexradRampDbz.last) {
    return nexradRampRgb.last;
  }
  for (var i = 0; i < nexradRampDbz.length - 1; i++) {
    final low = nexradRampDbz[i];
    final high = nexradRampDbz[i + 1];
    if (dbz <= high) {
      final span = high - low;
      final t = span <= 0 ? 0.0 : (dbz - low) / span;
      return _mixRgb(nexradRampRgb[i], nexradRampRgb[i + 1], t);
    }
  }
  return nexradRampRgb.last;
}

int _mixRgb(int a, int b, double t) {
  final ar = (a >> 16) & 0xFF;
  final ag = (a >> 8) & 0xFF;
  final ab = a & 0xFF;
  final br = (b >> 16) & 0xFF;
  final bg = (b >> 8) & 0xFF;
  final bb = b & 0xFF;
  final r = (ar + (br - ar) * t).round().clamp(0, 255);
  final g = (ag + (bg - ag) * t).round().clamp(0, 255);
  final bl = (ab + (bb - ab) * t).round().clamp(0, 255);
  return (r << 16) | (g << 8) | bl;
}

// A lookup table in 0.05 dBZ steps makes the pixel loop fast on a Pi.
const double _lutLow = 5.0;
const double _lutStep = 0.05;
const int _lutSize = 1401; // 5.00 to 75.00 dBZ
final Uint32List _reflectivityLut = _buildReflectivityLut();

Uint32List _buildReflectivityLut() {
  final table = Uint32List(_lutSize);
  for (var i = 0; i < _lutSize; i++) {
    final dbz = _lutLow + i * _lutStep;
    final rgb = reflectivityColorRgb(dbz);
    // FB Changed (20261220): old line kept for history. The null-aware
    // operator does the same work.
    // table[i] = rgb == null ? 0xFFFFFFFF : rgb;
    table[i] = rgb ?? 0xFFFFFFFF;
  }
  return table;
}

/// Draws the reflectivity echo as a transparent RGBA image for [bounds].
/// Each pixel is placed with the radar's own range and azimuth, so the echo is
/// in the right place on the map box. Pixels without echo stay fully clear.
Uint8List renderNexradReflectivityRgba({
  required NexradTilt tilt,
  required LatLngBounds bounds,
  required int width,
  required int height,
}) {
  if (width <= 0 || height <= 0 || width > 4096 || height > 4096) {
    throw NexradLevel2Exception('The radar image size is not valid');
  }
  final south = bounds.south;
  final west = bounds.west;
  final north = bounds.north;
  final east = bounds.east;
  if (!south.isFinite ||
      !west.isFinite ||
      !north.isFinite ||
      !east.isFinite ||
      north <= south ||
      east <= west ||
      north - south > 90.0 ||
      east - west > 90.0) {
    throw NexradLevel2Exception('The radar map box is not valid');
  }
  final radials = tilt.radials;
  if (radials.isEmpty) {
    return Uint8List(width * height * 4);
  }
  final rgba = Uint8List(width * height * 4);

  // One radial per 0.1 degree azimuth bin, so each pixel needs only a table
  // lookup. The radials are already sorted by azimuth.
  const binCount = 3600;
  final binRadial = Int32List(binCount);
  final azimuths = Float64List(radials.length);
  for (var i = 0; i < radials.length; i++) {
    azimuths[i] = radials[i].azimuthDeg;
  }
  for (var bin = 0; bin < binCount; bin++) {
    final bearing = (bin + 0.5) * 0.1;
    binRadial[bin] = _nearestRadial(azimuths, bearing);
  }

  final latStep = (north - south) / height;
  final lonStep = (east - west) / width;
  final radarLat = tilt.radarLatitude;
  final radarLon = tilt.radarLongitude;
  final cosLat = math.cos(radarLat * math.pi / 180.0).abs().clamp(0.01, 1.0);
  const kmPerDegree = 111.32;
  final kmPerLon = kmPerDegree * cosLat;
  const radToDeg = 180.0 / math.pi;

  for (var y = 0; y < height; y++) {
    final lat = north - (y + 0.5) * latStep;
    final dy = (lat - radarLat) * kmPerDegree;
    final rowStart = y * width * 4;
    for (var x = 0; x < width; x++) {
      final lon = west + (x + 0.5) * lonStep;
      final dx = (lon - radarLon) * kmPerLon;
      final rangeKm = math.sqrt(dx * dx + dy * dy);
      var bearing = math.atan2(dx, dy) * radToDeg;
      if (bearing < 0.0) {
        bearing += 360.0;
      }
      var bin = (bearing * 10.0).floor();
      if (bin < 0) {
        bin = 0;
      } else if (bin >= binCount) {
        bin = binCount - 1;
      }
      final radial = radials[binRadial[bin]];
      final centerMeters = rangeKm * 1000.0;
      final gate =
          ((centerMeters - radial.firstGateMeters) / radial.gateSpacingMeters)
              .floor();
      if (gate < 0 || gate >= radial.gateCount) {
        continue;
      }
      final int raw;
      if (radial.wordSize == 16) {
        final i = gate * 2;
        raw = (radial.data[i] << 8) | radial.data[i + 1];
      } else {
        raw = radial.data[gate];
      }
      // 0 is below threshold and 1 is range folded. Both stay clear.
      if (raw <= 1) {
        continue;
      }
      final dbz = (raw - radial.offset) / radial.scale;
      if (!dbz.isFinite || dbz < _lutLow) {
        continue;
      }
      var lutIndex = ((dbz - _lutLow) / _lutStep).round();
      if (lutIndex < 0) {
        lutIndex = 0;
      } else if (lutIndex >= _lutSize) {
        lutIndex = _lutSize - 1;
      }
      final rgb = _reflectivityLut[lutIndex];
      if (rgb == 0xFFFFFFFF) {
        continue;
      }
      final i = rowStart + x * 4;
      rgba[i] = (rgb >> 16) & 0xFF;
      rgba[i + 1] = (rgb >> 8) & 0xFF;
      rgba[i + 2] = rgb & 0xFF;
      rgba[i + 3] = 0xFF;
    }
  }
  return rgba;
}

int _nearestRadial(Float64List azimuths, double bearing) {
  var low = 0;
  var high = azimuths.length;
  while (low < high) {
    final mid = (low + high) >> 1;
    if (azimuths[mid] < bearing) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  final count = azimuths.length;
  final after = low % count;
  final before = (low - 1 + count) % count;
  final afterDiff = _angleDiff(azimuths[after], bearing);
  final beforeDiff = _angleDiff(azimuths[before], bearing);
  return beforeDiff <= afterDiff ? before : after;
}

double _angleDiff(double a, double b) {
  var diff = (a - b).abs() % 360.0;
  if (diff > 180.0) {
    diff = 360.0 - diff;
  }
  return diff;
}

final Uint32List _crcTable = _buildCrcTable();

Uint32List _buildCrcTable() {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      if ((c & 1) != 0) {
        c = 0xEDB88320 ^ (c >> 1);
      } else {
        c = c >> 1;
      }
    }
    table[n] = c & 0xFFFFFFFF;
  }
  return table;
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

void _writeChunk(BytesBuilder out, String type, List<int> data) {
  final typeBytes = ascii.encode(type);
  final header = ByteData(4)..setUint32(0, data.length);
  final footer = ByteData(4)
    ..setUint32(0, _crc32(<int>[...typeBytes, ...data]));
  out.add(header.buffer.asUint8List());
  out.add(typeBytes);
  out.add(data);
  out.add(footer.buffer.asUint8List());
}

/// Encodes RGBA pixels as a PNG file with the standard zlib compression.
Uint8List encodePngRgba(Uint8List rgba, int width, int height) {
  if (width <= 0 || height <= 0 || rgba.length != width * height * 4) {
    throw NexradLevel2Exception('The radar image size is not valid');
  }
  final stride = width * 4;
  final raw = Uint8List((stride + 1) * height);
  for (var y = 0; y < height; y++) {
    // Filter type 0 (none) for each row.
    raw[y * (stride + 1)] = 0;
    raw.setRange(
      y * (stride + 1) + 1,
      y * (stride + 1) + 1 + stride,
      rgba,
      y * stride,
    );
  }
  final compressed = ZLibCodec(level: 6).encode(raw);
  final out = BytesBuilder(copy: false);
  out.add(const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  final ihdr = ByteData(13);
  ihdr.setUint32(0, width);
  ihdr.setUint32(4, height);
  ihdr.setUint8(8, 8); // bit depth
  ihdr.setUint8(9, 6); // colour type RGBA
  ihdr.setUint8(10, 0); // compression
  ihdr.setUint8(11, 0); // filter
  ihdr.setUint8(12, 0); // interlace
  _writeChunk(out, 'IHDR', ihdr.buffer.asUint8List());
  _writeChunk(out, 'IDAT', compressed);
  _writeChunk(out, 'IEND', const <int>[]);
  return out.takeBytes();
}

/// The request for one radar frame that runs in a background isolate.
class NexradRenderRequest {
  const NexradRenderRequest({
    required this.key,
    required this.bytes,
    required this.south,
    required this.west,
    required this.north,
    required this.east,
    required this.width,
    required this.height,
  });

  final String key;
  final Uint8List bytes;
  final double south;
  final double west;
  final double north;
  final double east;
  final int width;
  final int height;
}

/// The decoded and drawn radar frame.
class NexradRenderResult {
  const NexradRenderResult({
    required this.pngBytes,
    required this.scanUtc,
    required this.radarLatitude,
    required this.radarLongitude,
    required this.elevationNumber,
    required this.elevationDeg,
    required this.radialCount,
  });

  final Uint8List pngBytes;
  final DateTime scanUtc;
  final double radarLatitude;
  final double radarLongitude;
  final int elevationNumber;
  final double elevationDeg;
  final int radialCount;
}

/// Decodes and draws one tilt 1 frame. This is a top level function, so the
/// controller can run it with Isolate.run and keep the screen smooth.
NexradRenderResult decodeAndRenderNexradTilt1(NexradRenderRequest request) {
  final tilt = decodeNexradLevel2Tilt1(request.bytes);
  final rgba = renderNexradReflectivityRgba(
    tilt: tilt,
    bounds: LatLngBounds(
      south: request.south,
      west: request.west,
      north: request.north,
      east: request.east,
    ),
    width: request.width,
    height: request.height,
  );
  final png = encodePngRgba(rgba, request.width, request.height);
  final scan =
      parseNexradVolumeKey(request.key)?.timeUtc ?? DateTime.now().toUtc();
  return NexradRenderResult(
    pngBytes: png,
    scanUtc: scan,
    radarLatitude: tilt.radarLatitude,
    radarLongitude: tilt.radarLongitude,
    elevationNumber: tilt.elevationNumber,
    elevationDeg: tilt.elevationDeg,
    radialCount: tilt.radials.length,
  );
}

/// Builds the local radar source for one station. The adapter name
/// `nexrad-l2` tells the controller to download and draw the official Level 2
/// file itself, not to ask an image server for a picture.
SourceSpec nexradLevel2SourceFor(RadarSite site, LatLng point) {
  final code = site.id.replaceAll(RegExp('[^A-Z0-9]'), '');
  if (code.isEmpty) {
    throw NexradLevel2Exception('The NWS station has no usable code');
  }
  final lower = code.toLowerCase();
  return SourceSpec(
    id: 'noaa_l2_$lower',
    kind: 'radar',
    name: 'NOAA/NWS $code NEXRAD Level 2 (super resolution, tilt 1)',
    adapter: 'nexrad-l2',
    enabled: true,
    // Centre the local view on the owner's station, not on the radar dish.
    bounds: LatLngBounds(
      south: (point.latitude - 2.4).clamp(-85, 85),
      west: point.longitude - 3.2,
      north: (point.latitude + 2.4).clamp(-85, 85),
      east: point.longitude + 3.2,
    ),
    attribution:
        'NOAA/NWS $code NEXRAD Level 2 super-resolution reflectivity tilt 1',
    licence: 'Public domain',
    licenceUrl: 'https://www.weather.gov/disclaimer',
    refreshSeconds: 300,
    frames: 1,
  );
}
