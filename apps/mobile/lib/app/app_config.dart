/// Backend endpoint configuration supplied at build time with --dart-define.
/// Nothing here is a secret: the publishable key is a client identifier and
/// authorization is enforced server-side by RLS, never by key possession. No
/// default points at a real project, so a misconfigured build fails visibly
/// instead of silently talking to the wrong environment.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabasePublishableKey,
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabasePublishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );

  final String supabaseUrl;
  final String supabasePublishableKey;

  bool get isComplete {
    final uri = Uri.tryParse(supabaseUrl);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        supabasePublishableKey.trim().isNotEmpty;
  }
}
