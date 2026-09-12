import 'health_score.dart';

/// Port for the home health score.
///
/// The number is produced and stored by the server; the client can ask for a
/// recalculation but can never supply a score (§29). Reading never computes, so
/// a stale snapshot stays visibly stale instead of being silently refreshed.
abstract interface class HealthRepository {
  /// The latest stored snapshot, or null when none has been computed yet.
  Future<HealthReport?> read(String homeId);

  /// Asks the server to compute for the current data. Deterministic: the same
  /// inputs return the same snapshot rather than a second one.
  Future<void> refresh(String homeId);
}
