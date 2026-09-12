import 'package:bayti/core/operation_id.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('newOperationId', () {
    test('produces a version 4 variant 1 UUID the server accepts', () {
      final pattern = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      for (var attempt = 0; attempt < 50; attempt++) {
        expect(pattern.hasMatch(newOperationId()), isTrue);
      }
    });

    test(
      'does not repeat, so one retry cannot collide with another operation',
      () {
        final keys = {
          for (var attempt = 0; attempt < 500; attempt++) newOperationId(),
        };
        expect(keys, hasLength(500));
      },
    );
  });
}
