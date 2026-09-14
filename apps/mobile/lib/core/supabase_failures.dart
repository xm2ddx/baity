import 'package:supabase_flutter/supabase_flutter.dart';

import 'failure.dart';

/// One translation of a database error into the closed failure set. The
/// SQL raises `reauth_required` (42501) when a sensitive command's identity
/// proof is missing or spent; that becomes "confirm with a new code", not the
/// generic "you have no permission".
FailureCode failureCodeForPostgrest(PostgrestException error) {
  if (error.message == 'reauth_required') return FailureCode.reauthRequired;
  return switch (error.code) {
    '42501' => FailureCode.denied,
    '40001' => FailureCode.conflict,
    '22023' || '23514' || '23502' || '23505' => FailureCode.invalidInput,
    _ => FailureCode.unavailable,
  };
}
