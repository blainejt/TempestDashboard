// Tempest Console
// FB Changed (20261213): created this file. It is the visible layout editor.
// The owner can add or remove tiles, pick what each tile shows, resize it and
// save the result as a normal layout JSON file. All tiles are packed in their
// listed order, so the page has no holes.

// FB Changed (20261214): the editor fingerprints its state to know whether
// anything changed before it closes.
import 'dart:convert';
import 'dart:math' as math;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/validate.dart';
// FB Changed (20261226): the station picker, the location editor and the tile
// station/location option keys of Task 4/8/11.
import '../../state/app_controller.dart';
import '../../state/tile_resolution.dart';
import '../../state/providers.dart';
import '../help/help_window.dart';
// FB Changed (20261220): the ISS tile row has a button that opens the ISS
// settings dialog for the location override and day count.
import '../iss/iss_dialog.dart';
// FB Changed (20261220): the tile list now scrolls inside a wide, always
// visible scrollbar that works on a touch screen.
import '../scroll_area.dart';
// FB Changed (20261226): the row shows the station picker and the location
// editor for station and location tiles.
import 'location_editor.dart';
import 'station_picker.dart';
import 'layout_spec.dart';
// FB Changed (20261226): the no-data preview next to the tile list.
import 'layout_preview.dart';

class LayoutEditorScreen extends ConsumerStatefulWidget {
  const LayoutEditorScreen({super.key});

  @override
  ConsumerState<LayoutEditorScreen> createState() => _LayoutEditorScreenState();
}

class _LayoutEditorScreenState extends ConsumerState<LayoutEditorScreen> {
  late LayoutSpec _layout;
  late final TextEditingController _name;
  late final TextEditingController _pageName;
  final Map<String, TextEditingController> _titles =
      <String, TextEditingController>{};
  int _page = 0;
  int _nextId = 1;
  bool _saving = false;
  // FB Changed (20261226): null follows the default visibility rule; true or
  // false is the owner's Preview button choice. This line is new.
  bool? _previewOpen;
  // FB Changed (20261214): the state when the editor opened. A different
  // signature means unsaved changes.
  late final String _initialSignature;

  @override
  void initState() {
    super.initState();
    final current = ref.read(appControllerProvider).layout;
    // FB Changed (20261226): sort each page into dashboard display order when
    // the editor opens, so the list order matches the tiles on screen. The old
    // assignment line is kept, commented, for history.
    // _layout = _copy(current) ?? _emptyLayout();
    _layout = _sortPagesForEditing(_copy(current) ?? _emptyLayout());
    // A saved custom layout keeps its name; a built-in copy gets a clear name
    // so the Settings list does not show two identical entries.
    _name = TextEditingController(
      text: _layout.id == 'custom'
          ? _layout.name
          : '${_layout.name} (my layout)',
    );
    _pageName = TextEditingController(text: _layout.pages.first.name);
    for (final page in _layout.pages) {
      for (final tile in page.tiles) {
        _titles[tile.id] = TextEditingController(text: tile.title);
        _nextId++;
      }
    }
    // FB Changed (20261214): remember the opening state for the close check.
    _initialSignature = _signature();
  }

  // FB Changed (20261215): the dialog route that owns this screen. The help
  // window opened from this screen closes with it, and help opened from
  // another dialog stays open.
  ModalRoute<dynamic>? _helpRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _helpRoute = ModalRoute.of(context);
  }

  @override
  void dispose() {
    // FB Changed (20261215): closes the help window only if this dialog
    // opened it. The old unconditional close is kept, commented, for history.
    // closeHelpWindow();
    closeHelpWindow(_helpRoute);
    _name.dispose();
    _pageName.dispose();
    for (final controller in _titles.values) {
      controller.dispose();
    }
    super.dispose();
  }

  static LayoutSpec? _copy(LayoutSpec? value) {
    if (value == null) {
      return null;
    }
    try {
      return LayoutSpec.fromJson(value.toJson());
    } catch (_) {
      return null;
    }
  }

  /// FB Changed (20261226): the dashboard draws tiles at their x and y. Sort
  /// the editor list by the top edge, then the left edge, so a saved layout
  /// whose list order differs from its positions shows the real order. Tiles
  /// with equal positions keep their saved order.
  static LayoutSpec _sortPagesForEditing(LayoutSpec layout) {
    List<TileSpec> sortedTiles(List<TileSpec> tiles) {
      final indexed = tiles.asMap().entries.toList(growable: false);
      indexed.sort((a, b) {
        final byY = a.value.y.compareTo(b.value.y);
        if (byY != 0) {
          return byY;
        }
        final byX = a.value.x.compareTo(b.value.x);
        if (byX != 0) {
          return byX;
        }
        return a.key.compareTo(b.key);
      });
      return indexed.map((entry) => entry.value).toList(growable: false);
    }

    return layout.copyWith(
      pages: layout.pages
          .map((page) => page.copyWith(tiles: sortedTiles(page.tiles)))
          .toList(growable: false),
    );
  }

  static LayoutSpec _emptyLayout() {
    return const LayoutSpec(
      id: 'custom',
      name: 'My layout',
      grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(id: 'main', name: 'Main', tiles: <TileSpec>[]),
      ],
    );
  }

  PageSpec get _currentPage {
    if (_page < 0 || _page >= _layout.pages.length) {
      _page = 0;
    }
    return _layout.pages[_page];
  }

  void _setPage(PageSpec page) {
    final pages = List<PageSpec>.from(_layout.pages);
    pages[_page] = page;
    setState(() => _layout = _layout.copyWith(pages: pages));
  }

  void _selectPage(int index) {
    setState(() {
      _page = index;
      _pageName.text = _layout.pages[index].name;
    });
  }

  void _setTiles(List<TileSpec> tiles) {
    _setPage(_currentPage.copyWith(tiles: _pack(tiles)));
  }

  /// Pack tiles in their list order. Each tile goes as far left as possible,
  /// under the shortest column span. This removes holes after add, remove and
  /// resize, without a drag-and-drop layer.
  /// FB Changed (20261226): the pack keeps the editor list order visible on
  /// the page. A later tile never goes above the previous tile's top edge and,
  /// on the same top edge, never left of the previous left edge. The old doc
  /// lines above are kept, commented, for history. The old pack chose any
  /// lowest hole, so a later tile could appear beside or above an earlier one.
  List<TileSpec> _pack(List<TileSpec> tiles) {
    // FB Changed (20261223): packing now works in half grid steps, so a tile
    // can be 2.5 columns wide or 2.5 rows tall. A whole-number layout packs
    // exactly as before. The old whole-number packing is kept, commented, for
    // history.
    // final columns = _layout.grid.columns;
    // final heights = List<int>.filled(columns, 0);
    // final result = <TileSpec>[];
    // for (final tile in tiles) {
    //   final w = tile.w.clamp(1, columns);
    //   var bestX = 0;
    //   var bestY = 1 << 30;
    //   for (var x = 0; x <= columns - w; x++) {
    //     var y = 0;
    //     for (var i = x; i < x + w; i++) {
    //       y = math.max(y, heights[i]);
    //     }
    //     if (y < bestY) {
    //       bestY = y;
    //       bestX = x;
    //     }
    //   }
    //   final placed = tile.copyWith(x: bestX, y: bestY, w: w);
    //   result.add(placed);
    //   for (var i = bestX; i < bestX + w; i++) {
    //     heights[i] = bestY + placed.h;
    //   }
    // }
    // return result;
    final columns = _layout.grid.columns;
    // FB Changed (20261223): the packing unit comes from the shared size step,
    // so a change to the step also moves the packing grid. The old literal 2
    // lines are kept, commented, for history.
    // final halfColumns = columns * 2;
    final unitsPerColumn = (1 / tileSizeStep).round();
    final halfColumns = columns * unitsPerColumn;
    final heights = List<int>.filled(halfColumns, 0);
    final result = <TileSpec>[];
    // FB Changed (20261226): top-left of the previous tile in half steps. A
    // later tile is placed after it in reading order. These lines are new.
    var lastX = 0;
    var lastY = 0;
    for (final tile in tiles) {
      // final wHalf = math.max(1, math.min(halfColumns, (tile.w * 2).round()));
      // final hHalf = math.max(1, (tile.h * 2).round());
      final wHalf = math.max(
        1,
        math.min(halfColumns, (tile.w * unitsPerColumn).round()),
      );
      final hHalf = math.max(1, (tile.h * unitsPerColumn).round());
      var bestX = 0;
      var bestY = 1 << 30;
      for (var x = 0; x <= halfColumns - wHalf; x++) {
        var y = 0;
        for (var i = x; i < x + wHalf; i++) {
          y = math.max(y, heights[i]);
        }
        // FB Changed (20261226): lift a candidate that would break the reading
        // order. To the left of the previous tile it starts one half step
        // lower; to the right or on the same left edge it never starts above
        // the previous top edge. The old candidate test is kept, commented,
        // for history. The loop above is unchanged; the lines below are new.
        // if (y < bestY) {
        if (x < lastX) {
          y = math.max(y, lastY + 1);
        } else {
          y = math.max(y, lastY);
        }
        if (y < bestY) {
          bestY = y;
          bestX = x;
        }
      }
      // FB Changed (20261223): positions and widths use the shared unit. The
      // old literal 2.0 lines are kept, commented, for history.
      // final placed = tile.copyWith(
      //   x: bestX / 2.0,
      //   y: bestY / 2.0,
      //   w: wHalf / 2.0,
      // );
      final placed = tile.copyWith(
        x: bestX / unitsPerColumn,
        y: bestY / unitsPerColumn,
        w: wHalf / unitsPerColumn,
      );
      result.add(placed);
      for (var i = bestX; i < bestX + wHalf; i++) {
        heights[i] = bestY + hHalf;
      }
      // FB Changed (20261226): remember this tile for the next list tile.
      lastX = bestX;
      lastY = bestY;
    }
    return result;
  }

  void _addTile(String type) {
    var id = '${type}_$_nextId';
    final used = _layout.pages
        .expand((page) => page.tiles)
        .map((t) => t.id)
        .toSet();
    while (used.contains(id)) {
      _nextId++;
      id = '${type}_$_nextId';
    }
    final size = _defaultSize(type);
    final label = tileTypeLabels[type] ?? type;
    final tile = TileSpec(
      id: id,
      type: type,
      title: _shortTitle(label),
      x: 0,
      y: 0,
      // FB Changed (20261223): tile sizes are decimals now, so the whole
      // default size is converted. The old lines are kept, commented, for
      // history.
      // w: size.$1,
      // h: size.$2,
      w: size.$1.toDouble(),
      h: size.$2.toDouble(),
      // FB Changed (20261226): the default options take the controller now, so
      // a single listed Tempest station binds a new tile. The old line is kept,
      // commented, for history.
      // options: _defaultOptions(type),
      options: _defaultOptions(type, ref.read(appControllerProvider)),
    );
    _nextId++;
    _titles[id] = TextEditingController(text: tile.title);
    _setTiles(<TileSpec>[..._currentPage.tiles, tile]);
  }

  void _removeTile(String id) {
    _titles.remove(id)?.dispose();
    _setTiles(_currentPage.tiles.where((tile) => tile.id != id).toList());
  }

  void _moveTile(int index, int delta) {
    final tiles = List<TileSpec>.from(_currentPage.tiles);
    final next = index + delta;
    if (next < 0 || next >= tiles.length) {
      return;
    }
    final tile = tiles.removeAt(index);
    tiles.insert(next, tile);
    _setTiles(tiles);
  }

  void _changeType(TileSpec tile, String type) {
    final size = _defaultSize(type);
    final label = tileTypeLabels[type] ?? type;
    final title = _shortTitle(label);
    _titles[tile.id]?.text = title;
    _setTiles(
      _currentPage.tiles.map((item) {
        if (item.id != tile.id) {
          return item;
        }
        return item.copyWith(
          type: type,
          title: title,
          // FB Changed (20261223): tile sizes are decimals now. The old lines
          // are kept, commented, for history.
          // w: size.$1,
          // h: size.$2,
          w: size.$1.toDouble(),
          h: size.$2.toDouble(),
          // FB Changed (20261226): a type change takes the same station default
          // as a new tile. The old line is kept, commented, for history.
          // options: _defaultOptions(type),
          options: _defaultOptions(type, ref.read(appControllerProvider)),
        );
      }).toList(),
    );
  }

  void _setOption(TileSpec tile, String key, Object? value) {
    // FB Changed (20261226): read the newest tile options, so two option
    // writes in one change (latitude and longitude, or source and station id)
    // keep each other. The old line is kept, commented, for history.
    // final options = Map<String, dynamic>.from(tile.options);
    final current = _currentPage.tiles.firstWhere(
      (item) => item.id == tile.id,
      orElse: () => tile,
    );
    final options = Map<String, dynamic>.from(current.options);
    if (value == null) {
      options.remove(key);
    } else {
      options[key] = value;
    }
    _setTiles(
      _currentPage.tiles.map((item) {
        return item.id == tile.id ? item.copyWith(options: options) : item;
      }).toList(),
    );
  }

  void _addPage() {
    final number = _layout.pages.length + 1;
    final pages = List<PageSpec>.from(_layout.pages)
      ..add(
        PageSpec(id: 'page$number', name: 'Page $number', tiles: <TileSpec>[]),
      );
    setState(() {
      _layout = _layout.copyWith(pages: pages);
      _page = pages.length - 1;
      _pageName.text = pages.last.name;
    });
  }

  void _removePage() {
    if (_layout.pages.length <= 1) {
      return;
    }
    final pages = List<PageSpec>.from(_layout.pages)..removeAt(_page);
    setState(() {
      _layout = _layout.copyWith(pages: pages);
      if (_page >= pages.length) {
        _page = pages.length - 1;
      }
      _pageName.text = pages[_page].name;
    });
  }

  /// FB Changed (20261214): a text fingerprint of the whole editor state. The
  /// layout JSON covers the tiles, their options and the page names; the name
  /// field is added on top.
  String _signature() => '${_name.text}|${jsonEncode(_layout.toJson())}';

  bool get _dirty => _signature() != _initialSignature;

  /// FB Changed (20261214): close asks before unsaved work is lost. Keep
  /// editing leaves the dialog open, discard closes it, save writes the
  /// layout and then closes it.
  Future<void> _requestClose() async {
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save your layout changes?'),
        content: const Text(
          'This layout has changes that are not saved. Discard them or save '
          'them now.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop('cancel'),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('discard'),
            child: const Text('Discard changes'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('save'),
            child: const Text('Save changes'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null || choice == 'cancel') {
      return;
    }
    if (choice == 'discard') {
      Navigator.of(context).pop();
      return;
    }
    await _save();
  }

  Future<void> _save() async {
    if (_currentPage.tiles.isEmpty) {
      _showError('Add at least one tile to this page.');
      return;
    }
    final name = _name.text.trim().isEmpty ? 'My layout' : _name.text.trim();
    final saved = _layout.copyWith(
      id: 'custom',
      name: name,
      pages: _layout.pages
          .map((page) => page.copyWith(tiles: _pack(page.tiles)))
          .toList(growable: false),
    );
    // FB Changed (20261213): every page needs a tile. An empty page used to
    // save and then gave the dashboard a negative height.
    final emptyPage = saved.pages.indexWhere((page) => page.tiles.isEmpty);
    if (emptyPage >= 0) {
      _showError(
        'Page "${saved.pages[emptyPage].name}" has no tiles. Add one or remove '
        'the page.',
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(appControllerProvider).saveLayout(saved);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      _showError('Layout did not save: $error');
    }
  }

  // FB Changed (20261220): opens the ISS settings dialog from the tile setup
  // row, so the location override and day count are easy to reach on a touch
  // screen. An error shows a short message, never a crash.
  // FB Changed (20261226): the dialog edits the selected tile's options now,
  // not the profile. The old signature line is kept, commented, for history.
  // Future<void> _openIssDialog() async {
  Future<void> _openIssDialog(TileSpec tile) async {
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => IssDialog.forTile(
          controller: ref.read(appControllerProvider),
          tile: tile,
          // FB Changed (20261226): the result is written to the tile options
          // through _setOption; the old builder line stays above, commented in
          // the note, for history.
          // builder: (_) => IssDialog(controller: ref.read(appControllerProvider)),
          onApply: (latitude, longitude, days, listView) {
            _setOption(tile, tileLatitudeKey, latitude);
            _setOption(tile, tileLongitudeKey, longitude);
            _setOption(tile, tileIssDaysKey, days);
            _setOption(tile, tileIssListViewKey, listView);
          },
        ),
      );
    } catch (error) {
      if (mounted) {
        _showError('The ISS settings dialog did not open.');
      }
    }
  }

  // FB Changed (20261220): the tile data picker is a dialog with a wide scroll
  // bar that stays visible all the time, so a finger can scroll the long tile
  // list on a touch screen. The old popup menu and drop down picker are kept,
  // commented, in build and _typeField for history.
  Future<String?> _pickTileType({String? current}) async {
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return Dialog(
            insetPadding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460, maxHeight: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 8, 4),
                    child: Row(
                      children: <Widget>[
                        const Expanded(
                          child: Text(
                            'Choose tile data',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          icon: const Icon(Icons.close),
                          tooltip: 'Close tile picker',
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: ScrollArea(
                      // The picker keeps its static bar whatever the dashboard
                      // scroll bar button says.
                      alwaysVisible: true,
                      // FB Changed (20261221): the picker list is grouped and
                      // sorted now. Each group has a heading, then its tile
                      // types in alphabetical label order. The old flat
                      // ListView.builder is kept, commented, for history.
                      /*
                      builder: (context, scrollController) => ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: tileTypeLabels.length,
                        itemBuilder: (context, index) {
                          final entry =
                              tileTypeLabels.entries.elementAt(index);
                          final selected = entry.key == current;
                          return ListTile(
                            key: ValueKey<String>(
                              'tile-picker-${entry.key}',
                            ),
                            title: Text(entry.value),
                            trailing: selected
                                ? const Icon(Icons.check, size: 20)
                                : null,
                            onTap: () =>
                                Navigator.of(dialogContext).pop(entry.key),
                          );
                        },
                      ),
                      */
                      builder: (context, scrollController) => ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        children: <Widget>[
                          for (final group in tileTypeGroups) ...<Widget>[
                            Padding(
                              key: ValueKey<String>(
                                'tile-picker-group-${group.title}',
                              ),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                4,
                              ),
                              child: Text(
                                group.title,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            for (final type in group.types)
                              ListTile(
                                key: ValueKey<String>(
                                  'tile-picker-$type',
                                ),
                                title: Text(tileTypeLabels[type] ?? type),
                                trailing: type == current
                                    ? const Icon(Icons.check, size: 20)
                                    : null,
                                onTap: () =>
                                    Navigator.of(dialogContext).pop(type),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    } catch (error) {
      if (mounted) {
        _showError('The tile picker did not open.');
      }
      return null;
    }
  }

  // FB Changed (20261220): Add tile opens the tile data picker dialog. The old
  // direct _addTile call from the popup menu is kept, commented, for history.
  // void _addTileFromPicker(String type) => _addTile(type);
  Future<void> _addTileFromPicker() async {
    final type = await _pickTileType();
    if (type != null && mounted) {
      _addTile(type);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  static (int, int) _defaultSize(String type) {
    switch (type) {
      // FB Changed (20261214): the Now tile is retired. The old case is kept
      // for history.
      // case 'current':
      //   return (4, 2);
      case 'forecast':
      // FB Changed (20261228): a new Open-Meteo forecast tile has room for four
      // day rows and the credit line. This case is new.
      case 'openMeteo':
      case 'alerts':
      case 'cyclone':
        return (4, 3);
      case 'radar':
      case 'localRadar':
      case 'satellite':
        return (6, 4);
      case 'status':
        return (12, 1);
      case 'temperature':
      case 'wind':
      case 'pressure':
      // FB Changed (20261213): sun, moon and solar tiles need more room for
      // the added lines. The old cases are kept as a record.
      // case 'sun':
      // case 'moon':
      // case 'uv':
      case 'clock':
        return (3, 2);
      // FB Changed (20261213): a new rain tile gets room for the gauge and the
      // animated sky icon.
      case 'rain':
        return (4, 2);
      // FB Changed (20261215): a new spacer tile takes one full row (12 wide,
      // 1 high), so it ends the row at once. W and H can make it smaller.
      case 'spacer':
        return (12, 1);
      // FB Changed (20261213): larger default for the moon and solar tiles.
      case 'sun':
      case 'moon':
      // FB Changed (20261214): the UV tile is retired. The old case is kept for
      // history.
      // case 'uv':
        return (4, 3);
      // FB Changed (20261220): a new ISS spotting tile has room for the next
      // visible pass, its height and its directions. W and H can change it.
      case 'iss':
        return (4, 2);
      // FB Changed (20261225): a new Santa tracker tile gets room for the map,
      // the countdown and the presents. W and H can change it.
      case 'santa':
        return (4, 3);
      default:
        return (2, 2);
    }
  }

  static String _shortTitle(String label) {
    final cut = label.indexOf(' (');
    return cut < 0 ? label : label.substring(0, cut);
  }

  // FB Changed (20261226): the default options take the controller now. A new
  // Tempest station tile takes the only listed station. The old signature and
  // switch lines are kept, commented, for history.
  // static Map<String, dynamic> _defaultOptions(String type) {
  //   switch (type) {
  //     case 'pressure':
  //       return <String, dynamic>{'style': 'line'};
  //     case 'clock':
  //       return <String, dynamic>{'showSeconds': false};
  //     default:
  //       return <String, dynamic>{};
  //   }
  // }
  static Map<String, dynamic> _defaultOptions(
    String type,
    AppController controller,
  ) {
    final Map<String, dynamic> options;
    if (type == 'pressure') {
      options = <String, dynamic>{'style': 'line'};
    } else if (type == 'clock') {
      options = <String, dynamic>{'showSeconds': false};
    } else {
      options = <String, dynamic>{};
    }
    final stations = controller.tempestStations;
    if (tempestStationTileTypes.contains(type) && stations.length == 1) {
      final key = stations.first.key;
      options[tileStationSourceKey] = key.sourceId;
      options[tileStationIdKey] = '${key.stationId}';
    }
    return options;
  }

  // FB Changed (20261226): true when the editor window has room for the
  // preview by default: a wide desktop window gives it a side column, and a
  // tall window gives it a small pane above the list. On a narrow, short
  // window the Preview button opens it, so it stays available on every
  // supported window size.
  static bool _previewByDefault(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return screen.width >= 885 || screen.height >= 760;
  }

  @override
  Widget build(BuildContext context) {
    final page = _currentPage;
    // FB Changed (20261226): the effective preview state, for the body and the
    // Preview button label. This line is new.
    final showPreview = _previewOpen ?? _previewByDefault(context);
    // FB Changed (20261214): the dialog asks before it closes with unsaved
    // changes, including the system back key. The old return is kept for
    // history.
    // return Dialog(
    //   insetPadding: const EdgeInsets.all(20),
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _requestClose();
        }
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040, maxHeight: 800),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 6),
              child: Row(
                children: [
                  const Icon(Icons.dashboard_customize_outlined),
                  const SizedBox(width: 8),
                  // FB Changed (20261215): the title can shrink with an
                  // ellipsis, so the header fits on a narrow window with the
                  // Save button and the two icons. The old title line is
                  // kept, commented, for history.
                  // const Text(
                  //   'Layout editor',
                  //   style: TextStyle(
                  //     fontSize: 20,
                  //     fontWeight: FontWeight.w600,
                  //   ),
                  // ),
                  // FB Changed (20261215): the title now takes all the free
                  // room (Expanded), so the Save button, the info icon and
                  // the close X sit flush on the right side. The old Flexible
                  // title and Spacer split the free room and left the buttons
                  // short of the right edge; they are kept, commented, for
                  // history.
                  // const Flexible(
                  //   child: Text(
                  //     'Layout editor',
                  //     overflow: TextOverflow.ellipsis,
                  //     style: TextStyle(
                  //       fontSize: 20,
                  //       fontWeight: FontWeight.w600,
                  //     ),
                  //   ),
                  // ),
                  // const Spacer(),
                  const Expanded(
                    child: Text(
                      'Layout editor',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  // FB Changed (20261215): the Save layout button moved from
                  // the bottom row to the header, so it stays visible while
                  // the tile list scrolls. It is disabled while a save runs.
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined, size: 16),
                    label: const Text('Save layout'),
                  ),
                  const SizedBox(width: 4),
                  // FB Changed (20261215): help for the layout editor.
                  const HelpButton(topic: 'editor'),
                  IconButton(
                    // FB Changed (20261214): the close button now runs the
                    // unsaved check instead of closing at once.
                    // onPressed: () => Navigator.of(context).pop(),
                    onPressed: _requestClose,
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'Layout name',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      key: ValueKey<int>(_page),
                      initialValue: _page.clamp(0, _layout.pages.length - 1),
                      decoration: const InputDecoration(
                        labelText: 'Page',
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<int>>[
                        for (var i = 0; i < _layout.pages.length; i++)
                          DropdownMenuItem<int>(
                            value: i,
                            child: Text(_layout.pages[i].name),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          _selectPage(value);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: _addPage,
                    icon: const Icon(Icons.add_box_outlined),
                    tooltip: 'Add page',
                  ),
                  IconButton(
                    onPressed: _layout.pages.length > 1 ? _removePage : null,
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Remove page',
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: ValueKey<String>('page-name-${page.id}'),
                      controller: _pageName,
                      decoration: const InputDecoration(
                        labelText: 'Page name',
                        isDense: true,
                      ),
                      onChanged: (value) =>
                          _setPage(page.copyWith(name: value)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${page.tiles.length} tile${page.tiles.length == 1 ? '' : 's'}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.6),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 16),
            Expanded(
              // FB Changed (20261226): the body gives the tile list and the
              // no-data layout preview their space. The old child line is kept,
              // commented, for history.
              // child: page.tiles.isEmpty
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final list = page.tiles.isEmpty
                  ? Center(
                      child: Text(
                        'This page has no tiles.\nUse Add tile below.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                    )
                  // FB Changed (20261220): the tile list now sits inside a
                  // wide, always visible scrollbar that works on a touch
                  // screen. The old direct ListView line is kept, commented,
                  // for history.
                  // : ListView.builder(
                  // FB Changed (20261220): the layout editor tile list keeps its
                  // wide scroll bar all the time, even when dashboard pages
                  // use the dynamic bar. The old line is kept, commented, for
                  // history.
                  // : ScrollArea(
                  : ScrollArea(
                      alwaysVisible: true,
                      builder: (context, scrollController) =>
                          ListView.builder(
                            controller: scrollController,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 14),
                            itemCount: page.tiles.length,
                            itemBuilder: (context, index) {
                        final tile = page.tiles[index];
                        return _TileRow(
                          key: ValueKey<String>(tile.id),
                          tile: tile,
                          // FB Changed (20261227): the row border uses the same
                          // color as the tile border in the preview, by position
                          // on the page.
                          // FB Changed (20261227): the row fill and corners also
                          // come from this tile color and the preview style.
                          borderColor: layoutPreviewColor(index),
                          // FB Changed (20261226): the row gets the controller,
                          // so the station picker, the location editor and the
                          // saved location list follow controller changes.
                          controller: ref.watch(appControllerProvider),
                          title: _titles.putIfAbsent(
                            tile.id,
                            () => TextEditingController(text: tile.title),
                          ),
                          first: index == 0,
                          last: index == page.tiles.length - 1,
                          onTitle: (value) {
                            final tiles = page.tiles.map((item) {
                              return item.id == tile.id
                                  ? item.copyWith(title: value)
                                  : item;
                            }).toList();
                            _setTiles(tiles);
                          },
                          onType: (type) => _changeType(tile, type),
                          onWidth: (value) => _setTiles(
                            _resize(page.tiles, tile, width: value),
                          ),
                          onHeight: (value) => _setTiles(
                            _resize(page.tiles, tile, height: value),
                          ),
                          onUp: () => _moveTile(index, -1),
                          onDown: () => _moveTile(index, 1),
                          onRemove: () => _removeTile(tile.id),
                          onOption: (key, value) =>
                              _setOption(tile, key, value),
                          // FB Changed (20261220): the ISS row opens the ISS
                          // settings dialog from its tile setup.
                          // FB Changed (20261226): the callback gets this tile,
                          // so the dialog stores its values in tile options.
                          onOpenIss: _openIssDialog,
                          // FB Changed (20261220): the Tile shows field opens the
                          // tile data picker dialog from the editor.
                          onPickType: (current) =>
                              _pickTileType(current: current),
                          // FB Changed (20261223): W and H stop at the grid
                          // width and at the shared editor height limit. The
                          // old literal line is kept, commented, for history.
                          // maxHeight: 8.0,
                          maxWidth: _layout.grid.columns.toDouble(),
                          maxHeight: tileMaxEditorHeight,
                        );
                      },
                    ),
                    // FB Changed (20261220): closes ScrollArea.
                    // FB Changed (20261226): the old closing line was `),` as
                    // the old child argument. It is kept, commented, for
                    // history.
                    // ),
                    )
                  // FB Changed (20261226): the list is one child of the new
                  // body layout, which adds the preview pane.
                  ;
                  // FB Changed (20261226): the preview visibility comes from the
                  // Preview button and the window size. The old call line is
                  // kept, commented, for history.
                  // return _editorBody(context, constraints, page, list);
                  return _editorBody(
                    context,
                    constraints,
                    page,
                    list,
                    showPreview,
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
              child: Row(
                children: [
                  // FB Changed (20261220): Add tile opens the always scrollable
                  // tile data picker dialog. The old popup menu is kept,
                  // commented, for history.
                  /*
                  PopupMenuButton<String>(
                    onSelected: _addTile,
                    itemBuilder: (context) => <PopupMenuEntry<String>>[
                      for (final entry in tileTypeLabels.entries)
                        PopupMenuItem<String>(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add, size: 18),
                          SizedBox(width: 6),
                          Text('Add tile'),
                        ],
                      ),
                    ),
                  ),
                  */
                  TextButton.icon(
                    key: const Key('add-tile-button'),
                    onPressed: _addTileFromPicker,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add tile'),
                  ),
                  // FB Changed (20261226): the Preview button makes the preview
                  // reachable on a narrow or short window, and hides it when
                  // the extra room is wanted for the tile rows. It is an icon
                  // button so the footer fits a narrow window. This button is
                  // new.
                  IconButton(
                    key: const Key('layout-preview-toggle'),
                    onPressed: () =>
                        setState(() => _previewOpen = !showPreview),
                    tooltip: showPreview ? 'Hide preview' : 'Show preview',
                    icon: const Icon(Icons.preview_outlined, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Tiles fill the page in this order. Use the arrows to move one.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                  // FB Changed (20261215): the Save layout button now sits in
                  // the header. The old bottom button is kept, commented, for
                  // history.
                  /*
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined, size: 16),
                    label: const Text('Save layout'),
                  ),
                  */
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  // FB Changed (20261226): puts the no-data preview beside the tile list on a
  // wide dialog, or above the list on a narrow one. The preview always shows
  // the current page with the tile sizes and positions being edited.
  Widget _editorBody(
    BuildContext context,
    BoxConstraints constraints,
    PageSpec page,
    Widget list,
    // FB Changed (20261226): the preview visibility from the Preview button
    // and the window size. This parameter is new.
    bool showPreview,
  ) {
    // FB Changed (20261226): side-by-side needs enough width for the tile row
    // to keep its wide controls. The pane narrows on a smaller window. The old
    // threshold and fixed width are kept, commented, for history.
    // final wide = constraints.maxWidth >= 680;
    final paneWidth = math.max(
      180.0,
      math.min(300.0, constraints.maxWidth - 665.0),
    );
    final wide = constraints.maxWidth >= 845;
    // FB Changed (20261226): Hide preview gives the full width to the tile
    // list. These lines are new.
    if (!showPreview) {
      return list;
    }
    if (wide) {
      final frameMax = math.max(
        24.0,
        math.min(170.0, constraints.maxHeight - 64.0),
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(child: list),
          const VerticalDivider(width: 1),
          SizedBox(
            // FB Changed (20261226): the old fixed width is kept, commented,
            // for history.
            // width: 300,
            width: paneWidth,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: LayoutPreview(
                page: page,
                grid: _layout.grid,
                maxFrameHeight: frameMax,
              ),
            ),
          ),
        ],
      );
    }
    // FB Changed (20261226): the stacked preview also runs on a short window
    // when the Preview button asks for it; its box scrolls inside the space it
    // gets. The old guard is kept, commented, for history.
    // if (constraints.maxHeight < 430) {
    //   return list;
    // }
    final stackedFrame = math.max(
      24.0,
      math.min(130.0, constraints.maxHeight * 0.3),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.max(64.0, constraints.maxHeight * 0.45),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: LayoutPreview(
              page: page,
              grid: _layout.grid,
              maxFrameHeight: stackedFrame,
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(child: list),
      ],
    );
  }

  List<TileSpec> _resize(
    List<TileSpec> tiles,
    TileSpec tile, {
    // FB Changed (20261223): W and H use half steps now. The old whole-number
    // parameters are kept, commented, for history.
    // int? width,
    // int? height,
    double? width,
    double? height,
  }) {
    return tiles.map((item) {
      if (item.id != tile.id) {
        return item;
      }
      return item.copyWith(
        // FB Changed (20261223): clamp to the smallest tile size, the grid
        // width and the editor height limit from validate.dart. The old
        // whole-number clamps and the first half-step clamps are kept,
        // commented, for history.
        // w: (width ?? item.w).clamp(1, _layout.grid.columns),
        // h: (height ?? item.h).clamp(1, 8),
        // w: (width ?? item.w).clamp(0.5, _layout.grid.columns).toDouble(),
        // h: (height ?? item.h).clamp(0.5, 8.0).toDouble(),
        w: (width ?? item.w)
            .clamp(tileMinSize, _layout.grid.columns)
            .toDouble(),
        h: (height ?? item.h)
            .clamp(tileMinSize, tileMaxEditorHeight)
            .toDouble(),
      );
    }).toList();
  }
}

class _TileRow extends StatelessWidget {
  const _TileRow({
    super.key,
    required this.tile,
    // FB Changed (20261227): the row border color from the preview palette.
    // FB Changed (20261227): the row tile color; it sets the border color and
    // the fill tint.
    required this.borderColor,
    // FB Changed (20261226): the row gets the controller for the station
    // picker and the location editor.
    required this.controller,
    required this.title,
    required this.first,
    required this.last,
    required this.onTitle,
    required this.onType,
    required this.onWidth,
    required this.onHeight,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
    required this.onOption,
    // FB Changed (20261220): the ISS tile row opens the ISS settings dialog.
    required this.onOpenIss,
    // FB Changed (20261220): the Tile shows field opens the tile data picker.
    required this.onPickType,
    // FB Changed (20261223): the largest W (grid columns) and H (rows), so a
    // plus button turns off at the last step.
    required this.maxWidth,
    required this.maxHeight,
  });

  final TileSpec tile;
  // FB Changed (20261227): the row border color from the preview palette.
  // FB Changed (20261227): the row tile color; it sets the border color and
  // the fill tint.
  final Color borderColor;
  // FB Changed (20261226): the controller of the row's pickers and editor.
  final AppController controller;
  final TextEditingController title;
  final bool first;
  final bool last;
  final ValueChanged<String> onTitle;
  final ValueChanged<String> onType;
  // FB Changed (20261223): W and H use half steps now. The old whole-number
  // callback types are kept, commented, for history.
  // final ValueChanged<int> onWidth;
  // final ValueChanged<int> onHeight;
  final ValueChanged<double> onWidth;
  final ValueChanged<double> onHeight;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onRemove;
  final void Function(String key, Object? value) onOption;
  // FB Changed (20261220): opens the ISS settings dialog for this ISS tile.
  // FB Changed (20261226): the callback gets the tile. The old type line is
  // kept, commented, for history.
  // final VoidCallback onOpenIss;
  final ValueChanged<TileSpec> onOpenIss;
  // FB Changed (20261220): opens the tile data picker for this tile type.
  final Future<String?> Function(String current) onPickType;
  // FB Changed (20261223): the largest W (grid columns) and H (rows).
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261227): the row decoration now comes from the shared
    // preview helper, so its border, fill and corners match the preview. The
    // old radius and decoration lines are kept, commented, for history.
    // // FB Changed (20261227): the row corners match the preview tile corners.
    // // The old radius line is kept, commented, for history.
    // // final radius = BorderRadius.circular(8);
    // final radius = BorderRadius.circular(layoutPreviewCornerRadius);
    return Container(
      // FB Changed (20261227): a key on the row box lets tests read its border.
      key: ValueKey<String>('layout-editor-tile-${tile.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      // FB Changed (20261227): the 2 px border adds 2 px inside each edge. The
      // old border was 1 px, so a padding of (7, 7, 7, 5) gives the same
      // (9, 9, 9, 7) inset as before and the row keeps its exact old size. The
      // old padding lines are kept, commented, for history.
      // padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      // padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
      padding: const EdgeInsets.fromLTRB(7, 7, 7, 5),
      // FB Changed (20261227): the old decoration block is kept, commented,
      // for history. layoutPreviewTileDecoration gives the row the same
      // border, tinted fill and corners as its preview tile.
      /*
      decoration: BoxDecoration(
        // FB Changed (20261227): the row fill is the preview tint of the tile
        // color, not the old neutral fill. The old color line is kept,
        // commented, for history.
        // color: Colors.white.withValues(alpha: 0.03),
        color: borderColor.withValues(alpha: layoutPreviewFillOpacity),
        borderRadius: radius,
        // FB Changed (20261227): the row border matches the tile border in the
        // preview. The old border line is kept, commented, for history.
        // border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        border: Border.all(color: borderColor, width: 2),
      ),
      */
      decoration: layoutPreviewTileDecoration(borderColor),
      child: Column(
        children: [
          // FB Changed (20261220): the single top row is kept, commented, for
          // history. The LayoutBuilder below keeps that row on a wide window
          // and splits the controls over three rows on a narrow window, so
          // the bigger touch buttons never overflow.
          /*
          Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _smallIcon(
                    Icons.keyboard_arrow_up,
                    first ? null : onUp,
                    'Move up',
                  ),
                  _smallIcon(
                    Icons.keyboard_arrow_down,
                    last ? null : onDown,
                    'Move down',
                  ),
                ],
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<String>(
                  key: ValueKey<String>('type-${tile.id}-${tile.type}'),
                  initialValue: tile.type,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tile shows',
                    isDense: true,
                  ),
                  items: <DropdownMenuItem<String>>[
                    for (final entry in tileTypeLabels.entries)
                      DropdownMenuItem<String>(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      onType(value);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: title,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    isDense: true,
                  ),
                  onChanged: onTitle,
                ),
              ),
              const SizedBox(width: 8),
              _sizeControl('W', tile.w, onWidth),
              const SizedBox(width: 4),
              _sizeControl('H', tile.h, onHeight),
              const SizedBox(width: 2),
              IconButton(
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline, size: 18),
                tooltip: 'Remove tile',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          */
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 620) {
                return Row(
                  children: [
                    _reorderButtons(),
                    const SizedBox(width: 6),
                    // FB Changed (20261220): the field gets the context for its
                    // picker dialog mounted check. The old line is kept,
                    // commented, for history.
                    // Expanded(flex: 3, child: _typeField()),
                    Expanded(flex: 3, child: _typeField(context)),
                    const SizedBox(width: 8),
                    Expanded(flex: 3, child: _titleField()),
                    const SizedBox(width: 8),
                    // FB Changed (20261223): W and H use half steps and stop at
                    // the layout limits. The old whole-number calls are kept,
                    // commented, for history.
                    // _sizeControl('W', tile.w, onWidth),
                    // _sizeControl('H', tile.h, onHeight),
                    _dimensionControl('W', tile.w, maxWidth, onWidth),
                    const SizedBox(width: 4),
                    _dimensionControl('H', tile.h, maxHeight, onHeight),
                    const SizedBox(width: 2),
                    _removeButton(),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _reorderButtons(),
                      const SizedBox(width: 6),
                      // FB Changed (20261220): the field gets the context for
                      // its picker dialog mounted check. The old line is kept,
                      // commented, for history.
                      // Expanded(child: _typeField()),
                      Expanded(child: _typeField(context)),
                      const SizedBox(width: 4),
                      _removeButton(),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _titleField(),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // FB Changed (20261223): W and H use half steps and stop
                      // at the layout limits. The old whole-number calls are
                      // kept, commented, for history.
                      // _sizeControl('W', tile.w, onWidth),
                      // _sizeControl('H', tile.h, onHeight),
                      _dimensionControl('W', tile.w, maxWidth, onWidth),
                      _dimensionControl('H', tile.h, maxHeight, onHeight),
                    ],
                  ),
                ],
              );
            },
          ),
          // FB Changed (20261214): every tile has a text size menu, so the row
          // shows for all types. The old conditional is kept for history.
          // if (_hasOptions(tile.type)) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 12,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                // FB Changed (20261214): size steppers replace the choices
                // drop down, and the big reading gets its own stepper on the
                // tiles that show one. The old line is kept for history.
                // _textSizeMenu(),
                // FB Changed (20261215): a spacer tile has no text, so its
                // Text stepper is hidden. The old line is kept, commented,
                // for history.
                // _sizeControl('Text', _textStep('textSize'), (value) {
                //   onOption('textSize', value);
                // }),
                if (tile.type != 'spacer')
                  _sizeControl('Text', _textStep('textSize'), (value) {
                    onOption('textSize', value);
                  }),
                if (_showsValueSize(tile.type))
                  _sizeControl('Value', _textStep('valueSize'), (value) {
                    onOption('valueSize', value);
                  }),
                // FB Changed (20261215): help for the controls every tile row
                // shares: title, W, H, Text and Value.
                const HelpButton(topic: 'tileoptions', size: 14),
                if (_hasOptions(tile.type)) ..._options(context),
                // FB Changed (20261215): help for this tile type. Every type
                // in the picker has a help topic.
                HelpButton(topic: 'tile_${tile.type}', size: 14),
              ],
            ),
          ),
          // ],
        ],
      ),
    );
  }

  // FB Changed (20261220): the reorder arrows. The old inline Column in the
  // tile row is kept, commented, in build for history.
  Widget _reorderButtons() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _smallIcon(
          Icons.keyboard_arrow_up,
          first ? null : onUp,
          'Move up',
        ),
        _smallIcon(
          Icons.keyboard_arrow_down,
          last ? null : onDown,
          'Move down',
        ),
      ],
    );
  }

  // FB Changed (20261220): the tile type choice. The old inline dropdown in
  // the tile row is kept, commented, in build for history. The field now opens
  // the tile data picker dialog, so its long list has a scroll bar all the
  // time on a touch screen.
  Widget _typeField(BuildContext context) {
    // FB Changed (20261220): the old drop down is kept, commented, for
    // history.
    /*
    return DropdownButtonFormField<String>(
      key: ValueKey<String>('type-${tile.id}-${tile.type}'),
      initialValue: tile.type,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Tile shows',
        isDense: true,
      ),
      items: <DropdownMenuItem<String>>[
        for (final entry in tileTypeLabels.entries)
          DropdownMenuItem<String>(
            value: entry.key,
            child: Text(
              entry.value,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) {
        if (value != null) {
          onType(value);
        }
      },
    );
    */
    final label = tileTypeLabels[tile.type] ?? tile.type;
    return InkWell(
      key: ValueKey<String>('type-${tile.id}-${tile.type}'),
      borderRadius: BorderRadius.circular(4),
      onTap: () async {
        final value = await onPickType(tile.type);
        // FB Changed (20261220): choosing the current type does nothing, so the
        // title, size and options are not reset. The old line is kept,
        // commented, for history.
        // if (value != null && context.mounted) {
        if (value != null && value != tile.type && context.mounted) {
          onType(value);
        }
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Tile shows',
          isDense: true,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 20),
          ],
        ),
      ),
    );
  }

  // FB Changed (20261220): the tile title field. The old inline TextField in
  // the tile row is kept, commented, in build for history.
  Widget _titleField() {
    return TextField(
      controller: title,
      decoration: const InputDecoration(
        labelText: 'Title',
        isDense: true,
      ),
      onChanged: onTitle,
    );
  }

  // FB Changed (20261220): the remove tile button. The old inline IconButton in
  // the tile row is kept, commented, in build for history.
  Widget _removeButton() {
    return IconButton(
      onPressed: onRemove,
      icon: const Icon(Icons.delete_outline, size: 18),
      tooltip: 'Remove tile',
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _smallIcon(IconData icon, VoidCallback? onPressed, String tooltip) {
    return IconButton(
      onPressed: onPressed,
      // FB Changed (20261220): the reorder arrows are bigger now, so they are
      // easy to hit on a 10 inch tablet touch screen. The old icon size,
      // density and constraints are kept, commented, for history.
      // icon: Icon(icon, size: 16),
      icon: Icon(icon, size: 24),
      tooltip: tooltip,
      // visualDensity: VisualDensity.compact,
      // constraints: const BoxConstraints(minWidth: 26, minHeight: 22),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      padding: EdgeInsets.zero,
    );
  }

  Widget _sizeControl(String label, int value, ValueChanged<int> onChanged) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          // FB Changed (20261220): the Text, Value, W and H steppers now have
          // bigger text and +/- buttons, so a finger can tap them on a touch
          // screen. The old label style is kept, commented, for history.
          // style: const TextStyle(fontSize: 10, color: Colors.white54),
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        IconButton(
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
          // FB Changed (20261220): bigger minus button for touch. The old
          // lines are kept, commented, for history.
          // icon: const Icon(Icons.remove, size: 14),
          // visualDensity: VisualDensity.compact,
          // constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
          icon: const Icon(Icons.remove, size: 22),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
        ),
        SizedBox(
          // FB Changed (20261220): a wider value box so the larger number is
          // not cut. The old width and font size are kept, commented, for
          // history.
          // width: 14,
          width: 24,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            // style: const TextStyle(fontSize: 12),
            style: const TextStyle(fontSize: 14),
          ),
        ),
        IconButton(
          onPressed: value < 12 ? () => onChanged(value + 1) : null,
          // FB Changed (20261220): bigger plus button for touch. The old
          // lines are kept, commented, for history.
          // icon: const Icon(Icons.add, size: 14),
          // visualDensity: VisualDensity.compact,
          // constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
          icon: const Icon(Icons.add, size: 22),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }

  // FB Changed (20261223): the W and H stepper. It moves in half steps from
  // 0.5 to the tile limit, so the plus button turns off at the last step and
  // the minus button turns off at 0.5. It is separate from _sizeControl, which
  // keeps whole steps for Text and Value.
  Widget _dimensionControl(
    String label,
    double value,
    double max,
    ValueChanged<double> onChanged,
  ) {
    // FB Changed (20261223): the step and minimum come from validate.dart, so
    // the stepper, the editor clamp and the loader use the same limits. The
    // old local values are kept, commented, for history.
    // const double min = 0.5;
    // const double step = 0.5;
    const double min = tileMinSize;
    const double step = tileSizeStep;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        IconButton(
          onPressed: value > min ? () => onChanged(value - step) : null,
          icon: const Icon(Icons.remove, size: 22),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
        ),
        SizedBox(
          width: 36,
          child: Text(
            _formatDimension(value),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14),
          ),
        ),
        IconButton(
          onPressed: value < max ? () => onChanged(value + step) : null,
          icon: const Icon(Icons.add, size: 22),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }

  // FB Changed (20261223): a whole size shows as 4 and a half size shows as
  // 4.5, so the value box stays short.
  static String _formatDimension(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(1);
  }

  /// FB Changed (20261214): a unit choice for this tile alone. The first item
  /// keeps the profile default, so every old layout reads the same until the
  /// owner picks a unit for the tile.
  Widget _unitMenu(
    String key,
    String label,
    List<MapEntry<String, String>> items,
  ) {
    final current = tile.optionString(key, '');
    return SizedBox(
      width: 170,
      child: DropdownButtonFormField<String>(
        key: ValueKey<String>('$key-${tile.id}-$current'),
        initialValue: current,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, isDense: true),
        items: <DropdownMenuItem<String>>[
          const DropdownMenuItem<String>(
            value: '',
            child: Text('Profile default'),
          ),
          for (final item in items)
            DropdownMenuItem<String>(
              value: item.key,
              child: Text(item.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) => onOption(key, value ?? ''),
      ),
    );
  }

  // FB Changed (20261214): the drop down choices are replaced by the two
  // size steppers below. The old method is kept, commented, for history.
  /*
  /// FB Changed (20261214): the text size for this tile alone. Normal is the
  /// default, so an old layout reads the same until the owner picks a size.
  Widget _textSizeMenu() {
    final current = tile.optionString('textScale', 'normal');
    return SizedBox(
      width: 150,
      child: DropdownButtonFormField<String>(
        key: ValueKey<String>('textScale-${tile.id}-$current'),
        initialValue: current,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Text size',
          isDense: true,
        ),
        items: const <DropdownMenuItem<String>>[
          DropdownMenuItem<String>(value: 'small', child: Text('Small')),
          DropdownMenuItem<String>(value: 'normal', child: Text('Normal')),
          DropdownMenuItem<String>(value: 'large', child: Text('Large')),
          DropdownMenuItem<String>(
            value: 'xlarge',
            child: Text('Extra large'),
          ),
        ],
        onChanged: (value) => onOption('textScale', value ?? 'normal'),
      ),
    );
  }
  */

  /// FB Changed (20261214): the saved size step for a tile. Step 4 is normal.
  /// A value saved by the old textScale menu still sets the label step.
  int _textStep(String key) {
    if (key == 'textSize' && tile.optionInt('textSize', 0) == 0) {
      switch (tile.optionString('textScale', '')) {
        case 'small':
          return 3;
        case 'large':
          return 5;
        case 'xlarge':
          return 6;
        default:
          return 4;
      }
    }
    final step = tile.optionInt(key, 4);
    return step < 1 ? 1 : (step > 12 ? 12 : step);
  }

  /// FB Changed (20261214): only the tiles with a big reading get the value
  /// size stepper.
  static bool _showsValueSize(String type) => const <String>{
    'temperature',
    'wind',
    'rain',
    'pressure',
  }.contains(type);

  // FB Changed (20261226): every Tempest station tile shows the station picker
  // and every location tile shows the location editor, so their rows always
  // have options. Clock keeps its seconds switch. The old set lines are kept,
  // commented, for history.
  /*
  static bool _hasOptions(String type) => const <String>{
    'temperature',
    'wind',
    'rain',
    'pressure',
    'forecast',
    'alerts',
    'radar',
    'localRadar',
    'satellite',
    'clock',
    'iss',
  }.contains(type);
  */
  static bool _hasOptions(String type) =>
      tempestStationTileTypes.contains(type) ||
      locationTileTypes.contains(type) ||
      type == 'clock';

  // FB Changed (20261226): the station picker and the location editor sit at
  // the top of the option list. The old options body is now _typeOptions and
  // stays as it was.
  List<Widget> _options(BuildContext context) {
    return <Widget>[
      if (tempestStationTileTypes.contains(tile.type))
        StationPicker(
          controller: controller,
          tile: tile,
          onChanged: (sourceId, stationId) {
            onOption(tileStationSourceKey, sourceId);
            onOption(tileStationIdKey, stationId);
          },
        ),
      if (locationTileTypes.contains(tile.type))
        LocationEditor(
          controller: controller,
          tile: tile,
          onChanged: (latitude, longitude) {
            onOption(tileLatitudeKey, latitude);
            onOption(tileLongitudeKey, longitude);
          },
        ),
      ..._typeOptions(context),
    ];
  }

  // FB Changed (20261226): old header line kept, commented, for history.
  // List<Widget> _options(BuildContext context) {
  List<Widget> _typeOptions(BuildContext context) {
    switch (tile.type) {
      // FB Changed (20261214): the Now tile is retired. The old block is kept
      // for history.
      // case 'current':
      //   return <Widget>[
      //     _check(
      //       'Feels like',
      //       tile.optionBool('showFeelsLike', true),
      //       (value) => onOption('showFeelsLike', value),
      //     ),
      //   ];
      case 'temperature':
        return <Widget>[
          _check(
            'High and low',
            tile.optionBool('showHighLow', true),
            (value) => onOption('showHighLow', value),
          ),
          _check(
            // FB Changed (20261214): the tile label now says 24hr diff, so the
            // switch uses the same words. The old line is kept for history.
            // '24h change',
            '24hr diff',
            tile.optionBool('showDelta', true),
            (value) => onOption('showDelta', value),
          ),
          // FB Changed (20261216): optional PiConsole 3h average rate line.
          // The switch is off by default, so the tile keeps the 1h change.
          _check(
            // FB Changed (20261216): the option label no longer says PiConsole.
            // The old label is kept, commented, for history.
            // 'PiConsole 3h rate',
            '3h rate',
            tile.optionBool('showPiConsoleTrend', false),
            (value) => onOption('showPiConsoleTrend', value),
          ),
          // FB Changed (20261213): the temperature tile has a feels like line
          // now, with the same switch as the current tile.
          _check(
            'Feels like',
            tile.optionBool('showFeelsLike', true),
            (value) => onOption('showFeelsLike', value),
          ),
          _check(
            'Dew point',
            tile.optionBool('showDewPoint', true),
            (value) => onOption('showDewPoint', value),
          ),
          // FB Changed (20261214): this tile's own temperature unit.
          _unitMenu(
            'tempUnit',
            'Temperature unit',
            const <MapEntry<String, String>>[
              MapEntry<String, String>('c', 'Celsius (°C)'),
              MapEntry<String, String>('f', 'Fahrenheit (°F)'),
            ],
          ),
          // FB Changed (20261213): the old list is kept for history. It had no
          // feels like switch.
          // _check(
          //   'Dew point',
          //   tile.optionBool('showDewPoint', true),
          //   (value) => onOption('showDewPoint', value),
          // ),
        ];
      case 'wind':
        return <Widget>[
          // FB Changed (20261216): the switch now shows or hides the whole
          // wind compass (compass rose with the sock pointer), so its label
          // says so. The old label is kept, commented, for history.
          // _check(
          //   'Compass rose',
          //   tile.optionBool('showRose', true),
          //   (value) => onOption('showRose', value),
          // ),
          _check(
            'Wind compass',
            tile.optionBool('showRose', true),
            (value) => onOption('showRose', value),
          ),
          // FB Changed (20261215): the wind sock has its own switch, like the
          // compass rose.
          // FB Changed (20261216): the wind sock and the compass rose are one
          // wind compass now, so the Compass rose switch above controls the
          // whole graphic. The old separate wind sock switch is kept,
          // commented, for history.
          // _check(
          //   'Wind sock',
          //   tile.optionBool('showSock', true),
          //   (value) => onOption('showSock', value),
          // ),
          // FB Changed (20261214): this tile's own wind unit.
          _unitMenu(
            'windUnit',
            'Wind unit',
            const <MapEntry<String, String>>[
              MapEntry<String, String>('mph', 'mph'),
              MapEntry<String, String>('kph', 'km/h'),
              MapEntry<String, String>('ms', 'm/s'),
            ],
          ),
        ];
      case 'rain':
        return <Widget>[
          _check(
            'Today total',
            tile.optionBool('showToday', true),
            (value) => onOption('showToday', value),
          ),
          // FB Changed (20261214): this tile's own rain unit.
          _unitMenu(
            'rainUnit',
            'Rain unit',
            const <MapEntry<String, String>>[
              MapEntry<String, String>('in', 'Inches'),
              MapEntry<String, String>('mm', 'Millimetres'),
              MapEntry<String, String>('cm', 'Centimetres'),
            ],
          ),
        ];
      case 'pressure':
        return <Widget>[
          SizedBox(
            width: 130,
            child: DropdownButtonFormField<String>(
              key: ValueKey<String>(
                'pressure-${tile.id}-${tile.optionString('style', 'line')}',
              ),
              initialValue: tile.optionString('style', 'line'),
              decoration: const InputDecoration(
                labelText: 'Display',
                isDense: true,
              ),
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem<String>(
                  value: 'line',
                  child: Text('Line graph'),
                ),
                DropdownMenuItem<String>(value: 'gauge', child: Text('Gauge')),
              ],
              onChanged: (value) => onOption('style', value),
            ),
          ),
          // FB Changed (20261214): this tile's own pressure unit.
          _unitMenu(
            'pressureUnit',
            'Pressure unit',
            const <MapEntry<String, String>>[
              MapEntry<String, String>('mbar', 'Millibar'),
              MapEntry<String, String>('inhg', 'Inches of mercury'),
              MapEntry<String, String>('mmhg', 'Millimetres of mercury'),
              MapEntry<String, String>('hpa', 'Hectopascals'),
            ],
          ),
        ];
      case 'forecast':
      // FB Changed (20261228): the Open-Meteo forecast tile uses the same Days
      // option, from 1 to 7. These lines are new and leave the Tempest
      // forecast tile options unchanged.
      case 'openMeteo':
        return <Widget>[
          _number(
            'Days',
            tile.optionInt('count', 4),
            1,
            7,
            (value) => onOption('count', value),
          ),
        ];
      case 'alerts':
        return <Widget>[
          _number(
            'Items',
            tile.optionInt('maxItems', 4),
            1,
            6,
            (value) => onOption('maxItems', value),
          ),
        ];
      case 'radar':
      // FB Changed (20261213): the local radar tile uses the same frame and
      // loop speed controls as the national radar tile.
      case 'localRadar':
      case 'satellite':
        return <Widget>[
          _number(
            'Frames (0 = all)',
            tile.optionInt('frames', 0),
            0,
            12,
            (value) => onOption('frames', value),
          ),
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<int>(
              key: ValueKey<String>(
                'loop-${tile.id}-${tile.optionInt('loopMs', 0)}',
              ),
              initialValue: tile.optionInt('loopMs', 0),
              decoration: const InputDecoration(
                labelText: 'Loop speed',
                isDense: true,
              ),
              items: const <DropdownMenuItem<int>>[
                DropdownMenuItem<int>(value: 0, child: Text('Use Settings')),
                DropdownMenuItem<int>(value: 400, child: Text('Fast (0.4 s)')),
                DropdownMenuItem<int>(value: 700, child: Text('0.7 s')),
                DropdownMenuItem<int>(
                  value: 900,
                  child: Text('Normal (0.9 s)'),
                ),
                DropdownMenuItem<int>(value: 1400, child: Text('Slow (1.4 s)')),
                DropdownMenuItem<int>(value: 2000, child: Text('2.0 s')),
              ],
              onChanged: (value) {
                if (value == null || value == 0) {
                  onOption('loopMs', null);
                } else {
                  onOption('loopMs', value);
                }
              },
            ),
          ),
        ];
      case 'clock':
        return <Widget>[
          _check(
            'Seconds',
            tile.optionBool('showSeconds', false),
            (value) => onOption('showSeconds', value),
          ),
          Text(
            '12/24 hour and date style: Settings',
            style: TextStyle(
              fontSize: 10,
              color: Colors.white.withValues(alpha: 0.45),
            ),
          ),
        ];
      // FB Changed (20261220): the ISS tile setup opens the same dialog as
      // the tile, so latitude, longitude and days are in the layout editor too.
      case 'iss':
        return <Widget>[
          OutlinedButton.icon(
            key: const Key('iss-open-settings'),
            // FB Changed (20261226): the dialog gets this tile. The old line is
            // kept, commented, for history.
            // onPressed: onOpenIss,
            onPressed: () => onOpenIss(tile),
            icon: const Icon(Icons.satellite_alt_outlined, size: 16),
            label: const Text('ISS location and days…'),
          ),
        ];
      default:
        return const <Widget>[];
    }
  }

  Widget _check(String label, bool value, ValueChanged<bool> onChanged) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(
          value: value,
          onChanged: (next) => onChanged(next ?? false),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }

  Widget _number(
    String label,
    int value,
    int min,
    int max,
    ValueChanged<int> onChanged,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          // FB Changed (20261220): the Days, Items and Frames steppers use the
          // same bigger touch sizes as the size steppers. The old lines are
          // kept, commented, for history.
          // style: const TextStyle(fontSize: 11, color: Colors.white70),
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        IconButton(
          onPressed: value > min ? () => onChanged(value - 1) : null,
          // FB Changed (20261220): bigger minus button for touch. The old lines
          // are kept, commented, for history.
          // icon: const Icon(Icons.remove, size: 14),
          // visualDensity: VisualDensity.compact,
          // constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
          icon: const Icon(Icons.remove, size: 22),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
        ),
        Text(
          '$value',
          // FB Changed (20261220): bigger number for touch. The old style is
          // kept, commented, for history.
          // style: const TextStyle(fontSize: 12),
          style: const TextStyle(fontSize: 14),
        ),
        IconButton(
          onPressed: value < max ? () => onChanged(value + 1) : null,
          // FB Changed (20261220): bigger plus button for touch. The old lines
          // are kept, commented, for history.
          // icon: const Icon(Icons.add, size: 14),
          // visualDensity: VisualDensity.compact,
          // constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
          icon: const Icon(Icons.add, size: 22),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }
}
