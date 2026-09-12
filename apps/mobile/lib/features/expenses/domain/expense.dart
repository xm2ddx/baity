import '../../../core/money.dart';

/// What the spending was for. A refund is a kind of its own, never a negative
/// amount, so a screen can show what was spent and what came back.
enum ExpenseKind {
  purchase,
  installation,
  maintenance,
  repair,
  replacement,
  refund,
  other,
  unknown;

  static ExpenseKind fromCode(Object? code) => switch (code) {
    'purchase' => ExpenseKind.purchase,
    'installation' => ExpenseKind.installation,
    'maintenance' => ExpenseKind.maintenance,
    'repair' => ExpenseKind.repair,
    'replacement' => ExpenseKind.replacement,
    'refund' => ExpenseKind.refund,
    'other' => ExpenseKind.other,
    _ => ExpenseKind.unknown,
  };

  String? get code => this == ExpenseKind.unknown ? null : name;

  bool get isRefund => this == ExpenseKind.refund;
}

class Expense {
  const Expense({
    required this.id,
    required this.money,
    required this.occurredOn,
    required this.kind,
    required this.revision,
    this.assetId,
    this.maintenanceEventId,
    this.notes,
  });

  final String id;
  final String? assetId;

  /// The maintenance this money paid for, when it came from a completed task.
  final String? maintenanceEventId;
  final Money money;
  final DateTime occurredOn;
  final ExpenseKind kind;
  final String? notes;
  final int revision;
}

/// A total for one currency and one kind. Totals are never merged across
/// currencies: adding SAR to USD without a sourced rate produces a number that
/// means nothing.
class ExpenseTotal {
  const ExpenseTotal({
    required this.money,
    required this.kind,
    required this.entries,
  });

  final Money money;
  final ExpenseKind kind;
  final int entries;
}
