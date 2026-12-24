// Tempest Console
// FB Changed (20261212): created this file. It wraps every tile with its title,
// its theme surface and a boundary that catches build errors for that tile.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// FB Changed (20261214): the frame writes the data time with the same clock
// and date form as the tiles.
import '../../core/time_format.dart';
import '../../state/providers.dart';

class TileFrame extends ConsumerWidget {
  const TileFrame({
    super.key,
    required this.title,
    required this.child,
    // FB Changed (20261214): the time of the data inside the tile. A null
    // time hides the line; an image tile already prints its own fetch time.
    this.updatedAt,
  });

  final String title;
  final Widget child;
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // FB Changed (20261214): the frame needs the whole controller for the
    // 12/24 hour choice. The old line is kept for history.
    // final theme = ref.watch(appControllerProvider).theme;
    final controller = ref.watch(appControllerProvider);
    final theme = controller.theme;
    final radius = theme?.radius ?? 10;
    return Container(
      decoration: BoxDecoration(
        color: theme?.surface ?? const Color(0xFF0B1826),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: (theme?.grid ?? const Color(0xFF1C3047)).withValues(alpha: 0.7),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // FB Changed (20261214): the title row now holds the update time at
          // the right, so every tile shows when its data is from. The old
          // title-only line is kept for history.
          // Padding(
          //   padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
          //   child: Text(
          //     title.toUpperCase(),
          //     overflow: TextOverflow.ellipsis,
          //     style: TextStyle(
          //       fontSize: theme?.titleSize ?? 13,
          //       letterSpacing: (theme?.letterSpacing ?? 1) * 0.8,
          //       color: theme?.textDim ?? const Color(0xFF8AA4BD),
          //       fontWeight: FontWeight.w600,
          //     ),
          //   ),
          // ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
            // FB Changed (20261224): a narrow title row shows the full title
            // on its own line and the update time below it, so a one column
            // tile no longer cuts off its title. The old Row line is kept,
            // commented, for history.
            // child: Row(
            /*
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    title.toUpperCase(),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: theme?.titleSize ?? 13,
                      letterSpacing: (theme?.letterSpacing ?? 1) * 0.8,
                      color: theme?.textDim ?? const Color(0xFF8AA4BD),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (updatedAt != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    _updatedLabel(updatedAt!, controller.profile.hour12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      color: (theme?.textDim ?? const Color(0xFF8AA4BD))
                          .withValues(alpha: 0.85),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
            */
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                final TextStyle titleStyle = TextStyle(
                  fontSize: theme?.titleSize ?? 13,
                  letterSpacing: (theme?.letterSpacing ?? 1) * 0.8,
                  color: theme?.textDim ?? const Color(0xFF8AA4BD),
                  fontWeight: FontWeight.w600,
                );
                final TextStyle updatedStyle = TextStyle(
                  fontSize: 9.5,
                  color: (theme?.textDim ?? const Color(0xFF8AA4BD)).withValues(
                    alpha: 0.85,
                  ),
                  fontWeight: FontWeight.w500,
                );
                final String updatedText = updatedAt == null
                    ? ''
                    : _updatedLabel(updatedAt!, controller.profile.hour12);
                if (box.maxWidth < 160.0) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          title.toUpperCase(),
                          maxLines: 1,
                          style: titleStyle,
                        ),
                      ),
                      if (updatedAt != null) ...<Widget>[
                        const SizedBox(height: 1),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            updatedText,
                            maxLines: 1,
                            style: updatedStyle,
                          ),
                        ),
                      ],
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        title.toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle,
                      ),
                    ),
                    if (updatedAt != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        updatedText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: updatedStyle,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
              child: _TileBoundary(child: child),
            ),
          ),
        ],
      ),
    );
  }
}

/// FB Changed (20261214): "Updated 13:25" for today's data, with a short date
/// in front when the data is older. The owner's 12/24 hour choice is used.
String _updatedLabel(DateTime time, bool hour12) {
  final local = time.toLocal();
  final now = DateTime.now();
  final sameDay =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  final stamp = sameDay
      ? clock(time, hour12: hour12)
      : '${dayMonth(time)} ${clock(time, hour12: hour12)}';
  return 'Updated $stamp';
}

class _TileBoundary extends StatefulWidget {
  const _TileBoundary({required this.child});

  final Widget child;

  @override
  State<_TileBoundary> createState() => _TileBoundaryState();
}

class _TileBoundaryState extends State<_TileBoundary> {
  Object? _error;

  @override
  void didUpdateWidget(covariant _TileBoundary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.child != widget.child) {
      _error = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Text(
          'This tile hit a problem.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            color: Colors.white.withValues(alpha: 0.6),
          ),
        ),
      );
    }
    try {
      return widget.child;
    } catch (error) {
      _error = error;
      return const SizedBox.shrink();
    }
  }
}
