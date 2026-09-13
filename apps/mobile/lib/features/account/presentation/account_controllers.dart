import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../domain/account.dart';

final _codePattern = RegExp(r'^\d{6,8}$');

/// Asking to delete the account: see the plan, prove identity with a fresh
/// code, then schedule. Nothing is scheduled without a verified code.
class AccountDeletionController extends ChangeNotifier {
  AccountDeletionController(this.repository);

  final AccountRepository repository;

  AccountDeletionPlan? plan;
  String? error;
  bool busy = false;
  String? _challenge;
  bool codeSent = false;
  DateTime? scheduledFor;
  bool _disposed = false;

  bool get awaitingCode => _challenge != null;

  Future<bool> loadPlan() => _run(() async {
    plan = await repository.deletionPlan();
  });

  /// Opens a challenge and mails the code in one step.
  Future<bool> sendCode() => _run(() async {
    if (plan?.blocked ?? true) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    _challenge ??= await repository.beginDeletionReauth();
    await repository.requestReauthCode(_challenge!);
    codeSent = true;
  });

  Future<bool> confirm(String code) => _run(() async {
    final challenge = _challenge;
    final normalized = code.trim();
    if (challenge == null || !_codePattern.hasMatch(normalized)) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.verifyReauthCode(challenge, normalized);
    scheduledFor = await repository.requestDeletion(challenge);
  });

  Future<bool> _run(Future<void> Function() action) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
      return true;
    } catch (e) {
      error = failureMessage(e);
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

/// The signed-in account's state, checked once after sign-in.
class AccountStatusController extends ChangeNotifier {
  AccountStatusController(this.repository);

  final AccountRepository repository;

  AccountStatus? status;
  bool failed = false;
  bool busy = false;
  String? error;
  bool _disposed = false;

  Future<void> load() async {
    if (busy || _disposed) return;
    busy = true;
    failed = false;
    notifyListeners();
    try {
      status = await repository.status();
    } catch (_) {
      failed = true;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> cancel() async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await repository.cancelDeletion();
      status = await repository.status();
      return true;
    } catch (e) {
      error = failureMessage(e);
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
