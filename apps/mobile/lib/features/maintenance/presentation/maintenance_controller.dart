import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../homes/domain/home.dart';
import '../domain/maintenance.dart';
import '../domain/maintenance_repository.dart';

/// Open work for one home.
///
/// Overdue is whatever the server said it is. Recomputing it from the device
/// clock would let a wrong clock mark work late, or hide that it is (§52).
class MaintenanceController extends ChangeNotifier {
  MaintenanceController({required this.repository, required this.home});

  final MaintenanceRepository repository;
  final Home home;

  List<MaintenanceTask> tasks = const [];
  bool busy = false;
  bool loaded = false;
  String? error;
  bool _disposed = false;
  final _completeKey = IdempotencyKey();
  final _skipKey = IdempotencyKey();

  /// A member runs the household work; a viewer never does.
  bool get canWork =>
      home.role == HomeRole.owner ||
      home.role == HomeRole.admin ||
      home.role == HomeRole.member;

  List<MaintenanceTask> get overdue =>
      tasks.where((task) => task.overdue).toList(growable: false);
  List<MaintenanceTask> get upcoming =>
      tasks.where((task) => !task.overdue).toList(growable: false);

  Future<bool> load() => _run(() async {});

  Future<bool> complete(
    MaintenanceTask task, {
    required DateTime performedOn,
    String notes = '',
    String performedBy = '',
  }) => _run(() async {
    if (!canWork) throw const AppFailure(FailureCode.denied);
    final today = DateTime.now();
    // The server refuses a future date too; refusing here saves a round trip and
    // says why in the user's own words.
    if (DateTime(
      performedOn.year,
      performedOn.month,
      performedOn.day,
    ).isAfter(DateTime(today.year, today.month, today.day))) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    if (notes.trim().runes.length > 2000 ||
        performedBy.trim().runes.length > 120) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.completeTask(
      home.id,
      task,
      performedOn: performedOn,
      notes: notes.trim().isEmpty ? null : notes.trim(),
      performedByLabel: performedBy.trim().isEmpty ? null : performedBy.trim(),
      key: _completeKey.forPayload(
        jsonEncode([
          home.id,
          task.id,
          task.revision,
          performedOn.toIso8601String(),
          notes,
          performedBy,
        ]),
      ),
    );
    _completeKey.completed();
  });

  Future<bool> skip(MaintenanceTask task, {required String reason}) =>
      _run(() async {
        if (!canWork) throw const AppFailure(FailureCode.denied);
        final clean = reason.trim();
        if (clean.isEmpty || clean.runes.length > 200) {
          throw const AppFailure(FailureCode.invalidInput);
        }
        await repository.skipTask(
          home.id,
          task,
          reason: clean,
          key: _skipKey.forPayload(
            jsonEncode([home.id, task.id, task.revision, clean]),
          ),
        );
        _skipKey.completed();
      });

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      tasks = await repository.tasks(home.id, status: TaskStatus.open);
      // Only a completed read counts as loaded, so a failure never renders as
      // an empty schedule.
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
