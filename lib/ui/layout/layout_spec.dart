// Tempest Console
// FB Changed (20261212): created this file. It turns a layout JSON file into
// pages, a grid and tiles. Nothing about a layout is written in Dart.
// FB Changed (20261213): added copyWith and toJson so the layout editor can
// change a tile and save the result as a normal layout JSON file.

import '../../core/json_read.dart';
import '../../core/validate.dart';

class GridSpec {
  const GridSpec({
    required this.columns,
    required this.rowHeight,
    required this.gap,
    required this.padding,
  });

  final int columns;
  final double rowHeight;
  final double gap;
  final double padding;

  GridSpec copyWith({
    int? columns,
    double? rowHeight,
    double? gap,
    double? padding,
  }) {
    return GridSpec(
      columns: columns ?? this.columns,
      rowHeight: rowHeight ?? this.rowHeight,
      gap: gap ?? this.gap,
      padding: padding ?? this.padding,
    );
  }

  static GridSpec fromJson(Map<String, dynamic> json) {
    final read = JsonRead(json, 'grid');
    return GridSpec(
      columns: read.intOr('columns', 12).clamp(1, 48),
      rowHeight: read.doubleOr('rowHeight', 96),
      gap: read.doubleOr('gap', 8),
      padding: read.doubleOr('padding', 12),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'columns': columns,
        'rowHeight': rowHeight,
        'gap': gap,
        'padding': padding,
      };
}

// FB Changed (20261223): writes a whole tile grid value as an integer, so a
// layout with no half steps keeps the old file form. A half step is written as
// a decimal.
Object gridNumber(double value) {
  return value == value.roundToDouble() ? value.toInt() : value;
}

class TileSpec {
  const TileSpec({
    required this.id,
    required this.type,
    required this.title,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.options = const <String, dynamic>{},
  });

  final String id;
  final String type;
  final String title;
  // FB Changed (20261223): tile positions and sizes can use half steps now, so
  // they are decimals. Whole values from an old layout load unchanged. The old
  // whole-number fields are kept, commented, for history.
  // final int x;
  // final int y;
  // final int w;
  // final int h;
  final double x;
  final double y;
  final double w;
  final double h;
  final Map<String, dynamic> options;

  String optionString(String key, String fallback) {
    final value = options[key];
    return value is String ? value : fallback;
  }

  int optionInt(String key, int fallback) {
    final value = options[key];
    return value is num ? value.toInt() : fallback;
  }

  double optionDouble(String key, double fallback) {
    final value = options[key];
    return value is num ? value.toDouble() : fallback;
  }

  bool optionBool(String key, bool fallback) {
    final value = options[key];
    return value is bool ? value : fallback;
  }

  TileSpec copyWith({
    String? id,
    String? type,
    String? title,
    // FB Changed (20261223): copy half-step positions and sizes. The old
    // whole-number parameters are kept, commented, for history.
    // int? x,
    // int? y,
    // int? w,
    // int? h,
    double? x,
    double? y,
    double? w,
    double? h,
    Map<String, dynamic>? options,
  }) {
    return TileSpec(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      x: x ?? this.x,
      y: y ?? this.y,
      w: w ?? this.w,
      h: h ?? this.h,
      options: options ?? this.options,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type,
        'title': title,
        // FB Changed (20261223): grid values may be half steps now. Whole
        // values still write as integers. The old lines are kept, commented,
        // for history.
        // 'x': x,
        // 'y': y,
        // 'w': w,
        // 'h': h,
        'x': gridNumber(x),
        'y': gridNumber(y),
        'w': gridNumber(w),
        'h': gridNumber(h),
        'options': options,
      };
}

class PageSpec {
  const PageSpec({required this.id, required this.name, required this.tiles});

  final String id;
  final String name;
  final List<TileSpec> tiles;

  PageSpec copyWith({String? id, String? name, List<TileSpec>? tiles}) {
    return PageSpec(
      id: id ?? this.id,
      name: name ?? this.name,
      tiles: tiles ?? this.tiles,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'tiles': tiles.map((tile) => tile.toJson()).toList(growable: false),
      };
}

/// Height in pixels for a page. An empty page has zero height, so a saved empty
/// page cannot make a negative SizedBox.
double pagePixelHeight(PageSpec page, GridSpec grid) {
  // FB Changed (20261223): tile heights can be half steps now, so the page
  // height is summed as a decimal. The old whole-number fold is kept,
  // commented, for history.
  // final maxY = page.tiles.fold<int>(
  //   0,
  //   (value, tile) => tile.y + tile.h > value ? tile.y + tile.h : value,
  // );
  final maxY = page.tiles.fold<double>(
    0.0,
    (value, tile) => tile.y + tile.h > value ? tile.y + tile.h : value,
  );
  if (maxY <= 0) {
    return 0;
  }
  return maxY * grid.rowHeight + (maxY - 1) * grid.gap;
}

class LayoutSpec {
  const LayoutSpec({
    required this.id,
    required this.name,
    required this.grid,
    required this.pages,
  });

  final String id;
  final String name;
  final GridSpec grid;
  final List<PageSpec> pages;

  LayoutSpec copyWith({
    String? id,
    String? name,
    GridSpec? grid,
    List<PageSpec>? pages,
  }) {
    return LayoutSpec(
      id: id ?? this.id,
      name: name ?? this.name,
      grid: grid ?? this.grid,
      pages: pages ?? this.pages,
    );
  }

  static LayoutSpec fromJson(Map<String, dynamic> json) {
    final errors = validateLayout(json);
    if (errors.isNotEmpty) {
      throw FormatException(errors.join('; '));
    }
    final read = JsonRead(json, 'layout');
    final grid = GridSpec.fromJson(read.requireMap('grid'));
    final pages = <PageSpec>[];
    for (final page in read.requireList('pages')) {
      if (page is! Map<String, dynamic>) {
        continue;
      }
      final pageRead = JsonRead(page, 'page');
      final tiles = <TileSpec>[];
      for (final tile in pageRead.requireList('tiles')) {
        if (tile is! Map<String, dynamic>) {
          continue;
        }
        final tileRead = JsonRead(tile, 'tile');
        // FB Changed (20261214): the UV tile is retired and its data lives in
        // the sun tile. Read the type first and skip a retired tile, so an old
        // layout has no empty or duplicate tile after the upgrade. The old
        // type line is kept for history.
        // type: tileRead.requireString('type'),
        final type = tileRead.requireString('type');
        // FB Changed (20261214): the Now tile is retired too. Drop an old tile
        // so the separate temperature and wind tiles are the only view. The
        // old UV line is kept for history.
        // if (type == 'uv') {
        //   continue;
        // }
        // FB Changed (20261220): the combined Sun and moon tile is retired too.
        // It is dropped like the other retired tiles, so an old layout has no
        // empty tile left behind. The old line is kept, commented, for
        // history.
        // if (type == 'uv' || type == 'current') {
        if (type == 'uv' || type == 'current' || type == 'astronomy') {
          continue;
        }
        tiles.add(TileSpec(
          id: tileRead.requireString('id'),
          type: type,
          title: tileRead.stringOr('title', tileRead.stringOr('type', 'Tile')),
          // FB Changed (20261223): tile positions and sizes can be half
          // steps. Whole values from an old layout load the same. The old
          // whole-number reads are kept, commented, for history.
          // x: tileRead.intOr('x', 0),
          // y: tileRead.intOr('y', 0),
          // w: tileRead.intOr('w', 1).clamp(1, grid.columns),
          // h: tileRead.intOr('h', 1).clamp(1, 24),
          x: tileRead.doubleOr('x', 0),
          y: tileRead.doubleOr('y', 0),
          // FB Changed (20261223): use the shared size limits from
          // validate.dart. The old clamp lines are kept, commented, for
          // history.
          // w: tileRead.doubleOr('w', 1).clamp(0.5, grid.columns).toDouble(),
          // h: tileRead.doubleOr('h', 1).clamp(0.5, 24).toDouble(),
          w: tileRead.doubleOr('w', 1)
              .clamp(tileMinSize, grid.columns)
              .toDouble(),
          h: tileRead.doubleOr('h', 1)
              .clamp(tileMinSize, tileMaxFileHeight)
              .toDouble(),
          options: tileRead.optionalMap('options') ?? const <String, dynamic>{},
        ));
      }
      pages.add(PageSpec(
        id: pageRead.stringOr('id', 'page${pages.length}'),
        name: pageRead.stringOr('name', 'Page ${pages.length + 1}'),
        tiles: tiles,
      ));
    }
    return LayoutSpec(
      id: read.requireString('id'),
      name: read.stringOr('name', read.requireString('id')),
      grid: grid,
      pages: pages,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schema': 'tempest.layout/1',
        'id': id,
        'name': name,
        'grid': grid.toJson(),
        'pages': pages.map((page) => page.toJson()).toList(growable: false),
      };
}
