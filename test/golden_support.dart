// Tempest Dashboard
// FB Changed (20261226): added this shared golden test helper. It compares a
// golden image with a small pixel tolerance so the approved images made on
// Windows also work on Linux.

import 'dart:typed_data';
// FB Changed (20261231): the comparator now decodes both PNG images to
// compare small block averages, so it needs the dart:ui image codec. This
// import line is new.
import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// FB Changed (20261226): at most 1 percent of pixels may differ. Flutter's
// golden file documentation uses this tolerance pattern for small rendering
// differences between machines.
const double tempestGoldenMaxDiffPercent = 0.01;

// FB Changed (20261231): the comparator compares 4 by 4 pixel block averages
// instead of single pixels. Text edges render with slightly different anti-
// aliasing on Windows and Linux; a block average cancels that small edge noise
// while a missing icon, value or colour change still moves the block average.
// These constants are new.
const int tempestGoldenBlockSize = 4;
// FB Changed (20261231): the first block tolerance was 24, which let a real
// uniform color shift pass on every block. The block tolerance is now 12 and
// a whole-image average shift over 4 fails, so a real color change still fails
// while small anti-aliasing edge noise stays inside both limits. The old line
// is kept, commented, for history.
// const int tempestGoldenChannelTolerance = 24;
const int tempestGoldenChannelTolerance = 12;
const double tempestGoldenMaxAverageShift = 4;

// FB Changed (20261231): one decoded image with its raw RGBA pixels. This
// helper class is new.
class _RgbaImage {
  const _RgbaImage(this.width, this.height, this.bytes);

  final int width;
  final int height;
  final Uint8List bytes;
}

// FB Changed (20261231): decodes a PNG to raw RGBA bytes. A broken image gives
// null, so the comparator falls back to Flutter's normal pixel comparison.
// This helper is new.
Future<_RgbaImage?> _decodeRgba(Uint8List png) async {
  ui.Codec? codec;
  ui.Image? image;
  try {
    codec = await ui.instantiateImageCodec(png);
    final ui.FrameInfo frame = await codec.getNextFrame();
    image = frame.image;
    final ByteData? data = await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (data == null) {
      return null;
    }
    final Uint8List bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    return _RgbaImage(image.width, image.height, bytes);
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

// FB Changed (20261231): the largest whole-image average colour shift over
// all channels. A uniform color change adds up over every pixel, while edge
// anti-aliasing noise mostly cancels. A size mismatch or bad data gives null.
// This helper is new.
double? _maxAverageChannelShift(_RgbaImage actual, _RgbaImage golden) {
  if (actual.width != golden.width ||
      actual.height != golden.height ||
      actual.width <= 0 ||
      actual.height <= 0 ||
      actual.bytes.length < actual.width * actual.height * 4 ||
      golden.bytes.length < golden.width * golden.height * 4) {
    return null;
  }
  var red = 0;
  var green = 0;
  var blue = 0;
  var alpha = 0;
  final count = actual.width * actual.height;
  for (var index = 0; index < count * 4; index += 4) {
    red += actual.bytes[index] - golden.bytes[index];
    green += actual.bytes[index + 1] - golden.bytes[index + 1];
    blue += actual.bytes[index + 2] - golden.bytes[index + 2];
    alpha += actual.bytes[index + 3] - golden.bytes[index + 3];
  }
  var largest = red.abs() / count;
  final greenShift = green.abs() / count;
  if (greenShift > largest) {
    largest = greenShift;
  }
  final blueShift = blue.abs() / count;
  if (blueShift > largest) {
    largest = blueShift;
  }
  final alphaShift = alpha.abs() / count;
  if (alphaShift > largest) {
    largest = alphaShift;
  }
  return largest;
}

// FB Changed (20261231): the fraction of 4 by 4 blocks whose average colour
// differs by more than the channel tolerance. Signed differences are summed
// first, so opposite anti-aliasing changes inside one block cancel. A size
// mismatch or bad data gives null. This helper is new.
double? _blockDiffPercent(
  _RgbaImage actual,
  _RgbaImage golden, {
  required int blockSize,
  required int channelTolerance,
}) {
  if (actual.width != golden.width ||
      actual.height != golden.height ||
      actual.width <= 0 ||
      actual.height <= 0 ||
      actual.bytes.length < actual.width * actual.height * 4 ||
      golden.bytes.length < golden.width * golden.height * 4) {
    return null;
  }
  var diffBlocks = 0;
  var totalBlocks = 0;
  for (var top = 0; top < actual.height; top += blockSize) {
    final bottom = top + blockSize < actual.height
        ? top + blockSize
        : actual.height;
    for (var left = 0; left < actual.width; left += blockSize) {
      final right = left + blockSize < actual.width
          ? left + blockSize
          : actual.width;
      var red = 0;
      var green = 0;
      var blue = 0;
      var alpha = 0;
      var count = 0;
      for (var y = top; y < bottom; y++) {
        for (var x = left; x < right; x++) {
          final index = (y * actual.width + x) * 4;
          red += actual.bytes[index] - golden.bytes[index];
          green += actual.bytes[index + 1] - golden.bytes[index + 1];
          blue += actual.bytes[index + 2] - golden.bytes[index + 2];
          alpha += actual.bytes[index + 3] - golden.bytes[index + 3];
          count++;
        }
      }
      totalBlocks++;
      if (count > 0 &&
          (red.abs() > channelTolerance * count ||
              green.abs() > channelTolerance * count ||
              blue.abs() > channelTolerance * count ||
              alpha.abs() > channelTolerance * count)) {
        diffBlocks++;
      }
    }
  }
  if (totalBlocks == 0) {
    return null;
  }
  return diffBlocks / totalBlocks;
}

// FB Changed (20261226): comparison that uses Flutter's normal pixel diff and
// accepts a small diff percent. On a real mismatch it writes the same failure
// images and throws the same FlutterError as LocalFileComparator.
class TempestGoldenFileComparator extends LocalFileComparator {
  TempestGoldenFileComparator(
    // FB Changed (20261226): use a super parameter so the analyzer stays clean.
    // The old parameter line is kept, commented, for history.
    // Uri testFile, {
    super.testFile, {
    this.maxDiffPercent = tempestGoldenMaxDiffPercent,
    // FB Changed (20261231): the block size and color tolerance let the
    // comparator ignore small anti-aliasing differences between systems. Both
    // parameters have defaults that match the shared constants. These lines
    // are new.
    this.blockSize = tempestGoldenBlockSize,
    this.channelTolerance = tempestGoldenChannelTolerance,
    // FB Changed (20261231): block comparison is opt-in, so the Moon and globe
    // goldens keep their normal raw pixel rule. The average shift limit stops
    // a uniform color change from passing. These lines are new.
    this.useBlockCompare = false,
    this.maxAverageShift = tempestGoldenMaxAverageShift,
    // FB Changed (20261226): the old constructor end and super call are kept,
    // commented, for history.
    // }) : assert(maxDiffPercent >= 0 && maxDiffPercent <= 1),
    //      super(testFile);
  }) : assert(maxDiffPercent >= 0 && maxDiffPercent <= 1),
       // FB Changed (20261231): guard the new block comparator settings. These
       // assert lines are new.
       assert(blockSize >= 1),
       assert(channelTolerance >= 0 && channelTolerance <= 255),
       // FB Changed (20261231): guard the new opt-in and average shift fields.
       // This assert line is new.
       assert(maxAverageShift >= 0 && maxAverageShift <= 255);

  final double maxDiffPercent;
  // FB Changed (20261231): the block side length, the colour difference
  // allowed for one block average, the opt-in flag and the largest whole-image
  // average shift. These fields are new.
  final int blockSize;
  final int channelTolerance;
  final bool useBlockCompare;
  final double maxAverageShift;

  // FB Changed (20261231): the old raw pixel comparison is kept, commented,
  // for history. It now runs in the fallback path and for failure output.
  /*
  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final ComparisonResult result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    final bool passed = result.passed || result.diffPercent <= maxDiffPercent;
    if (passed) {
      result.dispose();
      return true;
    }
    final String error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
  */

  // FB Changed (20261231): compare the block averages first, so small edge
  // anti-aliasing differences between Windows and Linux pass with the same 1
  // percent limit as the other golden tests. If the block check fails or the
  // image cannot be decoded, Flutter's normal pixel result decides and writes
  // the usual failure images. This method is new.
  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final Uint8List goldenBytes = Uint8List.fromList(
      await getGoldenBytes(golden),
    );
    final ComparisonResult result = await GoldenFileComparator.compareLists(
      imageBytes,
      goldenBytes,
    );
    if (result.passed) {
      result.dispose();
      return true;
    }
    // FB Changed (20261231): the block check is opt-in, so other golden tests
    // keep the raw pixel rule. The average shift check rejects a uniform color
    // change. The old unconditional check is kept, commented, for history.
    // final _RgbaImage? actual = await _decodeRgba(imageBytes);
    // final _RgbaImage? expected = await _decodeRgba(goldenBytes);
    // if (actual != null && expected != null) {
    //   final double? blockDiff = _blockDiffPercent(
    //     actual,
    //     expected,
    //     blockSize: blockSize,
    //     channelTolerance: channelTolerance,
    //   );
    //   if (blockDiff != null && blockDiff <= maxDiffPercent) {
    //     result.dispose();
    //     return true;
    //   }
    // }
    if (useBlockCompare) {
      final _RgbaImage? actual = await _decodeRgba(imageBytes);
      final _RgbaImage? expected = await _decodeRgba(goldenBytes);
      if (actual != null && expected != null) {
        final double? blockDiff = _blockDiffPercent(
          actual,
          expected,
          blockSize: blockSize,
          channelTolerance: channelTolerance,
        );
        final double? averageShift = _maxAverageChannelShift(
          actual,
          expected,
        );
        if (blockDiff != null &&
            averageShift != null &&
            blockDiff <= maxDiffPercent &&
            averageShift <= maxAverageShift) {
          result.dispose();
          return true;
        }
      }
    }
    if (result.diffPercent <= maxDiffPercent) {
      result.dispose();
      return true;
    }
    final String error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

// FB Changed (20261226): use the tolerant comparator for one test file and
// restore the previous comparator when the test ends.
// FB Changed (20261231): a test file can ask for a larger pixel tolerance when
// a text heavy tile renders a few percent differently on Windows and Linux.
// The old signature line is kept, commented, for history.
// void useTempestGoldenComparator(Uri testFile) {
void useTempestGoldenComparator(
  Uri testFile, {
  double maxDiffPercent = tempestGoldenMaxDiffPercent,
  // FB Changed (20261231): only the forecast tests opt in to block comparison.
  // This parameter line is new.
  bool useBlockCompare = false,
}) {
  final GoldenFileComparator previous = goldenFileComparator;
  // FB Changed (20261231): pass the tolerance and block option through to the
  // comparator. The old line is kept, commented, for history.
  // goldenFileComparator = TempestGoldenFileComparator(testFile);
  // goldenFileComparator = TempestGoldenFileComparator(
  //   testFile,
  //   maxDiffPercent: maxDiffPercent,
  // );
  goldenFileComparator = TempestGoldenFileComparator(
    testFile,
    maxDiffPercent: maxDiffPercent,
    useBlockCompare: useBlockCompare,
  );
  addTearDown(() => goldenFileComparator = previous);
}
