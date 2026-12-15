// Tempest Console
// FB Changed (20261212): created this file. It downloads one radar or satellite
// frame from a registry entry and rejects anything that is not an image.

import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/log.dart';
import '../../core/rate_limit.dart';
import '../../core/time_format.dart';
import 'registry.dart';
import 'wms.dart';

class ImageFrame {
  ImageFrame({
    required this.bytes,
    required this.time,
    required this.sourceId,
    required this.attribution,
    required this.licence,
  });

  final Uint8List bytes;
  final DateTime time;
  final String sourceId;
  final String attribution;
  final String licence;
}

/// FB Changed (20261214): what the radar and satellite tiles say about the
/// last successful fetch and the last time the newest image changed. `lastNew`
/// stays put when the same bytes come back, so a source that stops publishing
/// shows a clear "no new image" note instead of a fresh looking loop.
class ImageFreshness {
  const ImageFreshness({
    this.lastFetch,
    this.lastNew,
    this.newestFrame,
    this.staleAfter = const Duration(minutes: 15),
    this.fetchFailed = false,
  });

  final DateTime? lastFetch;
  final DateTime? lastNew;
  final DateTime? newestFrame;
  final Duration staleAfter;
  final bool fetchFailed;

  ImageFreshness copyWith({
    DateTime? lastFetch,
    DateTime? lastNew,
    DateTime? newestFrame,
    Duration? staleAfter,
    bool? fetchFailed,
  }) {
    return ImageFreshness(
      lastFetch: lastFetch ?? this.lastFetch,
      lastNew: lastNew ?? this.lastNew,
      newestFrame: newestFrame ?? this.newestFrame,
      staleAfter: staleAfter ?? this.staleAfter,
      fetchFailed: fetchFailed ?? this.fetchFailed,
    );
  }

  /// True when a fetch has succeeded but the image has not changed inside the
  /// window the source should publish a new one. No fetch at all is handled by
  /// [fetchFailed] or by the tile's own "got no image" message.
  bool isStale(DateTime now) {
    final at = lastNew;
    if (at == null || fetchFailed) {
      return false;
    }
    return now.difference(at) > staleAfter;
  }
}

class ImageSourceLoader {
  // FB Changed (20261213): an injectable clock lets a test prove that a cached
  // frame expires after the source's own refresh time. Without this expiry a
  // static URL such as a RIDGE loop would show its first frame forever.
  ImageSourceLoader({http.Client? client, DateTime Function()? now})
    : _client = client ?? http.Client(),
      _now = now ?? (() => DateTime.now().toUtc());

  final http.Client _client;
  final DateTime Function() _now;
  // FB Changed (20261215): the user agent uses the Tempest Dashboard name now.
  // The old line is kept, commented, for history.
  // static const String _userAgent = 'TempestConsole/1.0';
  static const String _userAgent = 'TempestDashboard/1.0';

  // FB Changed (20261212): bounded in-memory frame cache. The old loader had
  // no cache at all. Radar keeps 12 frames, satellite 6, and all frames
  // together may not pass 50 MB. Oldest insertion is evicted first.
  static const int maxCacheBytes = 50 * 1024 * 1024;
  static const int maxRadarFrames = 12;
  static const int maxSatelliteFrames = 6;
  final LinkedHashMap<String, ImageFrame> _cache =
      LinkedHashMap<String, ImageFrame>();
  final Map<String, String> _cacheKind = <String, String>{};
  // FB Changed (20261213): when each URL was fetched, so it can expire.
  final Map<String, DateTime> _fetchedAt = <String, DateTime>{};
  int _cacheBytes = 0;

  int get cacheBytes => _cacheBytes;
  int get cachedFrames => _cache.length;

  Future<ImageFrame> load({
    required SourceSpec source,
    required LatLngBounds bounds,
    required int width,
    required int height,
    DateTime? time,
    String? apiKey,
  }) async {
    final url = WmsUrl.build(
      template: source.urlTemplate,
      bounds: bounds,
      width: width.clamp(64, 2048),
      height: height.clamp(64, 2048),
      layer: source.layer,
      // FB Changed (20261212): GIBS rejects a time with milliseconds, so send
      // the documented seconds form instead of DateTime.toIso8601String().
      time: time == null ? null : isoSeconds(time),
      matrixSet: source.matrixSet,
      key: apiKey,
    );
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.isScheme('https')) {
      throw const FormatException('Source URL must start with https://');
    }
    // FB Changed (20261213): old lines kept for history. The cache had no
    // expiry, so a source with a fixed URL never showed a new frame.
    // final cached = _cache.remove(url);
    // if (cached != null) {
    //   _cache[url] = cached;
    //   return cached;
    // }
    final cached = _cache[url];
    if (cached != null) {
      final fetched = _fetchedAt[url];
      final maxAge = Duration(
        seconds: source.refreshSeconds.clamp(30, 86400),
      );
      if (fetched != null && _now().toUtc().difference(fetched) < maxAge) {
        // A fresh frame: move it to the end of the map for least-recent use.
        _cache.remove(url);
        _cache[url] = cached;
        return cached;
      }
      // The source has had time to publish a new frame. Drop the old one.
      _forget(url);
    }
    final response = await _client
        .get(uri, headers: const <String, String>{
          'User-Agent': _userAgent,
          'Accept': 'image/png,image/jpeg,image/*',
        })
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw SourceAuthException('${source.name} rejected the key');
    }
    // FB Changed (20261212): old line kept for history.
    // if (response.statusCode == 429) {
    //   throw SourceBusyException('${source.name} asked us to slow down');
    // }
    if (response.statusCode == 429) {
      throw RateLimited(
        '${source.name} asked us to slow down',
        retryAfterFrom(response),
      );
    }
    if (response.statusCode != 200) {
      throw SourceHttpException(
        '${source.name} returned HTTP ${response.statusCode}',
        status: response.statusCode,
      );
    }
    final bytes = response.bodyBytes;
    if (bytes.length < 64 || !_looksLikeImage(bytes)) {
      throw SourceHttpException('${source.name} did not send an image');
    }
    AppLog.instance.info(
      'Fetched ${bytes.length} bytes from ${source.id}',
    );
    final frame = ImageFrame(
      bytes: bytes,
      time: time ?? DateTime.now().toUtc(),
      sourceId: source.id,
      attribution: source.attribution,
      licence: source.licence,
    );
    _remember(url, frame, source.kind);
    return frame;
  }

  void _remember(String key, ImageFrame frame, String kind) {
    final old = _cache.remove(key);
    if (old != null) {
      _cacheBytes -= old.bytes.length;
    }
    _cache[key] = frame;
    _cacheKind[key] = kind;
    // FB Changed (20261213): remember the fetch time for the expiry check.
    _fetchedAt[key] = _now().toUtc();
    _cacheBytes += frame.bytes.length;
    final limit = kind == 'radar' ? maxRadarFrames : maxSatelliteFrames;
    while (_countKind(kind) > limit) {
      if (!_evictOldest(kind)) {
        break;
      }
    }
    while (_cacheBytes > maxCacheBytes && _cache.isNotEmpty) {
      final oldest = _cache.keys.first;
      _forget(oldest);
    }
  }

  int _countKind(String kind) {
    var count = 0;
    for (final entry in _cacheKind.entries) {
      if (entry.value == kind) {
        count++;
      }
    }
    return count;
  }

  bool _evictOldest(String kind) {
    for (final entry in _cacheKind.entries) {
      if (entry.value == kind) {
        _forget(entry.key);
        return true;
      }
    }
    return false;
  }

  void _forget(String key) {
    final frame = _cache.remove(key);
    _cacheKind.remove(key);
    _fetchedAt.remove(key);
    if (frame != null) {
      _cacheBytes -= frame.bytes.length;
      if (_cacheBytes < 0) {
        _cacheBytes = 0;
      }
    }
  }

  static bool _looksLikeImage(Uint8List bytes) {
    if (bytes.length < 8) {
      return false;
    }
    final isPng = bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E;
    final isJpeg = bytes[0] == 0xFF && bytes[1] == 0xD8;
    final isGif = bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46;
    final isWebp = bytes.length > 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50;
    return isPng || isJpeg || isGif || isWebp;
  }

  void close() {
    try {
      _client.close();
    } catch (_) {
      // A closed client is not an error.
    }
  }
}

class SourceHttpException implements Exception {
  SourceHttpException(this.message, {this.status});

  final String message;
  final int? status;

  @override
  String toString() => message;
}

class SourceAuthException implements Exception {
  SourceAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SourceBusyException implements Exception {
  SourceBusyException(this.message);

  final String message;

  @override
  String toString() => message;
}
