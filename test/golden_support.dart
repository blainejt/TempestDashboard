// Tempest Dashboard
// FB Changed (20261226): added this shared golden test helper. It compares a
// golden image with a small pixel tolerance so the approved images made on
// Windows also work on Linux.

import 'dart:typed_data';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// FB Changed (20261226): at most 1 percent of pixels may differ. Flutter's
// golden file documentation uses this tolerance pattern for small rendering
// differences between machines.
const double tempestGoldenMaxDiffPercent = 0.01;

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
    // FB Changed (20261226): the old constructor end and super call are kept,
    // commented, for history.
    // }) : assert(maxDiffPercent >= 0 && maxDiffPercent <= 1),
    //      super(testFile);
  }) : assert(maxDiffPercent >= 0 && maxDiffPercent <= 1);

  final double maxDiffPercent;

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
}) {
  final GoldenFileComparator previous = goldenFileComparator;
  // FB Changed (20261231): pass the tolerance through to the comparator. The
  // old line is kept, commented, for history.
  // goldenFileComparator = TempestGoldenFileComparator(testFile);
  goldenFileComparator = TempestGoldenFileComparator(
    testFile,
    maxDiffPercent: maxDiffPercent,
  );
  addTearDown(() => goldenFileComparator = previous);
}
