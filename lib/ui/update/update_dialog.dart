// Tempest Dashboard
// FB Changed (20261217): created this file. It shows the update dialog: the
// new version, the release notes and two buttons, Later and Open release
// page. The page opens in the browser; a browser that does not open shows a
// short message with the address in the dialog, never a crash.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../data/update/update_client.dart';

/// FB Changed (20261217): opens an https address in the browser. The dialog
/// takes an optional [openUrl] so a test can check the address without a
/// browser.
Future<bool> openUpdateUrl(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.update, this.openUrl});

  final UpdateInfo update;
  final Future<bool> Function(Uri uri)? openUrl;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _opening = false;
  String? _error;

  /// FB Changed (20261217): opens the release page for the new version. Only
  /// an https address is opened. A failure keeps the dialog open and shows
  /// the address as text, so the user can copy it.
  Future<void> _openReleasePage() async {
    final address = widget.update.releasePageUrl;
    final failed = 'The browser did not open. Open $address';
    final uri = Uri.tryParse(address);
    if (uri == null || !uri.isScheme('https')) {
      setState(() => _error = failed);
      return;
    }
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final opener = widget.openUrl ?? openUpdateUrl;
      final opened = await opener(uri);
      if (!mounted) {
        return;
      }
      setState(() {
        _opening = false;
        if (!opened) {
          _error = failed;
        }
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _opening = false;
        _error = failed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    final notes = update.notes.isEmpty
        ? 'See the release page for what is new in this version.'
        : update.notes;
    return AlertDialog(
      title: const Row(
        children: <Widget>[
          Icon(Icons.system_update_alt, size: 22),
          SizedBox(width: 8),
          Expanded(child: Text('Update available')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Tempest Dashboard ${update.versionLabel} is ready to download.',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                'You have $appVersionWithStage.',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              const Text(
                "What's new",
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                notes,
                style: const TextStyle(fontSize: 12.5, height: 1.35),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),
        FilledButton.icon(
          onPressed: _opening ? null : _openReleasePage,
          icon: const Icon(Icons.open_in_new, size: 16),
          label: const Text('Open release page'),
        ),
      ],
    );
  }
}
