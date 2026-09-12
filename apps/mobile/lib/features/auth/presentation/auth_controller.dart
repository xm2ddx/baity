import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../domain/auth_repository.dart';

class AuthController extends ChangeNotifier {
  AuthController(this.repository) : userId = repository.userId {
    _subscription = repository.sessionChanges.listen(
      (id) {
        userId = id;
        error = null;
        notifyListeners();
      },
      onError: (Object _) {
        error = failureMessage(const AppFailure(FailureCode.unavailable));
        notifyListeners();
      },
    );
  }
  final AuthRepository repository;
  late final StreamSubscription<String?> _subscription;
  String? userId;
  String? error;
  String? codeEmail;
  bool busy = false;
  bool _disposed = false;
  DateTime? _resendAfter;

  Future<void> sendCode(String email) => _run(() async {
    final normalized = email.trim().toLowerCase();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(normalized) ||
        normalized.length > 254) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    if (_resendAfter != null && DateTime.now().isBefore(_resendAfter!)) {
      throw const AppFailure(FailureCode.rateLimited);
    }
    await repository.requestCode(normalized);
    codeEmail = normalized;
    _resendAfter = DateTime.now().add(const Duration(seconds: 60));
  });

  Future<void> verify(String code) => _run(() async {
    if (codeEmail == null || !RegExp(r'^\d{6,8}$').hasMatch(code.trim())) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.verifyCode(codeEmail!, code.trim());
    userId = repository.userId;
  });

  Future<void> signOut() => _run(() async {
    await repository.signOut();
    userId = null;
    codeEmail = null;
  });

  Future<void> _run(Future<void> Function() action) async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } catch (e) {
      error = failureMessage(e);
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
