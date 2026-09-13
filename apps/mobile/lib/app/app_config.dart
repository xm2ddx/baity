/// Backend endpoint configuration supplied at build time with --dart-define.
/// Nothing here is a secret: the publishable key and the Firebase values are
/// client identifiers, and authorization is enforced server-side by RLS, never
/// by key possession. No default points at a real project, so a misconfigured
/// build fails visibly instead of silently talking to the wrong environment.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabasePublishableKey,
    this.firebaseApiKey = '',
    this.firebaseAppId = '',
    this.firebaseSenderId = '',
    this.firebaseProjectId = '',
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabasePublishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
    firebaseApiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    firebaseAppId: String.fromEnvironment('FIREBASE_ANDROID_APP_ID'),
    firebaseSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    firebaseProjectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
  );

  final String supabaseUrl;
  final String supabasePublishableKey;
  final String firebaseApiKey;
  final String firebaseAppId;
  final String firebaseSenderId;
  final String firebaseProjectId;

  bool get isComplete {
    final uri = Uri.tryParse(supabaseUrl);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        supabasePublishableKey.trim().isNotEmpty;
  }

  /// Phone alerts are optional, but all four Firebase values come together:
  /// a partial set would start Firebase against the wrong project.
  bool get hasFirebase => [
    firebaseApiKey,
    firebaseAppId,
    firebaseSenderId,
    firebaseProjectId,
  ].every((value) => value.trim().isNotEmpty);
}
