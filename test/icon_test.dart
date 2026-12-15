// Tempest Dashboard
// FB Changed (20261215): added tests for the app icon files. They check the
// Windows icon frames and the size of every Android launcher icon.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the Windows icon holds every size from 16 to 256', () {
    final bytes = File(
      'windows/runner/resources/app_icon.ico',
    ).readAsBytesSync();
    expect(bytes.length, greaterThan(22));
    final data = ByteData.sublistView(bytes);
    // Reserved 0, type 1 (icon), then the frame count.
    expect(data.getUint16(0, Endian.little), 0);
    expect(data.getUint16(2, Endian.little), 1);
    final count = data.getUint16(4, Endian.little);
    final sizes = <int>[];
    for (var i = 0; i < count; i++) {
      final base = 6 + i * 16;
      // A zero width or height means 256 in an icon directory.
      final w = bytes[base] == 0 ? 256 : bytes[base];
      final h = bytes[base + 1] == 0 ? 256 : bytes[base + 1];
      expect(w, h);
      sizes.add(w);
      final size = data.getUint32(base + 8, Endian.little);
      final offset = data.getUint32(base + 12, Endian.little);
      expect(size, greaterThan(0));
      expect(offset + size, lessThanOrEqualTo(bytes.length));
      // Every frame is a 32-bit BMP: header size 40, width w, height 2w
      // (colour and mask rows), 32 bits per pixel.
      expect(data.getUint32(offset, Endian.little), 40, reason: '$w frame');
      expect(data.getInt32(offset + 4, Endian.little), w, reason: '$w width');
      expect(
        data.getInt32(offset + 8, Endian.little),
        w * 2,
        reason: '$w height',
      );
      expect(data.getUint16(offset + 14, Endian.little), 32, reason: '$w bpp');
    }
    expect(sizes, <int>[16, 24, 32, 48, 64, 128, 256]);
  });

  test('each Android launcher icon has the right size', () {
    const expected = <String, int>{
      'mipmap-mdpi': 48,
      'mipmap-hdpi': 72,
      'mipmap-xhdpi': 96,
      'mipmap-xxhdpi': 144,
      'mipmap-xxxhdpi': 192,
    };
    for (final entry in expected.entries) {
      final file = File(
        'android/app/src/main/res/${entry.key}/ic_launcher.png',
      );
      final bytes = file.readAsBytesSync();
      // The PNG signature, then the IHDR width and height (big endian).
      expect(
        bytes.sublist(0, 8),
        <int>[137, 80, 78, 71, 13, 10, 26, 10],
        reason: entry.key,
      );
      final data = ByteData.sublistView(bytes);
      expect(data.getUint32(16, Endian.big), entry.value, reason: entry.key);
      expect(data.getUint32(20, Endian.big), entry.value, reason: entry.key);
      // 8-bit RGBA (colour type 6), so the icon keeps its soft corners.
      expect(bytes[24], 8, reason: entry.key);
      expect(bytes[25], 6, reason: entry.key);
    }
  });

  // FB Changed (20261215): the top caption and the Linux window icon read this
  // icon from the bundled assets.
  test('the caption icon asset is a 72 pixel PNG', () {
    final bytes = File('assets/icon/weather-station-icon-72.png').readAsBytesSync();
    expect(
      bytes.sublist(0, 8),
      <int>[137, 80, 78, 71, 13, 10, 26, 10],
    );
    final data = ByteData.sublistView(bytes);
    expect(data.getUint32(16, Endian.big), 72);
    expect(data.getUint32(20, Endian.big), 72);
  });
}
