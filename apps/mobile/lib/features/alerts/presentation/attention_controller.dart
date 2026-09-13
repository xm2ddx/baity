import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../homes/domain/home.dart';
import '../domain/attention.dart';

class AttentionController extends ChangeNotifier {
  AttentionController({required this.repository, required this.home});
  final AttentionRepository repository;
  final Home home;
  List<HomeAttention> items = const [];
  bool busy = false;
  String? error;
  bool _disposed = false;

  Future<void> load() async {
    if (_disposed || busy) return;
    busy = true;
    error = null;
    items = const [];
    notifyListeners();
    try {
      if (!{
        HomeRole.owner,
        HomeRole.admin,
        HomeRole.member,
      }.contains(home.role)) {
        throw const AppFailure(FailureCode.denied);
      }
      final result = await repository.list(home.id);
      if (!_disposed) items = List.unmodifiable(result);
    } catch (failure) {
      if (!_disposed) error = failureMessage(failure);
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
