// Tempest Console
// FB Changed (20261212): added tests for the WX1 share code.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/share_code.dart';
import 'package:tempest_dashboard/core/share_code.dart';

void main() {
  test('theme code survives a round trip', () {
    final document = <String, dynamic>{
      'schema': 'tempest.theme/1',
      'id': 'test',
      'name': 'Test',
      'tokens': <String, dynamic>{'background': '#000000'},
    };
    final code = ShareCode.encode(document);
    expect(code.startsWith('WX1.'), isTrue);
    expect(ShareCode.decode(code), document);
  });

  test('a foreign code is refused', () {
    expect(
      () => ShareCode.decode('NOPE123'),
      throwsA(isA<ShareCodeException>()),
    );
  });

  test('a damaged code is refused', () {
    expect(
      () => ShareCode.decode('WX1.abc'),
      throwsA(isA<ShareCodeException>()),
    );
  });

  test('a large document is refused', () {
    final document = <String, dynamic>{
      'schema': 'tempest.theme/1',
      'id': 'big',
      'tokens': <String, dynamic>{
        for (var i = 0; i < 4000; i++) 'token$i': 'value$i',
      },
    };
    expect(() => ShareCode.encode(document), throwsA(isA<ShareCodeException>()));
  });
}
