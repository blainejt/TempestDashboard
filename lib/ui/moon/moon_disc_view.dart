// Tempest Dashboard
// FB Changed (20261225): created this file. It loads the NASA Moon picture
// once and paints it with MoonDiscPainter. The picture is the NASA Scientific
// Visualization Studio CGI Moon Kit color map from the Lunar Reconnaissance
// Orbiter Camera, in the public domain, projected to a full near-side disc.
// Source: https://svs.gsfc.nasa.gov/4720. The bundled JPEG is a 768 px
// projection with saturation 0.55, made from the official 2k color map.

import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'moon_disc.dart';

// FB Changed (20261225): the bundled asset path for the Moon picture. The
// 768 px JPEG keeps the file small and still has more detail than the tile
// can show. The old 1024 px PNG path is kept, commented, for history.
// const String moonSurfaceAsset = 'assets/moon/moon_near_side.png';
const String moonSurfaceAsset = 'assets/moon/moon_near_side.jpg';

// FB Changed (20261225): decoded once and kept for all Moon tiles.
ui.Image? _cachedMoonSurface;
Future<ui.Image>? _pendingMoonSurface;

// FB Changed (20261225): loads the Moon picture. A failed load is not kept, so
// a later call can try again.
Future<ui.Image> loadMoonSurface() {
  final ui.Image? cached = _cachedMoonSurface;
  if (cached != null) {
    return Future<ui.Image>.value(cached);
  }
  final Future<ui.Image>? pending = _pendingMoonSurface;
  if (pending != null) {
    return pending;
  }
  final Future<ui.Image> load = _decodeMoonSurface();
  _pendingMoonSurface = load;
  return load.then(
    (ui.Image image) {
      _cachedMoonSurface = image;
      _pendingMoonSurface = null;
      return image;
    },
    onError: (Object error, StackTrace stack) {
      _pendingMoonSurface = null;
      Error.throwWithStackTrace(error, stack);
    },
  );
}

// FB Changed (20261225): decodes the bundled picture and disposes the codec.
Future<ui.Image> _decodeMoonSurface() async {
  final ByteData data = await rootBundle.load(moonSurfaceAsset);
  final ui.Codec codec = await ui.instantiateImageCodec(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  try {
    final ui.FrameInfo frame = await codec.getNextFrame();
    return frame.image;
  } finally {
    codec.dispose();
  }
}

// FB Changed (20261225): true when the saved latitude is south of the equator.
// A missing or invalid latitude keeps the northern view, the old look.
bool isSouthernHemisphere(double? latitude) =>
    latitude != null && latitude.isFinite && latitude < 0;

// FB Changed (20261225): the Moon disc widget. It shows the drawn fallback
// Moon until the NASA picture is ready, then repaints with the real surface
// and the phase lighting.
class MoonDisc extends StatefulWidget {
  // FB Changed (20261225): the widget takes the hemisphere, so the Moon turns
  // for the southern hemisphere. The old constructor line is kept, commented,
  // for history.
  // const MoonDisc({super.key, required this.phase});
  // FB Changed (20261226): the old constructor line is kept, commented, for
  // history.
  // const MoonDisc({super.key, required this.phase, this.southern = false});
  // FB Changed (20261226): an optional picture loader lets tests show the
  // loading placeholder and the load-failure fallback with the real widget.
  // The default keeps the bundled NASA picture.
  const MoonDisc({
    super.key,
    required this.phase,
    this.southern = false,
    this.surfaceLoader = loadMoonSurface,
  });

  // FB Changed (20261226): the old field block is kept, commented, for
  // history because the new constructor sits above it.
  // final double phase;
  // FB Changed (20261225): true turns the Moon half a circle for the southern
  // hemisphere.
  // final bool southern;
  // FB Changed (20261226): the phase, hemisphere and picture loader fields are
  // declared below the constructor.
  final double phase;
  final bool southern;
  // FB Changed (20261226): loads the Moon picture. Null means loadMoonSurface.
  final Future<ui.Image> Function() surfaceLoader;

  @override
  State<MoonDisc> createState() => _MoonDiscState();
}

class _MoonDiscState extends State<MoonDisc> {
  ui.Image? _surface;
  // FB Changed (20261225): true only after the picture fails to load. Until
  // then the painter shows a neutral grey placeholder, not the old spotted
  // drawing.
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      // FB Changed (20261226): use the widget's picture loader so tests can
      // show the placeholder and the load-failure fallback. The old line is
      // kept, commented, for history.
      // final ui.Image image = await loadMoonSurface();
      final ui.Image image = await widget.surfaceLoader();
      if (!mounted) {
        return;
      }
      setState(() => _surface = image);
    } catch (error) {
      // Keep the drawn fallback Moon if the bundled picture cannot load.
      debugPrint('Moon picture could not load: $error');
      if (!mounted) {
        return;
      }
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: MoonDiscPainter(
        phase: widget.phase,
        // FB Changed (20261225): pass the hemisphere to the painter.
        southern: widget.southern,
        surface: _surface,
        showDrawnFallback: _failed,
      ),
      child: const SizedBox.expand(),
    );
  }
}
