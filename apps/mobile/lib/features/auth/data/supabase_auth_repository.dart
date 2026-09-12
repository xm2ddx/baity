import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this.client);
  final SupabaseClient client;
  @override
  String? get userId => client.auth.currentUser?.id;
  @override
  Stream<String?> get sessionChanges => client.auth.onAuthStateChange
      .map((state) => state.session?.user.id)
      .distinct();
  @override
  Future<void> requestCode(String email) =>
      _guard(() => client.auth.signInWithOtp(email: email));
  @override
  Future<void> verifyCode(String email, String code) => _guard(() async {
    await client.auth.verifyOTP(email: email, token: code, type: OtpType.email);
  });
  @override
  Future<void> signOut() => _guard(() async {
    // Revoke on our server before clearing the token. Network failure is not reported as remote logout.
    await client.rpc('revoke_current_session');
    await client.auth.signOut(scope: SignOutScope.local);
  });
  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action().timeout(const Duration(seconds: 15));
    } on AuthException catch (e) {
      throw AppFailure(
        e.statusCode == '429' ? FailureCode.rateLimited : FailureCode.denied,
      );
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }
}
