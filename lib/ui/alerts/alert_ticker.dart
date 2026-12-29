// Tempest Dashboard
// FB Changed (20261222): created this file. It holds the scrolling alert
// ticker for the dashboard footer and the dialog that shows every active
// alert. The ticker shows each alert from newest to oldest and keeps a fixed
// count of the alerts and their types. A dialog opens only when more than one
// alert is active. All work is local; nothing here changes alert data.
// FB Changed (20261222): the fixed footer badge now shows only the total
// number of alerts. The type breakdown stays in the tooltip and the dialog.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/log.dart';
import '../../core/time_format.dart';
import '../../data/sources/alerts.dart';

// FB Changed (20261222): the alert type colours. They match the Alerts tile
// and stay readable on the dark footer and dialog. Warning is red, watch is
// amber, advisory is green, and the rest use a calm blue or grey.
const Color alertWarningColor = Color(0xFFFF5A5A);
const Color alertWatchColor = Color(0xFFFFB347);
const Color alertAdvisoryColor = Color(0xFF58D68D);
const Color alertStatementColor = Color(0xFF36C5F0);
const Color alertOtherColor = Color(0xFF8AA4BD);

// FB Changed (20261222): the colour for one alert class. Unknown classes use
// the calm grey, never an error.
Color alertKindColor(WeatherAlertKind kind) {
  switch (kind) {
    case WeatherAlertKind.warning:
      return alertWarningColor;
    case WeatherAlertKind.watch:
      return alertWatchColor;
    case WeatherAlertKind.advisory:
      return alertAdvisoryColor;
    case WeatherAlertKind.statement:
      return alertStatementColor;
    case WeatherAlertKind.other:
      return alertOtherColor;
  }
}

// FB Changed (20261222): the most serious class in the list sets the ticker
// icon and badge colour. Warning beats watch, watch beats advisory, and so on.
WeatherAlertKind _primaryAlertKind(List<WeatherAlert> alerts) {
  const order = <WeatherAlertKind>[
    WeatherAlertKind.warning,
    WeatherAlertKind.watch,
    WeatherAlertKind.advisory,
    WeatherAlertKind.statement,
    WeatherAlertKind.other,
  ];
  for (final kind in order) {
    if (alerts.any((alert) => alert.kind == kind)) {
      return kind;
    }
  }
  return WeatherAlertKind.other;
}

// FB Changed (20261222): one alert as ticker text. The type, title, covered
// area and issue time show in that order, so the sequence is easy to follow
// while it moves. The old wording is kept, commented, for history.
// FB Changed (20261222): one alert as ticker text. The type, title and issue
// time show in that order, so the sequence is easy to follow while it moves.
String _tickerSegment(WeatherAlert alert, bool hour12) {
  final issued = alert.sent ?? alert.onset;
  final time = issued == null
      ? ''
      : ' · issued ${clock(issued, hour12: hour12)}';
  // FB Changed (20261222): the covered area joins the ticker text after the
  // title, so the moving line says where the alert applies. A missing area
  // adds nothing. The old lines are kept, commented, for history.
  // return '${alertKindLabel(alert.kind).toUpperCase()} · '
  //     '${alert.title}$time';
  final area = alertAreaShortLabel(alert.area);
  final areaPart = area == null ? '' : ' · $area';
  return '${alertKindLabel(alert.kind).toUpperCase()} · '
      '${alert.title}$areaPart$time';
}

// FB Changed (20261222): the scrolling alert ticker shown in the footer while
// alerts are active. It fills the footer space from the data age to the
// Click to update link. Pressing it opens the details for one alert and the
// full alert list for two or more alerts. The old wording is kept, commented,
// for history.
// FB Changed (20261222): the scrolling alert ticker shown in the footer while
// alerts are active. It fills the footer space from the data age to the
// Click to update link. Pressing it opens the full alert list when more than
// one alert is active.
class AlertTicker extends StatelessWidget {
  const AlertTicker({
    super.key,
    required this.alerts,
    required this.hour12,
    this.onOpenAll,
    // FB Changed (20261226): optional alerts with location labels from the
    // layout's Alerts tiles. Null keeps the old behavior over alerts.
    this.locatedAlerts,
  });

  final List<WeatherAlert> alerts;
  final bool hour12;
  final VoidCallback? onOpenAll;
  // FB Changed (20261226): located alerts for the ticker labels.
  final List<LocatedAlert>? locatedAlerts;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261226): build the effective alert list and the label of
    // each alert. Without locatedAlerts the old list works unchanged.
    final entries =
        locatedAlerts ??
        alerts
            .map((alert) => LocatedAlert(alert: alert, locationLabel: ''))
            .toList(growable: false);
    final sourceAlerts = entries
        .map((entry) => entry.alert)
        .toList(growable: false);
    final labelByAlert = <WeatherAlert, String>{
      for (final entry in entries)
        if (entry.locationLabel.trim().isNotEmpty)
          entry.alert: entry.locationLabel.trim(),
    };
    final showLabels = labelByAlert.values.toSet().length > 1;
    final sorted = sortedAlertsNewestFirst(sourceAlerts);
    if (sorted.isEmpty) {
      return const SizedBox.shrink();
    }
    final summary = alertSummaryLabel(sorted);
    // FB Changed (20261222): the fixed footer badge shows only the number of
    // alerts, so it takes little footer space. The type summary stays in the
    // tooltip, the screen reader label and the alert dialog subtitle.
    final countLabel = alertCountLabel(sorted);
    final accent = alertKindColor(_primaryAlertKind(sorted));
    // FB Changed (20261222): one alert also opens a details dialog now, so
    // pressing the ticker always works when the owner gave a callback. The
    // old line kept the tap for two or more alerts only; it stays, commented,
    // for history.
    // final canOpen = sorted.length > 1 && onOpenAll != null;
    final canOpen = onOpenAll != null;
    // FB Changed (20261226): a location label prefixes the segment only when
    // the alerts come from two or more locations. The old line is kept,
    // commented, for history.
    // final marqueeText = sorted
    //     .map((alert) => _tickerSegment(alert, hour12))
    //     .join('     •     ');
    final marqueeText = sorted
        .map((alert) {
          final label = labelByAlert[alert];
          final prefix = showLabels && label != null && label.isNotEmpty
              ? '$label: '
              : '';
          return '$prefix${_tickerSegment(alert, hour12)}';
        })
        .join('     •     ');
    // FB Changed (20261222): the moving text gets enough height for the
    // current text size setting, so large text is not clipped. The old fixed
    // 22 pixel height is kept, commented, for history.
    // final marqueeHeight = 22.0;
    final scaledText = MediaQuery.textScalerOf(context).scale(12.5);
    final marqueeHeight = (scaledText * 1.5).clamp(22.0, 44.0).toDouble();
    // FB Changed (20261222): the screen reader hint names the action for one
    // alert or for several. The old lines are kept, commented, for history.
    // final semanticLabel = canOpen
    //     ? '$summary. Press to see all alerts.'
    //     : summary;
    final openHint = sorted.length > 1
        ? 'Press to see all alerts.'
        : 'Press to see the alert details.';
    final semanticLabel = canOpen ? '$summary. $openHint' : summary;
    return Semantics(
      container: true,
      button: canOpen,
      label: semanticLabel,
      child: InkWell(
        key: const Key('alert-ticker'),
        onTap: canOpen ? onOpenAll : null,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 44,
          // FB Changed (20261222): one short badge now serves every footer
          // width, so the layout builder, the compact flag and the two badge
          // branches are no longer needed. The old body is kept, commented,
          // for history.
          /*
          child: LayoutBuilder(
            builder: (context, constraints) {
              // FB Changed (20261222): on a very narrow footer a fixed total
              // count stays in view and the full type counts join the moving
              // text. A narrower footer therefore never loses the alert count.
              // The old `compact` flag only moved the summary into the text and
              // left no fixed count; that line is kept, commented, for history.
              // final compact = constraints.maxWidth < 420;
              final compact = constraints.maxWidth < 420;
              return Row(
                children: <Widget>[
                  Icon(Icons.warning_amber_rounded, size: 17, color: accent),
                  const SizedBox(width: 6),
                  if (compact) ...<Widget>[
                    Tooltip(
                      message: summary,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 28),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.55),
                          ),
                        ),
                        // FB Changed (20261222): use the shared short count
                        // label for the badge. The old inline count is kept,
                        // commented, for history.
                        // child: Text(
                        //   sorted.length == 1
                        //       ? '1 alert'
                        //       : '${sorted.length} alerts',
                        //   maxLines: 1,
                        //   softWrap: false,
                        child: Text(
                          countLabel,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ] else ...<Widget>[
                    // FB Changed (20261222): the footer badge now shows only
                    // the total number of alerts and wraps its text, so it no
                    // longer takes 56% of the footer. The old wide badge with
                    // the full type summary is kept, commented, for history.
                    /*
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.56,
                      ),
                      child: Tooltip(
                        message: summary,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 28),
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.55),
                            ),
                          ),
                          // FB Changed (20261222): scale the full count line
                          // down a little when many types are active instead
                          // of cutting counts off with an ellipsis. The old
                          // plain Text is kept, commented, for history.
                          // child: Text(
                          //   summary,
                          //   maxLines: 1,
                          //   softWrap: false,
                          //   overflow: TextOverflow.ellipsis,
                          //   style: const TextStyle(
                          //     fontSize: 10.5,
                          //     fontWeight: FontWeight.w700,
                          //     color: Colors.white,
                          //   ),
                          // ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              summary,
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    */
                    Tooltip(
                      message: summary,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 28),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.55),
                          ),
                        ),
                        child: Text(
                          countLabel,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: SizedBox(
                      key: const Key('alert-ticker-marquee'),
                      // FB Changed (20261222): use the text-size height above.
                      // The old fixed 22 pixel height is kept, commented, for
                      // history.
                      // height: 22,
                      height: marqueeHeight,
                      child: _TickerMarquee(
                        // FB Changed (20261222): the narrow ticker no longer
                        // puts the type summary in front of the moving alerts,
                        // because the badge shows the count. The old lines are
                        // kept, commented, for history.
                        // text: compact
                        //     ? '$summary     •     $marqueeText'
                        //     : marqueeText,
                        text: marqueeText,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  if (canOpen) ...<Widget>[
                    const SizedBox(width: 4),
                    const Tooltip(
                      message: 'View all alerts',
                      child: Icon(
                        Icons.list_alt,
                        size: 17,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          */
          child: Row(
            children: <Widget>[
              Icon(Icons.warning_amber_rounded, size: 17, color: accent),
              const SizedBox(width: 6),
              // FB Changed (20261222): the single fixed badge shows only the
              // number of alerts, for example "4 alerts". It wraps its text,
              // so it takes little space on any footer width.
              Tooltip(
                message: summary,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 28),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    countLabel,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  key: const Key('alert-ticker-marquee'),
                  // FB Changed (20261222): use the text-size height above.
                  // The old fixed 22 pixel height is kept, commented, for
                  // history.
                  // height: 22,
                  height: marqueeHeight,
                  child: _TickerMarquee(
                    // FB Changed (20261222): the ticker text holds only the
                    // moving alerts; the old type summary prefix is no longer
                    // used. The old lines are kept, commented, for history.
                    // text: compact
                    //     ? '$summary     •     $marqueeText'
                    //     : marqueeText,
                    text: marqueeText,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              // FB Changed (20261222): one alert shows an info icon and a
              // matching tooltip, several alerts keep the list icon. The old
              // fixed block is kept, commented, for history.
              /*
              if (canOpen) ...<Widget>[
                const SizedBox(width: 4),
                const Tooltip(
                  message: 'View all alerts',
                  child: Icon(
                    Icons.list_alt,
                    size: 17,
                    color: Colors.white70,
                  ),
                ),
              ],
              */
              if (canOpen) ...<Widget>[
                const SizedBox(width: 4),
                Tooltip(
                  message: sorted.length > 1
                      ? 'View all alerts'
                      : 'View alert details',
                  child: Icon(
                    sorted.length > 1 ? Icons.list_alt : Icons.info_outline,
                    size: 17,
                    color: Colors.white70,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// FB Changed (20261222): the moving text inside the ticker. It measures the
// full alert text, then moves it from the right edge to the left edge at a
// steady reading speed. A rebuild with the same text and width does not
// restart the scroll. The controller is disposed with the widget.
class _TickerMarquee extends StatefulWidget {
  const _TickerMarquee({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<_TickerMarquee> createState() => _TickerMarqueeState();
}

class _TickerMarqueeState extends State<_TickerMarquee>
    with SingleTickerProviderStateMixin {
  // FB Changed (20261222): about 54 pixels a second is a comfortable read.
  static const double _pixelsPerSecond = 54;

  late final AnimationController _controller;
  String? _lastText;
  double? _lastViewport;
  double? _lastTextWidth;
  Duration? _lastDuration;
  TextStyle? _lastStyle;
  TextScaler? _lastScaler;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.maxWidth;
        if (!viewport.isFinite || viewport <= 0) {
          return const SizedBox.shrink();
        }
        final scaler = MediaQuery.textScalerOf(context);
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: scaler,
        )..layout();
        final textWidth = painter.width;
        painter.dispose();
        // FB Changed (20261222): 24 pixels of empty space after the text
        // keeps the loop seam calm before the first alert returns.
        final distance = viewport + textWidth + 24;
        final durationMs = ((distance / _pixelsPerSecond) * 1000).round().clamp(
          4500,
          180000,
        );
        final duration = Duration(milliseconds: durationMs);
        // FB Changed (20261222): start or restart the scroll only when the
        // text, size or width changed. Ordinary dashboard rebuilds leave the
        // ticker moving without a jump.
        if (_lastText != widget.text ||
            _lastViewport != viewport ||
            _lastTextWidth != textWidth ||
            _lastDuration != duration ||
            _lastStyle != style ||
            _lastScaler != scaler) {
          _lastText = widget.text;
          _lastViewport = viewport;
          _lastTextWidth = textWidth;
          _lastDuration = duration;
          _lastStyle = style;
          _lastScaler = scaler;
          _controller.stop();
          _controller.duration = duration;
          _controller.value = 0;
          _controller.repeat();
        }
        return ClipRect(
          child: Stack(
            children: <Widget>[
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final offset =
                      viewport -
                      _controller.value * (viewport + textWidth + 24);
                  return Transform.translate(
                    offset: Offset(offset, 0),
                    child: child,
                  );
                },
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  minWidth: 0,
                  maxWidth: double.infinity,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Text(
                    widget.text,
                    maxLines: 1,
                    softWrap: false,
                    style: style,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// FB Changed (20261222): the shared frame for the alert list dialog and the
// single alert details dialog. It gives both dialogs the same size, header,
// close button and scrolling area.
class _AlertDialogFrame extends StatelessWidget {
  const _AlertDialogFrame({
    required this.dialogKey,
    required this.closeKey,
    required this.accent,
    required this.title,
    this.subtitle,
    required this.child,
  });

  final Key dialogKey;
  final Key closeKey;
  final Color accent;
  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: dialogKey,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
              child: Row(
                children: <Widget>[
                  Icon(Icons.warning_amber_rounded, color: accent, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (subtitle != null) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    key: closeKey,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Flexible(child: child),
          ],
        ),
      ),
    );
  }
}

// FB Changed (20261222): the dialog opened from the ticker when several
// alerts are active. It lists every alert from newest to oldest with its
// covered area, full warning text and safety steps. Close returns to the
// dashboard. The old wording is kept, commented, for history.
// FB Changed (20261222): the dialog opened from the ticker when two or more
// alerts are active. It lists every alert from newest to oldest with its
// type, title, issue time, source and area. Close returns to the dashboard.
class AlertListDialog extends StatelessWidget {
  const AlertListDialog({
    super.key,
    required this.alerts,
    required this.hour12,
    // FB Changed (20261226): optional alerts with location labels so the list
    // can name the location beside each alert. Null keeps the old behavior.
    this.locatedAlerts,
    // FB Changed (20261229): optional severity line and loading or failure
    // notes per alert id, so the local radar badge list matches the single
    // alert details dialog. The defaults keep every other list unchanged.
    // These lines are new.
    this.showSeverity = false,
    this.notices = const <String, String>{},
  });

  final List<WeatherAlert> alerts;
  final bool hour12;
  // FB Changed (20261226): located alerts for the dialog labels.
  final List<LocatedAlert>? locatedAlerts;
  // FB Changed (20261229): true when each row shows its severity line. This
  // field is new.
  final bool showSeverity;
  // FB Changed (20261229): loading or failure note per alert id, empty when
  // none. This field is new.
  final Map<String, String> notices;

  @override
  Widget build(BuildContext context) {
    final sorted = sortedAlertsNewestFirst(alerts);
    // FB Changed (20261226): map each alert to its location label.
    final labelByAlert = <WeatherAlert, String>{
      for (final entry in locatedAlerts ?? const <LocatedAlert>[])
        if (entry.locationLabel.trim().isNotEmpty)
          entry.alert: entry.locationLabel.trim(),
    };
    final accent = alertKindColor(_primaryAlertKind(sorted));
    // FB Changed (20261222): the shared frame removes the copied dialog
    // scaffold, so both dialogs stay the same. The old body is kept,
    // commented, for history.
    /*
    return Dialog(
      key: const Key('alerts-dialog'),
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
              child: Row(
                children: <Widget>[
                  Icon(Icons.warning_amber_rounded, color: accent, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Active alerts (${sorted.length})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          alertSummaryLabel(sorted),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.white.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('alerts-dialog-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: sorted.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No active alerts'),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                      itemCount: sorted.length,
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                      itemBuilder: (context, index) =>
                          _AlertListRow(alert: sorted[index], hour12: hour12),
                    ),
            ),
          ],
        ),
      ),
    );
    */
    return _AlertDialogFrame(
      dialogKey: const Key('alerts-dialog'),
      closeKey: const Key('alerts-dialog-close'),
      accent: accent,
      title: 'Active alerts (${sorted.length})',
      subtitle: alertSummaryLabel(sorted),
      child: sorted.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No active alerts'),
            )
          : ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              itemCount: sorted.length,
              separatorBuilder: (context, index) => Divider(
                height: 1,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              itemBuilder: (context, index) => _AlertListRow(
                alert: sorted[index],
                hour12: hour12,
                // FB Changed (20261226): pass the location label beside the
                // alert when it has one.
                locationLabel: labelByAlert[sorted[index]] ?? '',
                // FB Changed (20261229): pass the severity flag and the note
                // of the alert to its row. These lines are new.
                showSeverity: showSeverity,
                notice: notices[sorted[index].id] ?? '',
              ),
            ),
    );
  }
}

// FB Changed (20261222): the details dialog opened from one alert, either
// from an Alerts tile row or from the ticker when one alert is active. It
// shows the alert with its covered area, full warning text and safety steps.
// Close returns to the dashboard. The old wording is kept, commented, for
// history.
// FB Changed (20261222): the details dialog opened from one Alerts tile row.
// It shows the alert with its covered area, full warning text and safety
// steps. Close returns to the dashboard.
class AlertDetailDialog extends StatelessWidget {
  const AlertDetailDialog({
    super.key,
    required this.alert,
    required this.hour12,
    // FB Changed (20261226): optional location label for the alert row.
    this.locationLabel = '',
    // FB Changed (20261228): optional loading or failure note of a full alert
    // request, shown above the alert row. This line is new.
    this.notice = '',
  });

  final WeatherAlert alert;
  final bool hour12;
  // FB Changed (20261226): the label of the alert's location, when it has one.
  final String locationLabel;
  // FB Changed (20261228): the loading or failure note, empty when none. This
  // field is new.
  final String notice;

  @override
  Widget build(BuildContext context) {
    final accent = alertKindColor(alert.kind);
    // FB Changed (20261222): the shared frame removes the copied dialog
    // scaffold, so both dialogs stay the same. The old body is kept,
    // commented, for history.
    /*
    return Dialog(
      key: const Key('alert-detail-dialog'),
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
              child: Row(
                children: <Widget>[
                  Icon(Icons.warning_amber_rounded, color: accent, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Alert details',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('alert-detail-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: _AlertListRow(alert: alert, hour12: hour12),
              ),
            ),
          ],
        ),
      ),
    );
    */
    return _AlertDialogFrame(
      dialogKey: const Key('alert-detail-dialog'),
      closeKey: const Key('alert-detail-close'),
      accent: accent,
      title: 'Alert details',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        // FB Changed (20261226): pass the location label to the row.
        child: _AlertListRow(
          alert: alert,
          hour12: hour12,
          locationLabel: locationLabel,
          // FB Changed (20261228): the details dialog shows the severity line;
          // the compact alert list rows keep the default false. This line is
          // new.
          showSeverity: true,
          // FB Changed (20261228): pass the loading or failure note of a full
          // alert request to the row. This line is new.
          notice: notice,
        ),
      ),
    );
  }
}

// FB Changed (20261222): one alert row in the full-list dialog. A row with an
// official https page opens in the browser; a missing or bad link does
// nothing. All failures are caught and logged.
// FB Changed (20261222): the row also shows the covered area, the full
// warning text and the safety steps. The single alert details dialog uses
// the same row, so both views show the same details.
// FB Changed (20261222): the official page opens from the "Open official
// page" button inside the row, not from a tap on the row text.
class _AlertListRow extends StatelessWidget {
  const _AlertListRow({
    required this.alert,
    required this.hour12,
    // FB Changed (20261226): optional location label shown beside the alert.
    this.locationLabel = '',
    // FB Changed (20261228): the details dialog asks for the severity line, so
    // the alert list keeps its shorter rows. This line is new.
    this.showSeverity = false,
    // FB Changed (20261228): optional loading or failure note, empty for the
    // alert list rows. This line is new.
    this.notice = '',
  });

  final WeatherAlert alert;
  final bool hour12;
  // FB Changed (20261226): the label of the alert's location, when it has one.
  final String locationLabel;
  // FB Changed (20261228): true when the severity line is shown. This field is
  // new.
  final bool showSeverity;
  // FB Changed (20261228): the loading or failure note, empty when none. This
  // field is new.
  final String notice;

  @override
  Widget build(BuildContext context) {
    final colour = alertKindColor(alert.kind);
    final issued = alert.sent ?? alert.onset;
    // FB Changed (20261222): the covered area now has its own line with the
    // full warning text and the safety steps below, so the short meta line
    // keeps the issue time, the source and the end time. The old lines are
    // kept, commented, for history.
    // final area = alert.area?.trim() ?? '';
    // final meta = <String>[
    //   if (issued != null) 'issued ${clock(issued, hour12: hour12)}',
    //   alert.source,
    //   if (area.isNotEmpty) area,
    // ].join(' · ');
    final area = alert.area?.trim() ?? '';
    // FB Changed (20261228): the severity line is only for the details dialog.
    // Unknown is a valid NWS severity value, so any non-empty severity shows
    // there. The old local lines are kept, commented, for history.
    // final severity = alert.severity.trim();
    // final showSeverity =
    //     severity.isNotEmpty && severity.toLowerCase() != 'unknown';
    // final hasSeverityText =
    //     severity.isNotEmpty && severity.toLowerCase() != 'unknown';
    final severity = alert.severity.trim();
    final hasSeverityText = severity.isNotEmpty;
    // FB Changed (20261222): reflow the live NWS text into clean paragraphs,
    // so the hard line wraps from the feed do not show as short lines. The
    // old lines are kept, commented, for history.
    // final description = alert.description?.trim() ?? '';
    // final instruction = alert.instruction?.trim() ?? '';
    final description = alertParagraphText(alert.description);
    final instruction = alertParagraphText(alert.instruction);
    final ends = alert.ends;
    // FB Changed (20261222): the meta line names the NWS office when the feed
    // sends one, for example "NWS State College PA", and keeps the source
    // otherwise. The old source line is kept, commented, for history.
    final senderName = alert.senderName?.trim() ?? '';
    final sourceLabel = senderName.isEmpty ? alert.source : senderName;
    final meta = <String>[
      if (issued != null) 'issued ${clock(issued, hour12: hour12)}',
      // FB Changed (20261222): use the office name when it is known.
      // alert.source,
      sourceLabel,
      if (ends != null) 'ends ${clock(ends, hour12: hour12)}',
    ].join(' · ');
    final url = alert.url;
    // FB Changed (20261222): the row no longer opens the browser from a tap
    // on its text, because a click on long warning text could leave the app
    // by accident. The explicit "Open official page" button below the text
    // owns the link. The old InkWell wrapper and its lines are kept,
    // commented, for history.
    // return InkWell(
    //   onTap: url == null ? null : () => _openAlertUrl(url),
    //   child: Padding(
    //     padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    //     child: Row(
    //       crossAxisAlignment: CrossAxisAlignment.start,
    //       children: <Widget>[
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
            Container(
              width: 4,
              height: 44,
              margin: const EdgeInsets.only(top: 2),
              color: colour,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  // FB Changed (20261228): show the loading or failure note of
                  // a full alert request above the alert details. These lines
                  // are new.
                  if (notice.isNotEmpty) ...<Widget>[
                    Text(
                      notice,
                      key: const Key('alert-detail-notice'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colour.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: colour.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      alertKindLabel(alert.kind).toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: colour,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    alert.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.6),
                    ),
                  ),
                  // FB Changed (20261226): name the location beside each alert
                  // in the list when the alert comes from an Alerts tile.
                  if (locationLabel.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      locationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                  // FB Changed (20261228): show the alert severity above the
                  // area when the feed gives a known value. These lines are
                  // new.
                  if (showSeverity && hasSeverityText) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      'Severity: $severity',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                  // FB Changed (20261222): show the covered area, the full
                  // warning text and the safety steps below the title. Each
                  // block shows only when the feed sends that text. The
                  // description keeps its own line breaks from NWS.
                  if (area.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      'Area: $area',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                  if (description.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: Colors.white.withValues(alpha: 0.86),
                      ),
                    ),
                  ],
                  if (instruction.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      'What to do',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                        color: colour,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      instruction,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: Colors.white.withValues(alpha: 0.86),
                      ),
                    ),
                  ],
                  // FB Changed (20261222): the official page has its own
                  // button below the text, so a click on the warning text
                  // never opens the browser by accident.
                  if (url != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _openAlertUrl(url),
                        icon: const Icon(Icons.open_in_new, size: 14),
                        label: const Text('Open official page'),
                        style: TextButton.styleFrom(
                          foregroundColor: colour,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // FB Changed (20261222): the trailing open icon is now the
            // "Open official page" button above. The old block is kept,
            // commented, for history.
            /*
            if (url != null)
              const Padding(
                padding: EdgeInsets.only(top: 4, left: 6),
                child: Icon(Icons.open_in_new, size: 14, color: Colors.white54),
              ),
            */
          ],
        ),
        // FB Changed (20261222): the old InkWell wrapper is gone, so its two
        // old close lines become one. They are kept, commented, for history.
        // ),
        // );
    );
  }
}

// FB Changed (20261222): open an alert's official page after checking that
// the address is https. A failure is logged and never stops the dialog.
Future<void> _openAlertUrl(String value) async {
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.isScheme('https')) {
    return;
  }
  try {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) {
      AppLog.instance.warn('Alert link did not open');
    }
  } catch (error) {
    AppLog.instance.warn('Alert link failed: $error');
  }
}
