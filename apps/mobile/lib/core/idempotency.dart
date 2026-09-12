import 'operation_id.dart';

/// Keeps one idempotency key alive across retries of the *same* payload.
///
/// After an uncertain result (timeout, dropped connection) the user taps again;
/// reusing the key lets the server return the first result instead of creating a
/// second home or a second appliance. Changing the payload starts a new key, so a
/// genuinely different request is never swallowed by the previous receipt.
class IdempotencyKey {
  String? _key;
  String? _payload;

  String forPayload(String payload) {
    if (_payload != payload || _key == null) {
      _key = newOperationId();
      _payload = payload;
    }
    return _key!;
  }

  /// Called once the server confirmed the write, so the next request is new.
  void completed() {
    _key = null;
    _payload = null;
  }

  void reset() => completed();
}

/// Length-prefixed so no field value can imitate a different combination.
String idempotencyPayload(List<Object?> parts) => parts
    .map((part) => part == null ? '-' : '${'$part'.length}:$part')
    .join('|');
