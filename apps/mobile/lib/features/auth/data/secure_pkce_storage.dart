import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The PKCE code verifier is a short-lived credential, so it belongs in the
/// platform keystore next to the session rather than in shared preferences.
class SecurePkceStorage extends GotrueAsyncStorage {
  SecurePkceStorage(this.storage);

  final FlutterSecureStorage storage;
  static const _prefix = 'bayti.auth.pkce.v1.';

  @override
  Future<String?> getItem({required String key}) =>
      storage.read(key: '$_prefix$key');

  @override
  Future<void> setItem({required String key, required String value}) =>
      storage.write(key: '$_prefix$key', value: value);

  @override
  Future<void> removeItem({required String key}) =>
      storage.delete(key: '$_prefix$key');
}
