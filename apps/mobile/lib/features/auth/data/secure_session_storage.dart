import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage(this.storage);
  final FlutterSecureStorage storage;
  static const _key = 'bayti.auth.session.v1';
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() => storage.containsKey(key: _key);
  @override
  Future<String?> accessToken() => storage.read(key: _key);
  @override
  Future<void> persistSession(String session) =>
      storage.write(key: _key, value: session);
  @override
  Future<void> removePersistedSession() => storage.delete(key: _key);
}
