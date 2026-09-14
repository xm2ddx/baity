import 'package:flutter/foundation.dart';

import '../../../app/home_scope.dart';
import '../../../core/logging/app_log.dart';
import '../../alerts/domain/attention.dart';
import '../../assets/domain/asset.dart';
import '../../expenses/domain/expense.dart';
import '../../health/domain/health_score.dart';
import '../domain/home.dart';

/// The dashboard reads four things at once and shows each as soon as it is
/// known. One section failing never hides the others, and every number comes
/// from the server: nothing here is estimated on the phone.
class HomeDashboardController extends ChangeNotifier {
  HomeDashboardController({required this.scope, DateTime Function()? today})
    : _today = today ?? DateTime.now;

  final HomeScope scope;
  final DateTime Function() _today;

  HealthReport? health;
  bool healthFailed = false;

  List<HomeAttention> upcoming = const [];
  bool upcomingFailed = false;

  /// Spent this month in SAR, refunds excluded, as a whole-riyal string.
  String? monthSpent;
  bool expensesFailed = false;

  List<Asset> assets = const [];
  Map<String, String> roomNames = const {};
  bool assetsFailed = false;

  bool loaded = false;
  bool busy = false;

  /// A viewer is given neither the attention feed nor the ledger.
  bool get readsHousehold => scope.home.role != HomeRole.viewer;

  int get overdueCount =>
      upcoming.where((item) => item.daysRemaining < 0).length;

  int get maintenanceCount =>
      upcoming.where((item) => item.kind == AttentionKind.maintenance).length;

  DateTime get month => _today();

  Future<void> load() async {
    if (busy) return;
    busy = true;
    notifyListeners();
    await Future.wait([
      _loadHealth(),
      _loadAssets(),
      if (readsHousehold) _loadUpcoming(),
      if (readsHousehold) _loadExpenses(),
    ]);
    loaded = true;
    busy = false;
    notifyListeners();
  }

  Future<void> _loadHealth() async {
    try {
      health = await scope.health.read(scope.home.id);
      healthFailed = false;
    } catch (failure) {
      AppLog.failure('dashboard_health', failure);
      healthFailed = true;
    }
  }

  Future<void> _loadUpcoming() async {
    try {
      final items = await scope.attention.list(scope.home.id);
      upcoming = [...items]..sort((a, b) => a.dueOn.compareTo(b.dueOn));
      upcomingFailed = false;
    } catch (failure) {
      AppLog.failure('dashboard_upcoming', failure);
      upcomingFailed = true;
    }
  }

  Future<void> _loadExpenses() async {
    try {
      final now = _today();
      final totals = await scope.expenses.totals(
        scope.home.id,
        from: DateTime(now.year, now.month),
        to: DateTime(now.year, now.month, now.day),
      );
      monthSpent = spentInSar(totals);
      expensesFailed = false;
    } catch (failure) {
      AppLog.failure('dashboard_expenses', failure);
      expensesFailed = true;
    }
  }

  Future<void> _loadAssets() async {
    try {
      if (readsHousehold) {
        final results = await Future.wait([
          scope.assets.assets(scope.home.id),
          scope.assets.rooms(scope.home.id),
        ]);
        assets = [
          for (final asset in results[0] as List<Asset>)
            if (asset.isActive) asset,
        ];
        roomNames = {
          for (final room in results[1] as List<Room>) room.id: room.name,
        };
      } else {
        assets = await scope.assets.sharedAssets(scope.home.id);
        roomNames = const {};
      }
      assetsFailed = false;
    } catch (failure) {
      AppLog.failure('dashboard_assets', failure);
      assetsFailed = true;
    }
  }
}

/// Sums SAR totals except refunds in exact minor units and shows whole riyals
/// with thousands separators. Other currencies are not converted or added.
/// Shared by the dashboard tile and the ledger's ring.
String spentInSar(List<ExpenseTotal> totals) {
  var halalas = BigInt.zero;
  for (final total in totals) {
    if (total.money.currency != 'SAR' || total.kind.isRefund) continue;
    final parts = total.money.amount.split('.');
    final fraction = (parts.length > 1 ? parts[1] : '')
        .padRight(2, '0')
        .substring(0, 2);
    halalas +=
        BigInt.parse(parts[0]) * BigInt.from(100) + BigInt.parse(fraction);
  }
  final riyals = (halalas ~/ BigInt.from(100)).toString();
  final grouped = StringBuffer();
  for (var i = 0; i < riyals.length; i++) {
    if (i > 0 && (riyals.length - i) % 3 == 0) grouped.write(',');
    grouped.write(riyals[i]);
  }
  return grouped.toString();
}
