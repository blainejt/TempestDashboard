// Tempest Console
// FB Changed (20261214): added this test for the radar and satellite fetch
// state, so a stale or failed source cannot look live.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/sources/image_source.dart';
import 'package:tempest_dashboard/data/sources/image_source.dart';

void main() {
  final now = DateTime(2026, 12, 14, 12);

  test('a new image clears the stale state', () {
    final freshness = ImageFreshness(
      lastFetch: now,
      lastNew: now,
      newestFrame: now,
      staleAfter: const Duration(minutes: 15),
    );

    expect(freshness.isStale(now.add(const Duration(minutes: 10))), isFalse);
  });

  test('a repeated image is stale after the window', () {
    final freshness = ImageFreshness(
      lastFetch: now,
      lastNew: now,
      newestFrame: now,
      staleAfter: const Duration(minutes: 15),
    );

    expect(freshness.isStale(now.add(const Duration(minutes: 16))), isTrue);
  });

  test('a failed fetch is shown as failed, not stale', () {
    final freshness = ImageFreshness(
      lastFetch: now,
      lastNew: now.subtract(const Duration(hours: 1)),
      newestFrame: now.subtract(const Duration(hours: 1)),
      staleAfter: const Duration(minutes: 15),
      fetchFailed: true,
    );

    expect(freshness.isStale(now), isFalse);
    expect(freshness.fetchFailed, isTrue);
  });

  test('no fetch at all is not called stale', () {
    expect(const ImageFreshness().isStale(now), isFalse);
  });
}
