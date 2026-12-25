// Tempest Dashboard
// FB Changed (20261225): created this file. It holds the What's new dialog.
// The dialog lists the changes of every version in decreasing version order,
// with the newest version at the top. It shows once after the app opens on a
// new version and it opens at any time from the gear menu in the top bar.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/changelog.dart';
import '../../core/log.dart';
import '../../state/app_controller.dart';
import '../scroll_area.dart';

/// FB Changed (20261225): opens the What's new dialog once after the app opens
/// on a version the owner has not seen yet, then saves the seen version. A
/// missing context or a dialog error is only logged, so startup never fails.
Future<void> maybeShowWhatsNewOnFirstOpen(
  BuildContext context,
  AppController controller,
) async {
  try {
    if (controller.profile.whatsNewSeenVersion == appVersion) {
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const WhatsNewDialog(),
    );
    await controller.markWhatsNewSeen();
  } catch (error) {
    AppLog.instance.warn("What's new dialog failed: $error");
  }
}

/// FB Changed (20261225): the What's new dialog. It shows every release in
/// decreasing version order, with the release date and the changes. The list
/// scrolls inside the wide, always visible scroll bar for touch screens.
class WhatsNewDialog extends StatelessWidget {
  const WhatsNewDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const Key('whats-new-dialog'),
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
                  const Icon(Icons.new_releases_outlined, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      "What's new",
                      key: Key('whats-new-title'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('whats-new-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: "Close What's new",
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ScrollArea(
                alwaysVisible: true,
                builder: (context, scrollController) => ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                  children: <Widget>[
                    const Text(
                      'Changes in Tempest Dashboard, newest first.',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < appReleases.length; i++) ...<Widget>[
                      _ReleaseSection(
                        release: appReleases[i],
                        current: appReleases[i].version == appVersion,
                      ),
                      if (i < appReleases.length - 1) const Divider(height: 22),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 10),
              child: Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  key: const Key('whats-new-close-button'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// FB Changed (20261225): one version block in the What's new dialog. It shows
/// the version with its release stage, the release date and the change lines.
class _ReleaseSection extends StatelessWidget {
  const _ReleaseSection({required this.release, required this.current});

  final AppRelease release;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final stage = versionStage(release.version);
    final label = stage.isEmpty ? 'v${release.version}' : 'v${release.version} $stage';
    return Column(
      key: ValueKey<String>('whats-new-version-${release.version}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              release.date,
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
        if (current) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            'You have this version.',
            style: TextStyle(
              fontSize: 11.5,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
        const SizedBox(height: 6),
        for (final change in release.changes)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SizedBox(
                  width: 14,
                  child: Text('•', style: TextStyle(fontSize: 12.5)),
                ),
                Expanded(
                  child: Text(
                    change,
                    style: const TextStyle(fontSize: 12.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
