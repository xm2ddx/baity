import 'package:bayti/features/timeline/domain/timeline.dart';
import 'package:bayti/features/timeline/presentation/timeline_controller.dart';
import 'package:bayti/features/timeline/presentation/timeline_page.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump.dart';
import '../../support/scope.dart';
import '../../support/timeline_fake.dart';

void main() {
  late FakeTimelineRepository timeline;

  setUp(() {
    timeline = FakeTimelineRepository()
      ..rows.addAll([
        fakeTimelineEvent(
          'expense-1',
          on: DateTime(2026, 9, 1),
          assetName: 'مكيف الصالة',
        ),
        fakeTimelineEvent(
          'event-1',
          kind: TimelineKind.maintenance,
          subkind: 'completed',
          on: DateTime(2026, 9, 1),
          title: 'تنظيف الفلتر',
          assetName: 'مكيف الصالة',
        ),
        fakeTimelineEvent(
          'report-1',
          kind: TimelineKind.inspection,
          subkind: 'move_in',
          on: DateTime(2026, 8, 3),
        ),
      ]);
  });

  testWidgets('groups by month with titles, assets and amounts', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      TimelinePage(scope: testScope(timeline: timeline)),
    );

    expect(find.text('سبتمبر 2026'), findsOneWidget);
    expect(find.text('أغسطس 2026'), findsOneWidget);
    expect(find.text('مصروف: صيانة'), findsOneWidget);
    expect(find.text('تمت صيانة: تنظيف الفلتر'), findsOneWidget);
    expect(find.text('450 SAR'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('معاينة استلام'), 200);
    expect(find.text('معاينة استلام'), findsOneWidget);
  });

  testWidgets('empty history says so', (tester) async {
    timeline.rows.clear();
    await pumpScreen(
      tester,
      TimelinePage(scope: testScope(timeline: timeline)),
    );
    expect(find.text('السجل فارغ'), findsOneWidget);
  });

  testWidgets('a failure shows a message, not an empty history', (
    tester,
  ) async {
    timeline.failure = Exception('down');
    await pumpScreen(
      tester,
      TimelinePage(scope: testScope(timeline: timeline)),
    );
    expect(find.text('السجل فارغ'), findsNothing);
    expect(find.textContaining('تعذر الاتصال'), findsOneWidget);
  });

  test('older pages continue after the last entry without repeats', () async {
    timeline.rows.addAll([
      for (var i = 0; i < 70; i++)
        fakeTimelineEvent('bulk-$i', on: DateTime(2026, 7, 1)),
    ]);
    final controller = TimelineController(
      repository: timeline,
      home: testScope().home,
    );
    await controller.load();
    expect(controller.events, hasLength(TimelineController.pageSize));
    expect(controller.hasMore, isTrue);

    await controller.loadOlder();
    final ids = controller.events.map((e) => e.sourceId).toList();
    expect(ids, hasLength(73));
    expect(ids.toSet(), hasLength(73));
    expect(controller.hasMore, isFalse);
    expect(timeline.requests.last?.beforeId, isNotNull);
  });
}
