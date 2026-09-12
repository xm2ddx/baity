import 'failure.dart';

/// An exact amount with its currency.
///
/// There is no constructor that takes a double. A binary float cannot hold
/// 0.10 exactly, and a ledger that drifts by a hundredth is a ledger nobody can
/// reconcile (§32). The value is kept and transported as the decimal string the
/// server stores, and arithmetic across currencies is simply not offered.
class Money {
  const Money._(this.amount, this.currency);

  /// Parses the wire form. Rejects anything the server would reject, so a typo
  /// is caught where the user can still see their own input.
  factory Money.parse(String amount, String currency, {int minorUnits = 2}) {
    final clean = amount.trim();
    if (!RegExp(r'^[0-9]{1,15}(\.[0-9]{1,4})?$').hasMatch(clean) ||
        currency.trim().length != 3) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    final decimals = clean.contains('.') ? clean.split('.')[1].length : 0;
    if (decimals > minorUnits) throw const AppFailure(FailureCode.invalidInput);
    return Money._(clean, currency.trim().toUpperCase());
  }

  /// For values that came from the server, which already validated them.
  factory Money.fromServer(String amount, String currency) =>
      Money._(amount.trim(), currency.trim().toUpperCase());

  final String amount;
  final String currency;

  /// Trailing zeros the database adds (1234.5600) are noise on screen; the value
  /// itself is never changed, only how it reads.
  String get display {
    if (!amount.contains('.')) return '$amount $currency';
    final trimmed = amount
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
    return '$trimmed $currency';
  }

  @override
  String toString() => display;

  @override
  bool operator ==(Object other) =>
      other is Money && other.amount == amount && other.currency == currency;

  @override
  int get hashCode => Object.hash(amount, currency);
}
