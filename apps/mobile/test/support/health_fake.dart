import 'package:bayti/features/health/domain/health_repository.dart';
import 'package:bayti/features/health/domain/health_score.dart';

/// In-memory health port. `report` is whatever the server would have stored, so
/// a test can present a stale or an unscored home without arranging real data.
class FakeHealthRepository implements HealthRepository {
  HealthReport? report;
  int refreshes = 0;
  int failuresRemaining = 0;
  Object? failure;

  /// What [refresh] should make the next read return.
  HealthReport? computed;

  Future<T> _maybeFail<T>(T Function() value) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw failure ?? Exception('transient');
    }
    return value();
  }

  @override
  Future<HealthReport?> read(String homeId) => _maybeFail(() => report);

  @override
  Future<void> refresh(String homeId) => _maybeFail(() {
    refreshes++;
    if (computed != null) report = computed;
  });
}

HealthComponent fakeComponent(
  String code, {
  int weight = 25,
  double? score = 100,
  int missingCount = 0,
  List<String> reasons = const [],
}) => HealthComponent(
  code: code,
  weight: weight,
  score: score,
  missingCount: missingCount,
  reasons: reasons,
);

HealthReport fakeReport({
  int? score = 87,
  HealthStatus status = HealthStatus.scored,
  double dataCoverage = 1,
  bool stale = false,
  List<HealthComponent>? components,
}) => HealthReport(
  version: 'HHS-1',
  score: score,
  status: status,
  dataCoverage: dataCoverage,
  asOf: DateTime(2026, 9, 12),
  computedAt: DateTime(2026, 9, 12, 10),
  stale: stale,
  components:
      components ??
      [
        fakeComponent('asset_condition', score: 92),
        fakeComponent('maintenance', score: 76),
        fakeComponent('warranty', weight: 15, score: 94),
        fakeComponent('safety', weight: 15, score: 88),
        fakeComponent(
          'critical_alerts',
          weight: 10,
          reasons: ['alerting_not_implemented'],
        ),
        fakeComponent('documentation', weight: 10, score: 80),
      ],
);
