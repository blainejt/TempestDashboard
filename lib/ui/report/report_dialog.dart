// Tempest Dashboard
// FB Changed (20261221): created this file. It is the one report window for a
// bug, a change request or a new feature idea. It shows the exact masked text
// that goes to GitHub, copies it, opens the fixed GitHub new-issue page in the
// browser and handles a failed browser or a too-long web link without a crash.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/report.dart';
import '../../core/time_format.dart';
import '../scroll_area.dart';

/// FB Changed (20261221): opens an https address in the browser. The dialog
/// takes an optional [openUrl] so a test can check the address without a
/// browser.
Future<bool> openReportUrl(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

class ReportDialog extends StatefulWidget {
  const ReportDialog({
    super.key,
    required this.facts,
    this.saved,
    this.secrets = const <String>[],
    this.stationId = '',
    this.homeDir,
    this.openUrl,
    this.copyText,
  });

  final ReportFacts facts;
  final SavedErrorReport? saved;
  final List<String> secrets;
  final String stationId;
  final String? homeDir;
  final Future<bool> Function(Uri uri)? openUrl;
  final Future<void> Function(String text)? copyText;

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  late ReportKind _kind;
  late final TextEditingController _title;
  late final TextEditingController _details;
  late final ReportFacts _facts;
  bool _opening = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    final saved = widget.saved;
    _kind = ReportKind.bug;
    _title = TextEditingController(text: saved?.title ?? '');
    _details = TextEditingController(text: saved?.starterDetails() ?? '');
    _facts = saved?.facts ?? widget.facts;
  }

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  String _resolvedTitle() {
    final text = _title.text.trim();
    return text.isEmpty ? _kind.defaultTitle : text;
  }

  String _maskedTitle() {
    return maskReportText(
      _resolvedTitle(),
      secrets: widget.secrets,
      stationId: widget.stationId,
      homeDir: widget.homeDir,
    );
  }

  String _bodyText() {
    return buildReportBody(
      kind: _kind,
      details: _details.text,
      facts: _facts,
      secrets: widget.secrets,
      stationId: widget.stationId,
      homeDir: widget.homeDir,
    );
  }

  Future<void> _writeClipboard(String text) async {
    final writer = widget.copyText;
    if (writer != null) {
      await writer(text);
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
  }

  // FB Changed (20261221): only the fixed GitHub https address is opened. A
  // failed browser returns false and never throws into the widget.
  Future<bool> _launch(Uri uri) async {
    try {
      if (!uri.isScheme('https') || uri.host != 'github.com') {
        return false;
      }
      final opener = widget.openUrl ?? openReportUrl;
      return await opener(uri);
    } catch (_) {
      return false;
    }
  }

  // FB Changed (20261221): copies the preview text. A failure shows a plain
  // line and never stops the dialog.
  Future<void> _copyReport() async {
    try {
      await _writeClipboard(
        buildReportPreview(title: _maskedTitle(), body: _bodyText()),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _message = 'Report copied to the clipboard.';
        _messageIsError = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _message =
            'The report could not be copied. Select the text in the preview '
            'and copy it.';
        _messageIsError = true;
      });
    }
  }

  // FB Changed (20261221): opens the GitHub new-issue page with the title and
  // body in the link. A too-long link opens the issue page with the title and
  // copies the report for a paste. A browser failure shows a clear line.
  Future<void> _openIssue() async {
    if (_opening) {
      return;
    }
    // FB Changed (20261221): a failure while building the report shows a
    // plain line instead of an error. The old lines are kept, commented, for
    // history.
    // final title = _maskedTitle();
    // final body = _bodyText();
    // final preview = buildReportPreview(title: title, body: body);
    // final link = buildGithubIssueLink(title: title, body: body);
    late final String title;
    late final String body;
    late final String preview;
    late final GithubIssueLink link;
    try {
      title = _maskedTitle();
      body = _bodyText();
      preview = buildReportPreview(title: title, body: body);
      link = buildGithubIssueLink(title: title, body: body);
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'The report could not be prepared. Check the text and '
              'try again.';
          _messageIsError = true;
        });
      }
      return;
    }
    setState(() {
      _opening = true;
      _message = null;
      _messageIsError = false;
    });
    if (link.tooLong) {
      var copied = false;
      try {
        await _writeClipboard(preview);
        copied = true;
      } catch (_) {
        copied = false;
      }
      final opened = await _launch(link.uri);
      if (!mounted) {
        return;
      }
      setState(() {
        _opening = false;
        if (!opened) {
          _message = copied
              ? 'The browser did not open. The report was copied. Press Copy '
                  'report if you need it again.'
              : 'The browser did not open. Press Copy report, then paste it '
                  'into the GitHub issue.';
          _messageIsError = true;
        } else {
          // FB Changed (20261221): the message names the title only when the
          // fallback link really carried it. The old lines are kept,
          // commented, for history.
          // _message = copied
          //     ? 'The web link was too long. GitHub opened with the title '
          //         'filled in and the report was copied. Paste it into the '
          //         'issue body.'
          //     : 'The web link was too long. GitHub opened with the title '
          //         'filled in. Press Copy report, then paste it into the issue '
          //         'body.';
          // _messageIsError = !copied;
          final titleFilled =
              link.uri.queryParameters.containsKey('title');
          if (copied) {
            _message = titleFilled
                ? 'The web link was too long. GitHub opened with the title '
                    'filled in and the report was copied. Paste it into the '
                    'issue body.'
                : 'The web link was too long. GitHub opened the new issue '
                    'page and the report was copied. Paste it into the issue '
                    'body.';
          } else {
            _message = titleFilled
                ? 'The web link was too long. GitHub opened with the title '
                    'filled in. Press Copy report, then paste it into the '
                    'issue body.'
                : 'The web link was too long. GitHub opened the new issue '
                    'page. Press Copy report, then paste it into the issue '
                    'body.';
          }
          _messageIsError = !copied;
        }
      });
      return;
    }
    final opened = await _launch(link.uri);
    if (!mounted) {
      return;
    }
    setState(() {
      _opening = false;
      if (!opened) {
        _message = 'The browser did not open. Press Copy report, then paste it '
            'into the GitHub issue.';
        _messageIsError = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = _maskedTitle();
    final body = _bodyText();
    final preview = buildReportPreview(title: title, body: body);
    final saved = widget.saved;
    String? savedNote;
    if (saved != null) {
      final local = saved.savedAtUtc.toLocal();
      savedNote = 'Saved error from ${dayMonth(local)}, ${clock(local)}. '
          'You can edit all of it before you post.';
    }
    return AlertDialog(
      insetPadding: const EdgeInsets.all(24),
      title: const Row(
        children: <Widget>[
          Icon(Icons.bug_report_outlined, size: 22),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Report a problem or idea',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ScrollArea(
          alwaysVisible: true,
          builder: (context, scrollController) => SingleChildScrollView(
            controller: scrollController,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (savedNote != null) ...<Widget>[
                  Text(savedNote, style: const TextStyle(fontSize: 11.5)),
                  const SizedBox(height: 10),
                ],
                DropdownButtonFormField<ReportKind>(
                  key: const Key('report-type'),
                  initialValue: _kind,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Type',
                    isDense: true,
                  ),
                  items: <DropdownMenuItem<ReportKind>>[
                    for (final kind in ReportKind.values)
                      DropdownMenuItem<ReportKind>(
                        value: kind,
                        child: Text(kind.label),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _kind = value);
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('report-title'),
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'Short title',
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('report-details'),
                  controller: _details,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Details',
                    hintText: 'What happened, or what do you want to change?',
                    alignLabelWithHint: true,
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                const Text(
                  'GitHub opens in your browser. The issue is public. The app '
                  'does not post it by itself: you press the GitHub submit '
                  'button.',
                  style: TextStyle(fontSize: 11.5),
                ),
                const SizedBox(height: 12),
                const Text(
                  'What will be posted',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Text(
                    preview,
                    key: const Key('report-preview'),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      height: 1.35,
                    ),
                  ),
                ),
                if (_message != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _message!,
                    key: const Key('report-message'),
                    style: TextStyle(
                      fontSize: 12,
                      color: _messageIsError ? scheme.error : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('report-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        OutlinedButton.icon(
          key: const Key('report-copy'),
          onPressed: _copyReport,
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copy report'),
        ),
        FilledButton.icon(
          key: const Key('report-open-github'),
          onPressed: _opening ? null : _openIssue,
          icon: const Icon(Icons.open_in_new, size: 16),
          label: const Text('Open GitHub issue'),
        ),
      ],
    );
  }
}
