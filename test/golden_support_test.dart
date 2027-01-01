// Tempest Dashboard
// FB Changed (20261226): added this file. It checks that the shared golden
// comparator accepts tiny drawing differences and rejects real changes.

import 'dart:io';
// FB Changed (20261226): the foundation import below already provides
// Uint8List through flutter_test. The old typed_data import is kept,
// commented, for history.
// import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'golden_support.dart';

// FB Changed (20261231): makes a solid PNG of one colour, so the block
// comparator tolerance can be tested with a whole-image colour change. This
// helper is new.
Future<Uint8List> _makeSolidPng(int width, int height, ui.Color color) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = color,
  );
  final ui.Image image = await recorder.endRecording().toImage(width, height);
  final ByteData? data = await image.toByteData(
    format: ui.ImageByteFormat.png,
  );
  image.dispose();
  expect(data, isNotNull, reason: 'the test image must encode as PNG');
  return data!.buffer.asUint8List();
}

// FB Changed (20261231): makes the dark master with one white pixel at the top
// left of every 4 by 4 block, like edge anti-aliasing differences inside one
// block. This helper is new.
Future<Uint8List> _makeEdgeNoisePng(int width, int height) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF07131F),
  );
  // FB Changed (20261231): a pure white pixel raised the block average by
  // about 16, which the tighter 12 point block tolerance now rejects. A small
  // 48 point step raises the average by 3, like a small edge rendering
  // difference. The old lines are kept, commented, for history.
  // final ui.Paint white = ui.Paint()..color = const ui.Color(0xFFFFFFFF);
  // for (var y = 0; y < height; y += 4) {
  //   for (var x = 0; x < width; x += 4) {
  //     canvas.drawRect(
  //       ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
  //       white,
  //     );
  //   }
  // }
  final ui.Paint edge = ui.Paint()..color = const ui.Color(0xFF37434F);
  for (var y = 0; y < height; y += 4) {
    for (var x = 0; x < width; x += 4) {
      canvas.drawRect(
        ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
        edge,
      );
    }
  }
  final ui.Image image = await recorder.endRecording().toImage(width, height);
  final ByteData? data = await image.toByteData(
    format: ui.ImageByteFormat.png,
  );
  image.dispose();
  expect(data, isNotNull, reason: 'the test image must encode as PNG');
  return data!.buffer.asUint8List();
}

// FB Changed (20261226): makes a small solid PNG. A white bar marks pixels
// that differ from the master image.
Future<Uint8List> _makePng(
  int width,
  int height, {
  double barWidth = 0,
  double barHeight = 0,
}) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF07131F),
  );
  if (barWidth > 0 && barHeight > 0) {
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, barWidth, barHeight),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
  }
  final ui.Image image = await recorder.endRecording().toImage(width, height);
  final ByteData? data = await image.toByteData(
    format: ui.ImageByteFormat.png,
  );
  image.dispose();
  expect(data, isNotNull, reason: 'the test image must encode as PNG');
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Uri testFile;
  late TempestGoldenFileComparator comparator;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('tempest_golden_support_');
    testFile = Uri.file(
      '${tempDir.path}${Platform.pathSeparator}golden_support_test.dart',
    );
    comparator = TempestGoldenFileComparator(testFile);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  // FB Changed (20261226): the test images are 100 x 100 pixels. The small
  // change is 30 pixels (0.3 percent), and the large change is 200 pixels
  // (2 percent). The allowed limit is 1 percent.
  test('the golden comparator allows a small pixel difference', () async {
    final Uint8List master = await _makePng(100, 100);
    await File(
      '${tempDir.path}${Platform.pathSeparator}golden.png',
    ).writeAsBytes(master, flush: true);
    expect(await comparator.compare(master, Uri.parse('golden.png')), isTrue);
    final Uint8List smallChange = await _makePng(
      100,
      100,
      barWidth: 30,
      barHeight: 1,
    );
    expect(
      await comparator.compare(smallChange, Uri.parse('golden.png')),
      isTrue,
    );
  });

  test('the golden comparator rejects a large pixel difference', () async {
    final Uint8List master = await _makePng(100, 100);
    await File(
      '${tempDir.path}${Platform.pathSeparator}golden.png',
    ).writeAsBytes(master, flush: true);
    final Uint8List largeChange = await _makePng(
      100,
      100,
      barWidth: 100,
      barHeight: 2,
    );
    await expectLater(
      comparator.compare(largeChange, Uri.parse('golden.png')),
      throwsA(isA<FlutterError>()),
    );
  });

  test('the golden comparator rejects a different image size', () async {
    final Uint8List master = await _makePng(100, 100);
    await File(
      '${tempDir.path}${Platform.pathSeparator}golden.png',
    ).writeAsBytes(master, flush: true);
    final Uint8List otherSize = await _makePng(90, 100);
    await expectLater(
      comparator.compare(otherSize, Uri.parse('golden.png')),
      throwsA(isA<FlutterError>()),
    );
  });

  // FB Changed (20261231): the block comparator ignores a small colour change,
  // like different anti-aliasing on another system, and rejects a real colour
  // change. These tests are new.
  test('the golden comparator ignores small block colour differences', () async {
    final Uint8List master = await _makeSolidPng(
      100,
      100,
      const ui.Color(0xFF07131F),
    );
    await File(
      '${tempDir.path}${Platform.pathSeparator}golden.png',
    ).writeAsBytes(master, flush: true);
    // FB Changed (20261231): use a 4 point shift, under the 4 point whole
    // image average limit, and the opt-in block comparator. The old lines are
    // kept, commented, for history.
    // final Uint8List slightlyDifferent = await _makeSolidPng(
    //   100,
    //   100,
    //   const ui.Color(0xFF1B2733),
    // );
    // expect(
    //   await comparator.compare(slightlyDifferent, Uri.parse('golden.png')),
    //   isTrue,
    // );
    final Uint8List slightlyDifferent = await _makeSolidPng(
      100,
      100,
      const ui.Color(0xFF0B1723),
    );
    final TempestGoldenFileComparator blockComparator =
        TempestGoldenFileComparator(testFile, useBlockCompare: true);
    expect(
      await blockComparator.compare(slightlyDifferent, Uri.parse('golden.png')),
      isTrue,
    );
  });

  // FB Changed (20261231): a uniform 20 point color shift is a real color
  // change, even though it is small per pixel, so the block comparator rejects
  // it through the block and whole-image average limits. This test is new.
  test('the golden comparator rejects a uniform small colour shift', () async {
    final Uint8List master = await _makeSolidPng(
      100,
      100,
      const ui.Color(0xFF07131F),
    );
    await File(
      '${tempDir.path}${Platform.pathSeparator}golden.png',
    ).writeAsBytes(master, flush: true);
    final Uint8List shifted = await _makeSolidPng(
      100,
      100,
      const ui.Color(0xFF1B2733),
    );
    final TempestGoldenFileComparator blockComparator =
        TempestGoldenFileComparator(testFile, useBlockCompare: true);
    await expectLater(
      blockComparator.compare(shifted, Uri.parse('golden.png')),
      throwsA(isA<FlutterError>()),
    );
  });

  test('the golden comparator rejects a real block colour change', () async {
    final Uint8List master = await _makeSolidPng(
      100,
      100,
      const ui.Color(0xFF07131F),
    );
    await File(
      '${tempDir.path}${Platform.pathSeparator}golden.png',
    ).writeAsBytes(master, flush: true);
    final Uint8List changed = await _makeSolidPng(
      100,
      100,
      const ui.Color(0xFF57636F),
    );
    // FB Changed (20261231): use the opt-in block comparator for the real
    // colour change too. The old line is kept, commented, for history.
    // await expectLater(
    //   comparator.compare(changed, Uri.parse('golden.png')),
    //   throwsA(isA<FlutterError>()),
    // );
    final TempestGoldenFileComparator blockComparator =
        TempestGoldenFileComparator(testFile, useBlockCompare: true);
    await expectLater(
      blockComparator.compare(changed, Uri.parse('golden.png')),
      throwsA(isA<FlutterError>()),
    );
  });

  test('the golden comparator accepts thin edge noise in a block', () async {
    final Uint8List master = await _makeSolidPng(
      100,
      100,
      const ui.Color(0xFF07131F),
    );
    await File(
      '${tempDir.path}${Platform.pathSeparator}golden.png',
    ).writeAsBytes(master, flush: true);
    // One white pixel in each 4 by 4 block raises the block average by about
    // 16 per channel, under the 24 point tolerance. This stands in for a
    // differently anti-aliased edge on another operating system.
    final Uint8List edgeNoise = await _makeEdgeNoisePng(100, 100);
    // FB Changed (20261231): use the opt-in block comparator. The old line is
    // kept, commented, for history.
    // expect(
    //   await comparator.compare(edgeNoise, Uri.parse('golden.png')),
    //   isTrue,
    // );
    final TempestGoldenFileComparator blockComparator =
        TempestGoldenFileComparator(testFile, useBlockCompare: true);
    expect(
      await blockComparator.compare(edgeNoise, Uri.parse('golden.png')),
      isTrue,
    );
  });
}
