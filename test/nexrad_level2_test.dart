// Tempest Dashboard
// FB Changed (20261220): tests for the NEXRAD Level 2 reader. They build a
// small Archive II file with Message 31 records in bzip2 blocks and check the
// key parser, the tilt 1 choice, the colour ramp, the drawing and the PNG
// writer. No network call is made.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/data/sources/nexrad_level2.dart';
import 'package:tempest_dashboard/data/sources/nws_radar.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';

const double _radarLat = 35.3333;
const double _radarLon = -97.2778;

/// Wraps the decompressed LDM blocks in the 24 byte Archive II header and the
/// four byte block lengths, and compresses each block with bzip2.
Uint8List _buildVolume(List<Uint8List> blocks) {
  final out = BytesBuilder();
  final header = Uint8List(24);
  header.setRange(0, 4, 'AR2V'.codeUnits);
  header.setRange(4, 8, '0006'.codeUnits);
  out.add(header);
  for (final block in blocks) {
    final compressed = BZip2Encoder().encode(block);
    final size = ByteData(4)..setInt32(0, compressed.length);
    out.add(size.buffer.asUint8List());
    out.add(compressed);
  }
  return out.takeBytes();
}

/// Builds one 256 byte decompressed LDM block that holds a single Message 31
/// radial with a VOL block and a REF block. The layout follows the offsets
/// checked against the official NOAA/NWS Interface Control Document.
Uint8List _message31({
  required int elevationNumber,
  required double elevationDeg,
  required double azimuthDeg,
  required Map<int, int> gateValues,
  int gateCount = 16,
  int firstGate = 2125,
  int gateSpacing = 250,
  int wordSize = 8,
  double scale = 2.0,
  double offset = 66.0,
}) {
  const total = 256;
  const m = 28;
  final block = Uint8List(total);
  final view = ByteData.sublistView(block);
  // Message header: half word size at offset 12, type 31 at offset 15.
  view.setUint16(12, (total - 12) ~/ 2);
  block[15] = 31;
  // Message 31 header at offset m.
  view.setUint16(m + 10, (azimuthDeg * 10).round());
  view.setFloat32(m + 12, azimuthDeg);
  block[m + 22] = elevationNumber;
  view.setFloat32(m + 24, elevationDeg);
  view.setUint16(m + 30, 2);
  view.setInt32(m + 32, 72); // VOL block offset from m
  view.setInt32(m + 44, 96); // REF block offset from m
  // VOL block: 'R' + 'VOL', site latitude and longitude.
  final vol = m + 72;
  block[vol] = 0x52;
  block.setRange(vol + 1, vol + 4, 'VOL'.codeUnits);
  view.setFloat32(vol + 8, _radarLat);
  view.setFloat32(vol + 12, _radarLon);
  // REF block: 'D' + 'REF', gate data header and the gate values.
  final ref = m + 96;
  block[ref] = 0x44;
  block.setRange(ref + 1, ref + 4, 'REF'.codeUnits);
  view.setUint16(ref + 8, gateCount);
  view.setInt16(ref + 10, firstGate);
  view.setInt16(ref + 12, gateSpacing);
  block[ref + 19] = wordSize;
  view.setFloat32(ref + 20, scale);
  view.setFloat32(ref + 24, offset);
  for (final entry in gateValues.entries) {
    if (entry.key >= 0 && entry.key < gateCount) {
      block[ref + 28 + entry.key] = entry.value & 0xFF;
    }
  }
  return block;
}

Uint8List _joinMessages(List<Uint8List> messages) {
  final out = BytesBuilder();
  for (final message in messages) {
    out.add(message);
  }
  return out.takeBytes();
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 1) != 0 ? (0xEDB88320 ^ (crc >> 1)) : (crc >> 1);
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

void main() {
  test('the volume key parser reads valid keys and rejects bad keys', () {
    final ref = parseNexradVolumeKey('2026/12/20/KTLX/KTLX20261220_202647_V06');
    expect(ref, isNotNull);
    expect(ref!.station, 'KTLX');
    expect(ref.key, '2026/12/20/KTLX/KTLX20261220_202647_V06');
    expect(ref.timeUtc, DateTime.utc(2026, 12, 20, 20, 26, 47));
    expect(
      parseNexradVolumeKey('2026/12/20/KTLX/KTLX20261320_202647_V06'),
      isNull,
    );
    expect(
      parseNexradVolumeKey('2026/12/20/KTLX/KFDR20261220_202647_V06'),
      isNull,
    );
    expect(
      parseNexradVolumeKey('2026/12/20/KTLX/KTLX20261220_202647_V6'),
      isNull,
    );
    expect(parseNexradVolumeKey('not a key'), isNull);
    expect(
      parseNexradVolumeKey('2026/12/20/KTLX/KTLX20261220_256047_V06'),
      isNull,
    );
  });

  test('the S3 list XML parser returns the volumes oldest first', () {
    const xml = '''
<?xml version="1.0" encoding="UTF-8"?>
<ListBucketResult>
  <Contents><Key>2026/12/20/KTLX/KTLX20261220_202034_V06</Key></Contents>
  <Contents><Key>2026/12/20/KTLX/notes.txt</Key></Contents>
  <Contents><Key>2026/12/20/KTLX/KTLX20261220_202715_V06</Key></Contents>
  <Contents><Key>2026/12/20/KTLX/KTLX20261220_201301_V06</Key></Contents>
</ListBucketResult>
''';
    final refs = nexradVolumeRefsFromListXml(xml);
    expect(refs.length, 3);
    expect(refs.map((ref) => ref.key), <String>[
      '2026/12/20/KTLX/KTLX20261220_201301_V06',
      '2026/12/20/KTLX/KTLX20261220_202034_V06',
      '2026/12/20/KTLX/KTLX20261220_202715_V06',
    ]);
  });

  test('the list URL names the station day prefix', () {
    final url = nexradListUrl(
      stationCode: 'ktlx',
      dayUtc: DateTime.utc(2026, 12, 20, 23, 30),
    );
    expect(
      url,
      'https://unidata-nexrad-level2.s3.amazonaws.com'
      '?list-type=2&prefix=2026/12/20/KTLX/&max-keys=1000',
    );
    expect(
      () => nexradListUrl(stationCode: 'K-TLX', dayUtc: DateTime.utc(2026)),
      throwsA(isA<NexradLevel2Exception>()),
    );
  });

  test('the local radar source names NEXRAD Level 2 tilt 1', () {
    const point = LatLng(35.66586, -97.50613);
    final source = nexradLevel2SourceFor(
      const RadarSite(
        id: 'KTLX',
        name: 'Oklahoma City',
        latitude: 35.3331,
        longitude: -97.2778,
      ),
      point,
    );
    expect(source.id, 'noaa_l2_ktlx');
    expect(source.adapter, 'nexrad-l2');
    expect(source.refreshSeconds, 300);
    expect(source.frames, 1);
    expect(source.licence, 'Public domain');
    expect(
      source.attribution,
      contains('super-resolution reflectivity tilt 1'),
    );
    expect(source.bounds, isNotNull);
    expect(source.bounds!.contains(point), isTrue);
  });

  test('the colour ramp hides echoes below 5 dBZ and follows the stops', () {
    expect(reflectivityColorRgb(4.99), isNull);
    expect(reflectivityColorRgb(-10.0), isNull);
    expect(reflectivityColorRgb(double.nan), isNull);
    expect(reflectivityColorRgb(5.0), 0x4B64A1);
    expect(reflectivityColorRgb(34.6), 0x498006);
    expect(reflectivityColorRgb(37.3), 0xBFBF02);
    expect(reflectivityColorRgb(50.8), 0xE70404);
    expect(reflectivityColorRgb(75.0), 0x6E00DD);
    expect(reflectivityColorRgb(90.0), 0x6E00DD);
    // A value halfway between two stops is between their colours.
    final low = reflectivityColorRgb(45.4)!;
    final high = reflectivityColorRgb(48.1)!;
    final mid = reflectivityColorRgb(46.75)!;
    final midRed = (mid >> 16) & 0xFF;
    expect(midRed, greaterThanOrEqualTo((low >> 16) & 0xFF));
    expect(midRed, lessThanOrEqualTo((high >> 16) & 0xFF));
  });

  test('the decoder reads tilt 1 radials and the drawing maps echo pixels', () {
    final block = _joinMessages(<Uint8List>[
      _message31(
        elevationNumber: 1,
        elevationDeg: 0.5,
        azimuthDeg: 0.0,
        gateValues: <int, int>{12: 106},
      ),
      _message31(
        elevationNumber: 1,
        elevationDeg: 0.5,
        azimuthDeg: 90.0,
        gateValues: <int, int>{8: 126},
      ),
      _message31(
        elevationNumber: 1,
        elevationDeg: 0.5,
        azimuthDeg: 180.0,
        gateValues: <int, int>{12: 1},
      ),
      _message31(
        elevationNumber: 1,
        elevationDeg: 0.5,
        azimuthDeg: 270.0,
        gateValues: <int, int>{8: 46, 12: 106},
      ),
      _message31(
        elevationNumber: 2,
        elevationDeg: 1.5,
        azimuthDeg: 45.0,
        gateValues: <int, int>{12: 126},
      ),
    ]);
    final file = _buildVolume(<Uint8List>[block]);
    final tilt = decodeNexradLevel2Tilt1(file);
    expect(tilt.elevationNumber, 1);
    expect(tilt.elevationDeg, closeTo(0.5, 1e-6));
    expect(tilt.radials.length, 4);
    expect(tilt.radarLatitude, closeTo(_radarLat, 1e-4));
    expect(tilt.radarLongitude, closeTo(_radarLon, 1e-4));
    expect(tilt.radials.map((radial) => radial.azimuthDeg), <double>[
      0.0,
      90.0,
      180.0,
      270.0,
    ]);
    expect(tilt.radials.first.gateCount, 16);
    expect(tilt.radials.first.firstGateMeters, 2125);
    expect(tilt.radials.first.gateSpacingMeters, 250);
    expect(tilt.radials.first.scale, 2.0);
    expect(tilt.radials.first.offset, 66.0);

    const width = 21;
    const height = 21;
    final bounds = LatLngBounds(
      south: _radarLat - 0.05,
      west: _radarLon - 0.05,
      north: _radarLat + 0.05,
      east: _radarLon + 0.05,
    );
    final rgba = renderNexradReflectivityRgba(
      tilt: tilt,
      bounds: bounds,
      width: width,
      height: height,
    );
    int argb(int x, int y) {
      final i = (y * width + x) * 4;
      return (rgba[i] << 24) |
          (rgba[i + 1] << 16) |
          (rgba[i + 2] << 8) |
          rgba[i + 3];
    }

    // North pixel: radial 0, gate 12, raw 106 = (106 - 66) / 2 = 20 dBZ.
    expect(argb(10, 0), ((reflectivityColorRgb(20.0)! << 8) | 0xFF));
    // East pixel: radial 90, gate 8, raw 126 = 30 dBZ.
    expect(argb(20, 10), ((reflectivityColorRgb(30.0)! << 8) | 0xFF));
    // South pixel: radial 180, gate 12, raw 1 = range folded, clear.
    expect(argb(10, 20) & 0xFF, 0);
    // West pixel: radial 270, gate 8, raw 46 = -10 dBZ, clear.
    expect(argb(0, 10) & 0xFF, 0);
    // The centre is inside the first gate, so there is no echo.
    expect(argb(10, 10) & 0xFF, 0);
    expect(argb(0, 0) & 0xFF, 0);

    final png = encodePngRgba(rgba, width, height);
    expect(png.sublist(0, 8), <int>[
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
    ]);
    // Walk the chunks: check the size, the CRCs and the zlib pixel data.
    final view = ByteData.sublistView(png);
    var pos = 8;
    var sawHeader = false;
    var sawEnd = false;
    final idat = BytesBuilder();
    while (pos + 12 <= png.length) {
      final length = view.getUint32(pos);
      final type = ascii.decode(png.sublist(pos + 4, pos + 8));
      final data = png.sublist(pos + 8, pos + 8 + length);
      final storedCrc = view.getUint32(pos + 8 + length);
      expect(
        storedCrc,
        _crc32(<int>[...png.sublist(pos + 4, pos + 8), ...data]),
      );
      if (type == 'IHDR') {
        sawHeader = true;
        expect(view.getUint32(pos + 8), width);
        expect(view.getUint32(pos + 12), height);
        expect(data[8], 8);
        expect(data[9], 6);
      } else if (type == 'IDAT') {
        idat.add(data);
      } else if (type == 'IEND') {
        sawEnd = true;
      }
      pos += 12 + length;
    }
    expect(sawHeader, isTrue);
    expect(sawEnd, isTrue);
    expect(pos, png.length);
    final raw = ZLibCodec().decode(idat.takeBytes());
    expect(raw.length, (width * 4 + 1) * height);
    for (var y = 0; y < height; y++) {
      final rowStart = y * (width * 4 + 1);
      expect(raw[rowStart], 0);
      expect(
        raw.sublist(rowStart + 1, rowStart + 1 + width * 4),
        rgba.sublist(y * width * 4, (y + 1) * width * 4),
      );
    }
  });

  test('the decoder picks the lowest cut when tilt 1 is missing', () {
    final block = _message31(
      elevationNumber: 3,
      elevationDeg: 2.4,
      azimuthDeg: 10.0,
      gateValues: <int, int>{3: 106},
    );
    final tilt = decodeNexradLevel2Tilt1(_buildVolume(<Uint8List>[block]));
    expect(tilt.elevationNumber, 3);
    expect(tilt.elevationDeg, closeTo(2.4, 1e-5));
    expect(tilt.radials.length, 1);
  });

  test('a bad or damaged file is rejected with a plain message', () {
    final empty = Uint8List(30);
    expect(
      () => decodeNexradLevel2Tilt1(empty),
      throwsA(isA<NexradLevel2Exception>()),
    );
    final wrongMagic = Uint8List(30);
    wrongMagic.setRange(0, 4, 'NOPE'.codeUnits);
    expect(
      () => decodeNexradLevel2Tilt1(wrongMagic),
      throwsA(isA<NexradLevel2Exception>()),
    );
    final damaged = Uint8List(64);
    damaged.setRange(0, 4, 'AR2V'.codeUnits);
    final view = ByteData.sublistView(damaged);
    view.setInt32(24, 20);
    damaged.setRange(28, 48, List<int>.filled(20, 0x42));
    expect(
      () => decodeNexradLevel2Tilt1(damaged),
      throwsA(isA<NexradLevel2Exception>()),
    );
  });
}
