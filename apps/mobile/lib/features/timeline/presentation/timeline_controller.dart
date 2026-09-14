import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/logging/app_log.dart';
import '../../homes/domain/home.dart';
import '../domain/timeline.dart';

class TimelineController extends ChangeNotifier {
  TimelineController({required this.repository, required this.home});

  final TimelineRepository repository;
  final Home home;

  static const pageSize = 60;

  final List<TimelineEvent> events = [];
  bool busy = false;
  bool loaded = false;
  bool hasMore = false;
  String? error;

  Future<void> load() async {
    if (busy) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final page = await repository.list(home.id, limit: pageSize);
      events
        ..clear()
        ..addAll(page);
      hasMore = page.length == pageSize;
      loaded = true;
    } catch (failure) {
      AppLog.failure('timeline_load', failure);
      error = failureMessage(failure);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> loadOlder() async {
    if (busy || !hasMore || events.isEmpty) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final page = await repository.list(
        home.id,
        after: TimelineCursor.after(events.last),
        limit: pageSize,
      );
      events.addAll(page);
      hasMore = page.length == pageSize;
    } catch (failure) {
      AppLog.failure('timeline_load_older', failure);
      error = failureMessage(failure);
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
