import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../domain/home.dart';
import '../domain/home_repository.dart';

/// Holds the home list for the signed-in session.
///
/// Every command reloads through the server projection, and the reload is only
/// applied when it still belongs to the current epoch: a result that arrives
/// after [clear] (sign-out, account switch) must never repopulate the screen
/// with the previous account's homes.
class HomesController extends ChangeNotifier {
  HomesController(this.repository);

  static const _tenures = {'owner', 'tenant', 'other'};
  static const _maxNameRunes = 80;

  final HomeRepository repository;

  List<Home> homes = const [];
  bool busy = false;
  String? error;
  bool _disposed = false;
  int _epoch = 0;
  final _createKey = IdempotencyKey();

  void clear() {
    _epoch++;
    homes = const [];
    error = null;
    busy = false;
    _createKey.reset();
    if (!_disposed) notifyListeners();
  }

  Future<bool> refresh() => _run(() async {});

  Future<bool> create(String name, String tenure) => _run(() async {
    final clean = name.trim();
    if (clean.isEmpty ||
        clean.runes.length > _maxNameRunes ||
        !_tenures.contains(tenure)) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.create(
      clean,
      tenure,
      _createKey.forPayload(idempotencyPayload([clean, tenure])),
    );
    _createKey.completed();
  });

  Future<bool> rename(Home home, String name) => _run(() async {
    final clean = name.trim();
    if (clean.isEmpty || clean.runes.length > _maxNameRunes) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.rename(home, clean);
  });

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    final epoch = _epoch;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      if (epoch != _epoch) return false;
      final rows = await repository.list();
      if (epoch != _epoch) return false;
      homes = rows;
      return true;
    } catch (failure) {
      if (epoch == _epoch) {
        error = failureMessage(failure);
        // A list we could not confirm is not shown: a stale row could offer a
        // home the server has already revoked.
        homes = const [];
      }
      return false;
    } finally {
      if (epoch == _epoch) {
        busy = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    super.dispose();
  }
}
