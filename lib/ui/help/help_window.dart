// Tempest Console
// FB Changed (20261215): created this file. It holds a small info button (i in
// a circle) and a floating help window. The window sits in the app overlay and
// has no barrier, so the dialog under it stays open for edits while the help
// text is read. Drag the title bar of the window to move it. The help text
// itself lives in help_topics.dart.

import 'dart:math' as math;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'help_topics.dart';
// FB Changed (20261220): the help text now scrolls inside a wide, always
// visible scrollbar that works on a touch screen.
import '../scroll_area.dart';

// FB Changed (20261215): the topics are exported, so a caller that shows or
// checks help text needs only this import. The old single-file version held
// the topics here; they moved to help_topics.dart.
export 'help_topics.dart';

OverlayEntry? _openHelp;

// FB Changed (20261215): the dialog route that opened the help window. A
// dialog closes only the help it opened, so closing the layout editor does not
// remove help opened from Settings.
ModalRoute<dynamic>? _openHelpRoute;

/// FB Changed (20261215): closes the floating help window. When [owner] is
/// given, the window closes only if that route opened it. With null it always
/// closes. The overlay can already be gone when the app closes, so a failed
/// remove is ignored on purpose.
void closeHelpWindow([ModalRoute<dynamic>? owner]) {
  final entry = _openHelp;
  if (entry == null) {
    return;
  }
  if (owner != null && !identical(owner, _openHelpRoute)) {
    return;
  }
  _openHelp = null;
  _openHelpRoute = null;
  try {
    if (entry.mounted) {
      entry.remove();
    }
  } catch (_) {
    // The help window is already gone with its overlay.
  }
}

/// FB Changed (20261215): opens the help window for a topic in the app
/// overlay. Only one help window is open at a time. The window has no modal
/// barrier, so the dialog under it can still be used.
void openHelpWindow(BuildContext context, String id) {
  final topic = helpTopics[id];
  if (topic == null) {
    return;
  }
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    return;
  }
  closeHelpWindow();
  final route = ModalRoute.of(context);
  final entry = OverlayEntry(
    builder: (context) => _HelpWindow(topic: topic),
  );
  _openHelp = entry;
  _openHelpRoute = route;
  overlay.insert(entry);
}

/// FB Changed (20261215): the small info button, an i in a circle. Press it
/// to open the help window for one topic.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key, required this.topic, this.size = 16});

  final String topic;
  final double size;

  @override
  Widget build(BuildContext context) {
    final title = helpTopics[topic]?.title ?? 'Help';
    return IconButton(
      onPressed: () => openHelpWindow(context, topic),
      icon: Icon(Icons.info_outline, size: size),
      tooltip: 'Help: $title',
      color: Colors.white70,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      padding: EdgeInsets.zero,
    );
  }
}

/// FB Changed (20261215): the floating help window. It has a title bar, a
/// close button and the help text in a scroll view. Drag the title bar to
/// move the window.
class _HelpWindow extends StatefulWidget {
  const _HelpWindow({required this.topic});

  final HelpTopic topic;

  @override
  State<_HelpWindow> createState() => _HelpWindowState();
}

class _HelpWindowState extends State<_HelpWindow> {
  Offset? _moved;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    // FB Changed (20261215): the window takes about two fifths of the screen
    // width, up to 360 px, so it covers less of the dialog on a small screen.
    final width = math.min(360.0, math.max(220.0, screen.width * 0.4));
    final defaultLeft = math.max(16.0, screen.width - width - 16);
    // FB Changed (20261215): the window starts below the dialog header, so the
    // close X and the Save layout button stay clear until the window is moved.
    final defaultTop = screen.height < 520 ? 16.0 : 110.0;
    final start = _moved ?? Offset(defaultLeft, defaultTop);
    final maxLeft = math.max(0.0, screen.width - width);
    final maxTop = math.max(0.0, screen.height - 140);
    final left = start.dx.clamp(0.0, maxLeft);
    final top = start.dy.clamp(0.0, maxTop);
    final maxHeight = math.max(160.0, screen.height - top - 16);
    final scheme = Theme.of(context).colorScheme;
    return Positioned(
      left: left,
      top: top,
      width: width,
      child: Material(
        color: scheme.surface,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: scheme.primary.withValues(alpha: 0.5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (details) {
                  setState(() {
                    _moved = Offset(
                      left + details.delta.dx,
                      top + details.delta.dy,
                    );
                  });
                },
                child: Container(
                  color: scheme.primary.withValues(alpha: 0.12),
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.info_outline, size: 16, color: scheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.topic.title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: closeHelpWindow,
                        icon: const Icon(Icons.close, size: 16),
                        tooltip: 'Close help',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                ),
              ),
              Flexible(
                // FB Changed (20261220): the help text now sits inside a wide,
                // always visible scrollbar for touch screens. The old direct
                // SingleChildScrollView is kept, commented, for history.
                // FB Changed (20261221): the help window keeps its wide,
                // always visible scroll bar for touch screens now. The old
                // call had no choice, so it followed only the saved setting
                // and lost the bar when that setting was off.
                // child: SingleChildScrollView(
                // child: ScrollArea(
                child: ScrollArea(
                  alwaysVisible: true,
                  builder: (context, scrollController) =>
                      SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                        child: SelectableText(
                          widget.topic.body,
                          style: const TextStyle(fontSize: 12, height: 1.35),
                        ),
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
