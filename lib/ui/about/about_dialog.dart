// Tempest Dashboard
// FB Changed (20261221): created this file. It holds the About dialog. The
// dialog shows the app name, the version with its release stage, the release
// date, the build commit, the licence line and the full list of data credits.
// Each credit opens its official page in the browser. The credit list scrolls
// inside the wide, always visible scroll bar for touch screens. A link or
// license page failure shows a message inside the dialog, so the modal barrier
// never hides it.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/credits.dart';
import '../scroll_area.dart';

/// FB Changed (20261221): opens Flutter's licence page for the app above the
/// current dialog. Returns false when the page could not open, so the caller
/// can show its own short message. Settings and About share this one opener.
bool showAppLicensePage(BuildContext context) {
  try {
    showLicensePage(
      context: context,
      applicationName: appName,
      applicationVersion: appVersionWithStage,
      applicationLegalese: appLicenseLegalese,
    );
    return true;
  } catch (error) {
    return false;
  }
}

/// FB Changed (20261221): the About dialog, opened from Settings. It shows the
/// app details and the full data credit list.
class AppAboutDialog extends StatefulWidget {
  // FB Changed (20261221): an optional openUrl hook lets a test check a link
  // failure without a real browser, like the update dialog does.
  const AppAboutDialog({super.key, this.openUrl});

  /// FB Changed (20261221): opens a link in the browser. Null uses url_launcher.
  final Future<bool> Function(Uri uri)? openUrl;

  @override
  State<AppAboutDialog> createState() => _AppAboutDialogState();
}

class _AppAboutDialogState extends State<AppAboutDialog> {
  // FB Changed (20261221): the last action error shown inside the dialog.
  String? _message;

  // FB Changed (20261221): opens a credit page in the browser. Only an https
  // link is opened. A bad link or a browser error shows a short message in
  // the dialog and never crashes it.
  Future<void> _openUrl(String address) async {
    final failed = 'The browser did not open. Open $address';
    final uri = Uri.tryParse(address);
    if (uri == null || !uri.isScheme('https')) {
      setState(() => _message = failed);
      return;
    }
    final opener = widget.openUrl ??
        (Uri target) => launchUrl(
              target,
              mode: LaunchMode.externalApplication,
            );
    try {
      final opened = await opener(uri);
      if (!mounted) {
        return;
      }
      setState(() => _message = opened ? null : failed);
    } catch (error) {
      if (mounted) {
        setState(() => _message = failed);
      }
    }
  }

  // FB Changed (20261221): opens Flutter's licence page above the About
  // dialog. A failure shows a short message inside the dialog.
  void _openLicenses() {
    setState(() => _message = null);
    if (!showAppLicensePage(context)) {
      setState(() => _message = 'The licenses page did not open.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
              child: Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'About Tempest Dashboard',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('about-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close About',
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ScrollArea(
                // The credit list keeps its wide bar for touch screens.
                alwaysVisible: true,
                builder: (context, scrollController) => ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                  children: <Widget>[
                    const Text(
                      appName,
                      key: Key('about-app-name'),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      appVersionWithStage,
                      key: const Key('about-version'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Release date: $appReleaseDate',
                      key: Key('about-release-date'),
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Commit: $appCommitLabel',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      appLicenseLine,
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Data credits',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'These providers supply the weather, space and map data '
                      'shown in the app. Press a credit to open its official '
                      'page.',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    for (final credit in dataCredits) ...<Widget>[
                      _CreditTile(
                        credit: credit,
                        onOpen: () => _openUrl(credit.url),
                      ),
                      const Divider(height: 1),
                    ],
                    const SizedBox(height: 10),
                    const Text(
                      dataCreditsNote,
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _message!,
                    key: const Key('about-message'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 10),
              child: Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: <Widget>[
                    OutlinedButton.icon(
                      key: const Key('about-licenses-button'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: _openLicenses,
                      icon: const Icon(Icons.description_outlined, size: 16),
                      label: const Text('Open-source licenses'),
                    ),
                    FilledButton(
                      key: const Key('about-close-button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// FB Changed (20261221): one credit row in the About dialog. It shows the
// provider, the data it supplies, the licence and the official address. A tap
// opens the page.
class _CreditTile extends StatelessWidget {
  const _CreditTile({required this.credit, required this.onOpen});

  final DataCredit credit;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: ValueKey<String>('about-credit-${credit.name}'),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    credit.name,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    credit.provides,
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Licence: ${credit.licence}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    credit.url,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.open_in_new, size: 16),
            ),
          ],
        ),
      ),
    );
  }
}
