// Tempest Dashboard
// FB Changed (20261226): created this file. The layout preview draws the page
// tiles as colored empty boxes with no data, inside a frame that keeps the
// current app window aspect ratio, using the same grid math as the dashboard.

import 'dart:math' as math;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'layout_spec.dart';

/// FB Changed (20261226): border colors of the preview tiles. Each tile on the
/// page takes the next color, so its border is easy to tell apart. The list
/// repeats when a page has more tiles than colors.
const List<Color> layoutPreviewColors = <Color>[
  Color(0xFFFF6B6B),
  Color(0xFF4ECDC4),
  Color(0xFFFFD166),
  Color(0xFF748FFC),
  Color(0xFFB197FC),
  Color(0xFF69DB7C),
  Color(0xFFFFA94D),
  Color(0xFF4DABF7),
  Color(0xFFF783AC),
  Color(0xFFA9E34B),
  Color(0xFF38D9A9),
  Color(0xFFE599F7),
];

// FB Changed (20261227): the accent color now also tints the fill, not only
// the border. The old doc lines are kept, commented, for history.
// /// FB Changed (20261227): the border color of the tile at [index] on its page.
// /// The editor tile rows and the preview use this same function, so their
// /// borders match.
/// FB Changed (20261227): the accent color of the tile at [index] on its page.
/// The editor tile rows and the preview use this same color for their border
/// and fill.
Color layoutPreviewColor(int index) =>
    layoutPreviewColors[index % layoutPreviewColors.length];

/// FB Changed (20261227): the fill tint and corner radius of the preview
/// tiles. The editor tile rows use these same values, so their fill and
/// corners match the preview.
const double layoutPreviewFillOpacity = 0.16;
const double layoutPreviewCornerRadius = 3;

/// FB Changed (20261227): the full decoration of a tile in the preview and of
/// its row in the layout editor: a 2 px border in [color], a fill tinted with
/// [color] and the preview corner radius. One helper keeps both in step.
BoxDecoration layoutPreviewTileDecoration(Color color) {
  return BoxDecoration(
    color: color.withValues(alpha: layoutPreviewFillOpacity),
    border: Border.all(color: color, width: 2),
    borderRadius: BorderRadius.circular(layoutPreviewCornerRadius),
  );
}

class LayoutPreview extends StatelessWidget {
  const LayoutPreview({
    super.key,
    required this.page,
    required this.grid,
    this.windowSize,
    this.maxFrameHeight = 170,
  });

  final PageSpec page;
  final GridSpec grid;

  /// FB Changed (20261226): the app window size. Null reads the live window
  /// size of the current context, so the preview follows a resized window.
  final Size? windowSize;

  /// FB Changed (20261226): the tallest the miniature window may be, in pixels,
  /// so the preview stays little on a tall dialog.
  final double maxFrameHeight;

  @override
  Widget build(BuildContext context) {
    final screen = windowSize ?? MediaQuery.sizeOf(context);
    final windowWidth = screen.width.isFinite && screen.width > 0
        ? screen.width
        : 800.0;
    final windowHeight = screen.height.isFinite && screen.height > 0
        ? screen.height
        : 600.0;
    final widthText = windowWidth.round();
    final heightText = windowHeight.round();
    return Container(
      key: const Key('layout-preview'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.preview_outlined, size: 15),
                  SizedBox(width: 6),
                  Text(
                    'Preview',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Text(
                'Window $widthText × $heightText',
                key: const Key('layout-preview-window'),
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'No data. Colored borders show how each tile fits the page.',
            style: TextStyle(
              fontSize: 10,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final available = constraints.maxWidth.isFinite &&
                      constraints.maxWidth > 0
                  ? constraints.maxWidth
                  : 280.0;
              final cap = math.max(24.0, maxFrameHeight);
              var frameWidth = available;
              var frameHeight = frameWidth * windowHeight / windowWidth;
              if (frameHeight > cap) {
                frameHeight = cap;
                frameWidth = frameHeight * windowWidth / windowHeight;
              }
              return Center(
                child: SizedBox(
                  width: frameWidth,
                  height: frameHeight,
                  child: _PreviewWindow(
                    page: page,
                    grid: grid,
                    windowWidth: windowWidth,
                    windowHeight: windowHeight,
                    frameWidth: frameWidth,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PreviewWindow extends StatelessWidget {
  const _PreviewWindow({
    required this.page,
    required this.grid,
    required this.windowWidth,
    required this.windowHeight,
    required this.frameWidth,
  });

  final PageSpec page;
  final GridSpec grid;
  final double windowWidth;
  final double windowHeight;
  final double frameWidth;

  @override
  Widget build(BuildContext context) {
    final scale = frameWidth / windowWidth;
    // FB Changed (20261226): the top bar and footer heights are plain strips,
    // so the preview shows the page area with no text or data.
    final topBar = 56.0 * scale;
    final footer = 34.0 * scale;
    final pad = grid.padding * scale;
    final frameHeight = windowHeight * scale;
    final viewportHeight = math.max(
      0.0,
      frameHeight - topBar - footer - pad * 2,
    );
    final pageWidth = math.max(0.0, windowWidth - grid.padding * 2);
    final cell = grid.columns > 0
        ? (pageWidth - grid.gap * (grid.columns - 1)) / grid.columns
        : 0.0;
    final pageHeight = pagePixelHeight(page, grid) * scale;
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF0E131A),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Stack(
          children: <Widget>[
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: topBar,
              child: ColoredBox(color: Colors.white.withValues(alpha: 0.08)),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: footer,
              child: ColoredBox(color: Colors.white.withValues(alpha: 0.05)),
            ),
            Positioned(
              left: pad,
              top: topBar + pad,
              width: math.max(0.0, frameWidth - pad * 2),
              height: viewportHeight,
              child: ClipRect(
                child: page.tiles.isEmpty
                    ? Center(
                        child: Text(
                          'No tiles',
                          style: TextStyle(
                            fontSize: 9,
                            color: Colors.white.withValues(alpha: 0.45),
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        child: SizedBox(
                          height: pageHeight,
                          child: Stack(
                            children: <Widget>[
                              for (var i = 0; i < page.tiles.length; i++)
                                _tileBox(page.tiles[i], i, cell, scale),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            // FB Changed (20261226): a tall page scrolls inside the window
            // frame. This small cue says that the tiles below the edge are
            // there, not gone. These lines are new.
            if (page.tiles.isNotEmpty && pageHeight > viewportHeight + 0.5)
              Positioned(
                right: 2,
                bottom: footer + 2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xAA0E131A),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                    child: Text(
                      'scrolls',
                      style: TextStyle(
                        fontSize: 8,
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tileBox(TileSpec tile, int index, double cell, double scale) {
    // FB Changed (20261227): the color comes from the shared helper so the
    // editor rows use the same color. The old line is kept, commented, for
    // history.
    // final color = layoutPreviewColors[index % layoutPreviewColors.length];
    final color = layoutPreviewColor(index);
    final left = tile.x * (cell + grid.gap) * scale;
    final top = tile.y * (grid.rowHeight + grid.gap) * scale;
    final width = math.max(
      2.0,
      (tile.w * cell + (tile.w - 1) * grid.gap) * scale,
    );
    final height = math.max(
      2.0,
      (tile.h * grid.rowHeight + (tile.h - 1) * grid.gap) * scale,
    );
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Container(
        key: ValueKey<String>('layout-preview-tile-${tile.id}'),
        // FB Changed (20261227): the whole decoration now comes from the shared
        // helper, so the editor rows use this exact same style. The old block
        // is kept, commented, for history.
        /*
        decoration: BoxDecoration(
          // FB Changed (20261227): the fill tint and corner radius come from
          // the shared values so the editor rows match the preview. The old
          // lines are kept, commented, for history.
          // color: color.withValues(alpha: 0.16),
          color: color.withValues(alpha: layoutPreviewFillOpacity),
          border: Border.all(color: color, width: 2),
          // borderRadius: BorderRadius.circular(3),
          borderRadius: BorderRadius.circular(layoutPreviewCornerRadius),
        ),
        */
        decoration: layoutPreviewTileDecoration(color),
      ),
    );
  }
}
