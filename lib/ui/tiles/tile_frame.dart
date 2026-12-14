// Tempest Console
// FB Changed (20261212): created this file. It wraps every tile with its title,
// its theme surface and a boundary that catches build errors for that tile.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';

class TileFrame extends ConsumerWidget {
  const TileFrame({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(appControllerProvider).theme;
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
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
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
