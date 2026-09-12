abstract interface class AuthRepository {
  String? get userId;
  Stream<String?> get sessionChanges;
  Future<void> requestCode(String email);
  Future<void> verifyCode(String email, String code);
  Future<void> signOut();
}
