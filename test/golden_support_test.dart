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
}
