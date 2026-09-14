import 'package:bayti/core/failure.dart';
import 'package:bayti/core/supabase_failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  FailureCode map(String message, String? code) =>
      failureCodeForPostgrest(PostgrestException(message: message, code: code));

  test('a spent or missing identity proof asks for a new code', () {
    expect(map('reauth_required', '42501'), FailureCode.reauthRequired);
    expect(
      failureMessage(const AppFailure(FailureCode.reauthRequired)),
      'يلزم تأكيد هويتك برمز جديد.',
    );
  });

  test('other database errors keep their meaning', () {
    expect(map('access_denied', '42501'), FailureCode.denied);
    expect(map('revision_conflict', '40001'), FailureCode.conflict);
    expect(map('invalid_input', '22023'), FailureCode.invalidInput);
    expect(map('check violation', '23514'), FailureCode.invalidInput);
    expect(map('anything', 'XX000'), FailureCode.unavailable);
    expect(map('anything', null), FailureCode.unavailable);
  });
}
