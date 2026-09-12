/// What the server was able to conclude, never a confidence level.
enum HealthStatus {
  /// Every component had data: the number stands on the full formula.
  scored,

  /// Enough coverage to compute, but some components had nothing to measure.
  partial,

  /// Too little to say anything. There is no score, and none is invented.
  insufficientData,
  unknown;

  static HealthStatus fromCode(Object? code) => switch (code) {
    'scored' => HealthStatus.scored,
    'partial' => HealthStatus.partial,
    'insufficient_data' => HealthStatus.insufficientData,
    _ => HealthStatus.unknown,
  };

  bool get hasScore =>
      this == HealthStatus.scored || this == HealthStatus.partial;
}

class HealthComponent {
  const HealthComponent({
    required this.code,
    required this.weight,
    required this.missingCount,
    required this.reasons,
    this.score,
  });

  final String code;
  final int weight;

  /// Null means the component had nothing to measure; its weight was dropped
  /// from the total rather than counted as a pass.
  final double? score;
  final int missingCount;
  final List<String> reasons;

  bool get measured => score != null;
}

class HealthReport {
  const HealthReport({
    required this.version,
    required this.status,
    required this.dataCoverage,
    required this.asOf,
    required this.computedAt,
    required this.stale,
    required this.components,
    this.score,
  });

  /// The formula version this number was produced by. A later version does not
  /// reinterpret an older snapshot.
  final String version;
  final int? score;
  final HealthStatus status;

  /// Share of the formula's weight that had data, between 0 and 1.
  final double dataCoverage;
  final DateTime asOf;
  final DateTime computedAt;

  /// The home changed after this snapshot: what is shown is old, and says so.
  final bool stale;
  final List<HealthComponent> components;

  int get coveragePercent => (dataCoverage * 100).round();
}
