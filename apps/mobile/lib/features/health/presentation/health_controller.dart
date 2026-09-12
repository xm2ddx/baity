import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../homes/domain/home.dart';
import '../domain/health_repository.dart';
import '../domain/health_score.dart';

/// The home health score for one home.
///
/// Reading and recomputing are separate on purpose: opening a screen shows what
/// the server last concluded, and only an explicit action asks for a new
/// calculation. That keeps "this number is from before your change" visible.
class HealthController extends ChangeNotifier {
  HealthController({required this.repository, required this.home});

  final HealthRepository repository;
  final Home home;

  HealthReport? report;
  bool busy = false;
  bool loaded = false;
  String? error;
  bool _disposed = false;

  /// A viewer has no access to the raw score; the server returns nothing for it.
  bool get canRead =>
      home.role == HomeRole.owner ||
      home.role == HomeRole.admin ||
      home.role == HomeRole.member;

  Future<bool> load() => _run(() async {});

  Future<bool> refresh() => _run(() async {
    if (!canRead) throw const AppFailure(FailureCode.denied);
    await repository.refresh(home.id);
  });

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      report = await repository.read(home.id);
      loaded = true;
      return true;
    } catch (failure) {
      error = failureMessage(failure);
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
