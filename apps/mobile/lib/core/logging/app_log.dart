import 'dart:developer' as developer;

/// Structured, redacted logging. Emails, invitation tokens, verification codes,
/// JWTs and document text must never reach a log sink: the brief treats them as
/// sensitive (§46), and a crash reporter keeps whatever we hand it.
abstract final class AppLog {
  static final _jwt = RegExp(r'\beyJ[\w-]+\.[\w-]+\.[\w-]+\b');
  static final _email = RegExp(r'[^\s@]+@[^\s@]+');
  static final _longToken = RegExp('[0-9a-fA-F]{32,}');
  static final _digits = RegExp(r'\d{4,}');

  /// Replaces values that identify a person or grant access with fixed markers.
  /// Order matters: JWTs before generic tokens, tokens before digit runs.
  static String redact(String input) => input
      .replaceAll(_jwt, '[token]')
      .replaceAll(_email, '[email]')
      .replaceAll(_longToken, '[token]')
      .replaceAll(_digits, '[number]');

  static void event(String code, {Map<String, Object?> fields = const {}}) {
    final rendered = fields.entries
        .map((entry) => '${entry.key}=${redact('${entry.value}')}')
        .join(' ');
    developer.log(rendered.isEmpty ? code : '$code $rendered', name: 'bayti');
  }

  /// Logs the error type and a redacted rendering; never the raw provider payload.
  static void failure(String code, Object error) => event(
    code,
    fields: {'type': error.runtimeType.toString(), 'detail': '$error'},
  );
}
