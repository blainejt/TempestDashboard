// Tempest Dashboard
// FB Changed (20261217): created this file. It shows the update dialog: the
// new version, the release notes and two buttons, Later and Open release
// page. The page opens in the browser; a browser that does not open shows a
// short message with the address in the dialog, never a crash.
// FB Changed (20261218): the dialog now offers Install update too. It shows
// the download progress, a Cancel button, the install error with Try again,
// and the restart or Android installer message. The controller is optional so
// a simple dialog test needs no app state.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../data/update/update_client.dart';
// FB Changed (20261218): the dialog reads the install state from the
// controller and starts or cancels an install.
import '../../state/app_controller.dart';
// FB Changed (20261220): the release notes now scroll inside a wide, always
// visible scrollbar that works on a touch screen.
import '../scroll_area.dart';

/// FB Changed (20261217): opens an https address in the browser. The dialog
/// takes an optional [openUrl] so a test can check the address without a
/// browser.
Future<bool> openUpdateUrl(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

class UpdateDialog extends StatefulWidget {
  // FB Changed (20261218): the dialog takes an optional controller for the
  // install state and buttons. The old constructor is kept, commented, for
  // history.
  // const UpdateDialog({super.key, required this.update, this.openUrl});
  const UpdateDialog({
    super.key,
    required this.update,
    this.openUrl,
    this.controller,
  });

  final UpdateInfo update;
  final Future<bool> Function(Uri uri)? openUrl;
  // FB Changed (20261218): the app controller, when the dialog is opened by
  // the app. Null keeps the dialog read-only for simple tests.
  final AppController? controller;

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

  // FB Changed (20261218): starts the install and clears an old browser
  // error line. The controller keeps the progress and result.
  Future<void> _install() async {
    setState(() => _error = null);
    await widget.controller?.installUpdate();
  }

  // FB Changed (20261218): the old build method is kept, commented, for
  // history. The new build method below adds the install state.
  /*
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
  */

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    if (controller == null) {
      return _buildDialog(context, null);
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _buildDialog(context, controller),
    );
  }

  Widget _buildDialog(BuildContext context, AppController? controller) {
    final update = widget.update;
    final notes = update.notes.isEmpty
        ? 'See the release page for what is new in this version.'
        : update.notes;
    final installing = controller?.updateInstalling ?? false;
    final restarting = controller?.updateInstallRestarting ?? false;
    final installError = controller?.updateInstallError;
    final installMessage = controller?.updateInstallMessage;
    final stage = controller?.updateInstallStage;
    final progress = controller?.updateInstallProgress;
    final errorText = _error ?? installError;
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
        // FB Changed (20261220): the release notes now sit inside a wide,
        // always visible scrollbar for touch screens. The old direct
        // SingleChildScrollView line is kept, commented, for history.
        // child: SingleChildScrollView(
        // FB Changed (20261221): the Update dialog keeps its wide, always
        // visible scroll bar for touch screens now. The old call had no
        // choice, so it followed only the saved setting and lost the bar when
        // that setting was off.
        // child: ScrollArea(
        child: ScrollArea(
          alwaysVisible: true,
          builder: (context, scrollController) => SingleChildScrollView(
            controller: scrollController,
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
              // FB Changed (20261220): the dialog asks a clear yes or no
              // question now, because Yes installs the update at once.
              const SizedBox(height: 8),
              const Text(
                'Install it now?',
                style: TextStyle(fontWeight: FontWeight.w600),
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
              if (installing) ...<Widget>[
                const SizedBox(height: 12),
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 6),
                Text(
                  stage ?? 'Installing…',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
              if (restarting) ...<Widget>[
                const SizedBox(height: 12),
                // FB Changed (20261225): the dashboard now closes and the
                // separate installer window opens to finish the update. The old
                // text is kept, commented, for history.
                // 'Restarting to finish the update…',
                const Text(
                  'Closing. The installer window will open and finish the '
                  'update…',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
              if (!installing && !restarting && installMessage != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  installMessage,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
              if (errorText != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  errorText,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          // FB Changed (20261220): closes the scroll view inside ScrollArea.
          ),
        ),
      ),
      actions: restarting
          ? const <Widget>[]
          : installing
              ? <Widget>[
                  TextButton(
                    onPressed: controller?.cancelUpdateInstall,
                    child: const Text('Cancel'),
                  ),
                ]
              : <Widget>[
                  // FB Changed (20261220): Later is No now, and Install update
                  // is Yes, so the owner can answer the question at once. The
                  // old button lines are kept, commented, for history.
                  // TextButton(
                  //   onPressed: () => Navigator.of(context).pop(),
                  //   child: const Text('Later'),
                  // ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('No'),
                  ),
                  TextButton(
                    onPressed: _opening ? null : _openReleasePage,
                    child: const Text('Open release page'),
                  ),
                  FilledButton.icon(
                    onPressed:
                        controller == null ? null : () => _install(),
                    icon: const Icon(Icons.system_update_alt, size: 16),
                    // FB Changed (20261220): the old label line is kept,
                    // commented, for history.
                    // label: Text(
                    //   installError != null ? 'Try again' : 'Install update',
                    // ),
                    label: Text(installError != null ? 'Try again' : 'Yes'),
                  ),
                ],
    );
  }
}
