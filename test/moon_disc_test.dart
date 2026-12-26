// Tempest Dashboard
// FB Changed (20261225): created this file. It checks the lunar phase shape
// and the Moon disc painter used by the Moon tile.

// FB Changed (20261226): Completer keeps a Moon picture load open for the
// widget state test.
import 'dart:async';
// FB Changed (20261225): the pixel tests read the raw image bytes and use
// math for the sample checks.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/ui/moon/moon_disc.dart';
// FB Changed (20261225): the new picture tests load the bundled NASA Moon
// picture.
import 'package:tempest_dashboard/ui/moon/moon_disc_view.dart';

// FB Changed (20261225): luminance of one pixel in raw RGBA bytes.
int _lumAt(Uint8List pixels, int width, double x, double y) {
  final int px = x.round().clamp(0, width - 1);
  final int py = y.round().clamp(0, width - 1);
  final int index = (py * width + px) * 4;
  return ((pixels[index] * 299 +
              pixels[index + 1] * 587 +
              pixels[index + 2] * 114) /
          1000)
      .round();
}

// FB Changed (20261225): renders a painter into raw RGBA pixels for the
// picture tests.
Future<Uint8List> _renderPixels(
  CustomPainter painter,
  int width,
  int height,
) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  painter.paint(canvas, Size(width.toDouble(), height.toDouble()));
  final ui.Image image = await recorder.endRecording().toImage(
    width,
    height,
  );
  final ByteData? data = await image.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  );
  image.dispose();
  expect(data, isNotNull);
  return data!.buffer.asUint8List();
}

void main() {
  // FB Changed (20261225): the pixel tests render with the Flutter test
  // binding, so the image output is ready to read.
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the moon phase normalises good and bad values', () {
    expect(normaliseMoonPhase(0.25), closeTo(0.25, 1e-9));
    expect(normaliseMoonPhase(1.25), closeTo(0.25, 1e-9));
    expect(normaliseMoonPhase(-0.25), closeTo(0.75, 1e-9));
    expect(normaliseMoonPhase(double.nan), 0.5);
    expect(normaliseMoonPhase(double.infinity), 0.5);
  });

  test('the lit shape follows the moon phase', () {
    const Offset centre = Offset(100, 100);
    const double radius = 80.0;
    // Waxing crescent lights the right side and leaves the left side dark.
    final Path waxing = moonLitPath(centre, radius, 0.125);
    expect(waxing.contains(const Offset(165, 100)), isTrue);
    expect(waxing.contains(const Offset(60, 100)), isFalse);
    // First quarter lights the right half.
    final Path quarter = moonLitPath(centre, radius, 0.25);
    expect(quarter.contains(const Offset(140, 100)), isTrue);
    expect(quarter.contains(const Offset(60, 100)), isFalse);
    // Full moon lights both sides.
    final Path full = moonLitPath(centre, radius, 0.5);
    expect(full.contains(const Offset(140, 100)), isTrue);
    expect(full.contains(const Offset(60, 100)), isTrue);
    // Last quarter lights the left half.
    final Path last = moonLitPath(centre, radius, 0.75);
    expect(last.contains(const Offset(60, 100)), isTrue);
    expect(last.contains(const Offset(140, 100)), isFalse);
    // Waning crescent lights the left sliver and leaves the right side dark.
    final Path waning = moonLitPath(centre, radius, 0.875);
    expect(waning.contains(const Offset(35, 100)), isTrue);
    expect(waning.contains(const Offset(140, 100)), isFalse);
    // New moon has no lit area inside the disc.
    final Path none = moonLitPath(centre, radius, 0.0);
    expect(none.contains(const Offset(140, 100)), isFalse);
    expect(none.contains(const Offset(60, 100)), isFalse);
  });

  test('the moon lit shape handles bad input safely', () {
    expect(
      moonLitPath(const Offset(double.nan, 0), 80, 0.5).getBounds().isEmpty,
      isTrue,
    );
    expect(
      moonLitPath(const Offset(100, 100), 0, 0.5).getBounds().isEmpty,
      isTrue,
    );
    expect(
      moonLitPath(
        const Offset(100, 100),
        double.nan,
        0.5,
      ).getBounds().isEmpty,
      isTrue,
    );
  });

  test('the moon painter paints every phase and repaints on a phase change', () {
    for (final double phase in <double>[
      0.0,
      0.125,
      0.25,
      0.5,
      0.75,
      0.875,
      1.0,
    ]) {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      MoonDiscPainter(phase: phase).paint(canvas, const Size(120, 120));
      recorder.endRecording().dispose();
    }
    final MoonDiscPainter painter = MoonDiscPainter(phase: 0.5);
    expect(painter.shouldRepaint(MoonDiscPainter(phase: 0.5)), isFalse);
    expect(painter.shouldRepaint(MoonDiscPainter(phase: 0.25)), isTrue);
    // FB Changed (20261225): a tiny phase step does not repaint the tile, but
    // a visible change does. The old two checks above stay the same.
    expect(painter.shouldRepaint(MoonDiscPainter(phase: 0.50001)), isFalse);
    expect(painter.shouldRepaint(MoonDiscPainter(phase: 0.51)), isTrue);
  });

  // FB Changed (20261225): render the full moon and check that the disc has
  // dark maria and a real range of brightness, so a flat white dot cannot pass.
  test('the full moon renders surface detail instead of a flat white disc', () async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    MoonDiscPainter(phase: 0.5).paint(canvas, const Size(120, 120));
    final ui.Image image = await recorder.endRecording().toImage(120, 120);
    final ByteData? data = await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    image.dispose();
    expect(data, isNotNull);
    final Uint8List pixels = data!.buffer.asUint8List();
    int minLum = 255;
    int maxLum = 0;
    int darkCount = 0;
    int count = 0;
    double sum = 0;
    for (int y = 20; y < 100; y++) {
      for (int x = 20; x < 100; x++) {
        final double dx = x - 60.0;
        final double dy = y - 60.0;
        if (dx * dx + dy * dy > 44.0 * 44.0) {
          continue;
        }
        final int lum = _lumAt(pixels, 120, x.toDouble(), y.toDouble());
        minLum = math.min(minLum, lum);
        maxLum = math.max(maxLum, lum);
        if (lum < 190) {
          darkCount++;
        }
        sum += lum;
        count++;
      }
    }
    expect(count, greaterThan(1000));
    expect(maxLum - minLum, greaterThan(25));
    expect(darkCount, greaterThan(50));
    expect(sum / count, greaterThan(150));
    // FB Changed (20261225): a point inside Oceanus Procellarum is clearly
    // darker than a bright highland point in the south.
    final int mariaLum = _lumAt(pixels, 120, 60 - 0.58 * 59, 60 - 0.10 * 59);
    final int highlandLum = _lumAt(pixels, 120, 60, 60 + 0.45 * 59);
    expect(highlandLum - mariaLum, greaterThan(25));
  });

  // FB Changed (20261225): at new moon the disc must stay dark, not turn into a
  // white dot.
  test('the new moon renders a dark disc instead of a white dot', () async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    MoonDiscPainter(phase: 0.0).paint(canvas, const Size(120, 120));
    final ui.Image image = await recorder.endRecording().toImage(120, 120);
    final ByteData? data = await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    image.dispose();
    expect(data, isNotNull);
    final Uint8List pixels = data!.buffer.asUint8List();
    double sum = 0;
    int count = 0;
    for (int y = 40; y < 80; y++) {
      for (int x = 40; x < 80; x++) {
        final double dx = x - 60.0;
        final double dy = y - 60.0;
        if (dx * dx + dy * dy > 20.0 * 20.0) {
          continue;
        }
        sum += _lumAt(pixels, 120, x.toDouble(), y.toDouble());
        count++;
      }
    }
    expect(count, greaterThan(500));
    expect(sum / count, lessThan(110));
  });

  // FB Changed (20261225): the NASA Moon picture loads once and keeps its
  // full near-side square size.
  test('the NASA Moon picture loads and is reused', () async {
    final ui.Image first = await loadMoonSurface();
    final ui.Image second = await loadMoonSurface();
    // FB Changed (20261225): the picture is now a 768 px JPEG to keep the app
    // small. The old 1024 px checks are kept, commented, for history.
    // expect(first.width, 1024);
    // expect(first.height, 1024);
    expect(first.width, 768);
    expect(first.height, 768);
    expect(identical(first, second), isTrue);
    // FB Changed (20261225): a new picture triggers a repaint; the same
    // picture with the same phase does not.
    expect(
      MoonDiscPainter(phase: 0.5, surface: first).shouldRepaint(
        MoonDiscPainter(phase: 0.5),
      ),
      isTrue,
    );
    expect(
      MoonDiscPainter(phase: 0.5, surface: first).shouldRepaint(
        MoonDiscPainter(phase: 0.5, surface: first),
      ),
      isFalse,
    );
  });

  // FB Changed (20261225): the real full Moon picture must be grey with dark
  // plains and fine detail, not white and not a few spots on a white dot.
  test('the real Moon picture is grey with dark plains', () async {
    final ui.Image surface = await loadMoonSurface();
    final Uint8List pixels = await _renderPixels(
      MoonDiscPainter(phase: 0.5, surface: surface),
      120,
      120,
    );
    int minLum = 255;
    int maxLum = 0;
    int darkCount = 0;
    int count = 0;
    double sum = 0;
    for (int y = 20; y < 100; y++) {
      for (int x = 20; x < 100; x++) {
        final double dx = x - 60.0;
        final double dy = y - 60.0;
        if (dx * dx + dy * dy > 44.0 * 44.0) {
          continue;
        }
        final int lum = _lumAt(pixels, 120, x.toDouble(), y.toDouble());
        minLum = math.min(minLum, lum);
        maxLum = math.max(maxLum, lum);
        if (lum < 150) {
          darkCount++;
        }
        sum += lum;
        count++;
      }
    }
    final double average = sum / count;
    expect(count, greaterThan(1000));
    expect(maxLum - minLum, greaterThan(40));
    expect(darkCount, greaterThan(50));
    // Light grey, not white: the mean sits below 210 and no pixel is pure
    // white.
    expect(average, greaterThan(125));
    expect(average, lessThan(200));
    expect(maxLum, lessThan(245));
    // FB Changed (20261225): Oceanus Procellarum on the left is clearly darker
    // than the bright southern highlands.
    final int mariaLum = _lumAt(pixels, 120, 60 - 0.58 * 59, 60 - 0.10 * 59);
    final int highlandLum = _lumAt(pixels, 120, 60, 60 + 0.45 * 59);
    expect(
      highlandLum - mariaLum,
      greaterThan(25),
      reason: 'maria $mariaLum highland $highlandLum',
    );
  });

  // FB Changed (20261225): the new moon hides the photographed surface under
  // the night layer, so it stays dark.
  test('the photographed new moon stays dark', () async {
    final ui.Image surface = await loadMoonSurface();
    final Uint8List pixels = await _renderPixels(
      MoonDiscPainter(phase: 0.0, surface: surface),
      120,
      120,
    );
    double sum = 0;
    int count = 0;
    for (int y = 40; y < 80; y++) {
      for (int x = 40; x < 80; x++) {
        final double dx = x - 60.0;
        final double dy = y - 60.0;
        if (dx * dx + dy * dy > 20.0 * 20.0) {
          continue;
        }
        sum += _lumAt(pixels, 120, x.toDouble(), y.toDouble());
        count++;
      }
    }
    expect(count, greaterThan(500));
    expect(sum / count, lessThan(80));
  });

  // FB Changed (20261225): at first quarter the photographed Moon keeps the
  // left side dark and the right side lit.
  test('the photographed Moon shows the dark side at first quarter', () async {
    final ui.Image surface = await loadMoonSurface();
    final Uint8List pixels = await _renderPixels(
      MoonDiscPainter(phase: 0.25, surface: surface),
      120,
      120,
    );
    final int darkSide = _lumAt(pixels, 120, 60 - 0.35 * 59, 60);
    final int litSide = _lumAt(pixels, 120, 60 + 0.35 * 59, 60);
    expect(
      litSide - darkSide,
      greaterThan(50),
      reason: 'dark $darkSide lit $litSide',
    );
  });

  // FB Changed (20261225): while the NASA picture loads the placeholder is a
  // neutral grey sphere with no spots and no bright white area.
  test('the loading placeholder is neutral grey', () async {
    final Uint8List pixels = await _renderPixels(
      MoonDiscPainter(phase: 0.5, showDrawnFallback: false),
      120,
      120,
    );
    int minLum = 255;
    int maxLum = 0;
    double sum = 0;
    int count = 0;
    for (int y = 20; y < 100; y++) {
      for (int x = 20; x < 100; x++) {
        final double dx = x - 60.0;
        final double dy = y - 60.0;
        if (dx * dx + dy * dy > 44.0 * 44.0) {
          continue;
        }
        final int lum = _lumAt(pixels, 120, x.toDouble(), y.toDouble());
        minLum = math.min(minLum, lum);
        maxLum = math.max(maxLum, lum);
        sum += lum;
        count++;
      }
    }
    final double average = sum / count;
    expect(count, greaterThan(1000));
    expect(average, greaterThan(110));
    expect(average, lessThan(195));
    expect(maxLum, lessThan(230));
    expect(maxLum - minLum, lessThan(100));
  });

  // FB Changed (20261225): the MoonDisc widget passes the loaded NASA picture
  // to its painter, so the tile really shows the real Moon.
  testWidgets('the Moon disc widget gives the loaded picture to the painter', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 120,
            child: MoonDisc(phase: 0.5),
          ),
        ),
      ),
    );
    await tester.pump();
    MoonDiscPainter readPainter() {
      final CustomPaint paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(MoonDisc),
          matching: find.byType(CustomPaint),
        ),
      );
      return paint.painter! as MoonDiscPainter;
    }

    expect(readPainter().showDrawnFallback, isFalse);
    await tester.runAsync(() async {
      await loadMoonSurface();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    final MoonDiscPainter loaded = readPainter();
    expect(loaded.surface, isNotNull);
    expect(loaded.showDrawnFallback, isFalse);
    expect(loaded.phase, 0.5);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261226): drive the real MoonDisc widget through the loading
  // state and the picture load failure, so the placeholder and drawn fallback
  // paths are checked through the widget and not only the painter.
  testWidgets('the Moon disc widget shows the placeholder then the fallback', (
    WidgetTester tester,
  ) async {
    MoonDiscPainter readPainter() {
      final CustomPaint paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(MoonDisc),
          matching: find.byType(CustomPaint),
        ),
      );
      return paint.painter! as MoonDiscPainter;
    }

    final Completer<ui.Image> pending = Completer<ui.Image>();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 120,
            child: MoonDisc(
              key: const ValueKey<String>('moon-loading'),
              phase: 0.5,
              surfaceLoader: () => pending.future,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final MoonDiscPainter loading = readPainter();
    expect(loading.surface, isNull);
    expect(loading.showDrawnFallback, isFalse);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 120,
            child: MoonDisc(
              key: const ValueKey<String>('moon-failed'),
              phase: 0.5,
              surfaceLoader: () async {
                throw StateError('missing Moon picture');
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final MoonDiscPainter failed = readPainter();
    expect(failed.surface, isNull);
    expect(failed.showDrawnFallback, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  test('the moon painter ignores sizes too small to draw', () {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    expect(
      () => MoonDiscPainter(phase: 0.5).paint(canvas, Size.zero),
      returnsNormally,
    );
    expect(
      () => MoonDiscPainter(
        phase: 0.5,
      ).paint(canvas, const Size(double.nan, 10)),
      returnsNormally,
    );
    recorder.endRecording().dispose();
  });

  // FB Changed (20261225): only a real latitude south of the equator asks for
  // the southern view. Missing or invalid values keep the northern view.
  test('the southern hemisphere check handles good and bad latitude', () {
    expect(isSouthernHemisphere(-33.86), isTrue);
    expect(isSouthernHemisphere(-0.01), isTrue);
    expect(isSouthernHemisphere(0), isFalse);
    expect(isSouthernHemisphere(40.7128), isFalse);
    expect(isSouthernHemisphere(null), isFalse);
    expect(isSouthernHemisphere(double.nan), isFalse);
    expect(isSouthernHemisphere(double.infinity), isFalse);
    expect(isSouthernHemisphere(double.negativeInfinity), isFalse);
  });

  // FB Changed (20261225): a hemisphere change turns the Moon, so the painter
  // must repaint. The same hemisphere with the same phase does not repaint.
  test('the moon painter repaints when the hemisphere changes', () {
    final MoonDiscPainter north = MoonDiscPainter(phase: 0.25);
    final MoonDiscPainter south = MoonDiscPainter(
      phase: 0.25,
      southern: true,
    );
    expect(south.shouldRepaint(north), isTrue);
    expect(north.shouldRepaint(south), isTrue);
    expect(
      south.shouldRepaint(MoonDiscPainter(phase: 0.25, southern: true)),
      isFalse,
    );
  });

  // FB Changed (20261225): in the southern hemisphere the first quarter Moon
  // is lit on the left and the last quarter Moon is lit on the right, the
  // opposite of the northern view.
  test('the southern quarters swap the lit and dark sides', () async {
    final ui.Image surface = await loadMoonSurface();
    final Uint8List firstQuarter = await _renderPixels(
      MoonDiscPainter(phase: 0.25, surface: surface, southern: true),
      120,
      120,
    );
    final int firstLeft = _lumAt(firstQuarter, 120, 60 - 0.35 * 59, 60);
    final int firstRight = _lumAt(firstQuarter, 120, 60 + 0.35 * 59, 60);
    expect(
      firstLeft - firstRight,
      greaterThan(50),
      reason: 'first quarter left $firstLeft right $firstRight',
    );
    final Uint8List lastQuarter = await _renderPixels(
      MoonDiscPainter(phase: 0.75, surface: surface, southern: true),
      120,
      120,
    );
    final int lastLeft = _lumAt(lastQuarter, 120, 60 - 0.35 * 59, 60);
    final int lastRight = _lumAt(lastQuarter, 120, 60 + 0.35 * 59, 60);
    expect(
      lastRight - lastLeft,
      greaterThan(50),
      reason: 'last quarter left $lastLeft right $lastRight',
    );
  });

  // FB Changed (20261225): the southern view turns the lunar surface half a
  // circle too, so Oceanus Procellarum moves from the upper left to the lower
  // right and the bright southern highlands move to the top.
  test('the southern full moon turns the lunar surface half a circle', () async {
    final ui.Image surface = await loadMoonSurface();
    final Uint8List pixels = await _renderPixels(
      MoonDiscPainter(phase: 0.5, surface: surface, southern: true),
      120,
      120,
    );
    final int mariaLum = _lumAt(pixels, 120, 60 + 0.58 * 59, 60 + 0.10 * 59);
    final int highlandLum = _lumAt(pixels, 120, 60, 60 - 0.45 * 59);
    expect(
      highlandLum - mariaLum,
      greaterThan(25),
      reason: 'maria $mariaLum highland $highlandLum',
    );
  });

  // FB Changed (20261225): the MoonDisc widget passes the hemisphere to its
  // painter, so the tile turns the Moon in the southern hemisphere.
  testWidgets('the Moon disc widget gives the hemisphere to the painter', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 120,
            child: MoonDisc(phase: 0.25, southern: true),
          ),
        ),
      ),
    );
    await tester.pump();
    final CustomPaint paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(MoonDisc),
        matching: find.byType(CustomPaint),
      ),
    );
    expect((paint.painter! as MoonDiscPainter).southern, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
