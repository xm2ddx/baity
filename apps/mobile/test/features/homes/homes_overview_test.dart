import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/presentation/homes_overview.dart';
import 'package:bayti/l10n/app_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump.dart';

const _homes = [
  Home(
    id: 'one',
    name: 'منزل العائلة',
    role: HomeRole.owner,
    revision: 1,
    tenure: 'owner',
  ),
  Home(
    id: 'two',
    name: 'شقة بإطلالة على الحديقة',
    role: HomeRole.viewer,
    revision: 1,
  ),
];

void main() {
  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(420, 900),
    double scale = 1,
    List<Home> homes = _homes,
    String? error,
    bool busy = false,
    VoidCallback? onJoin,
    void Function(Home)? onOpen,
    void Function(Home)? onRename,
    Future<void> Function()? onRefresh,
  }) => pumpScreen(
    tester,
    Scaffold(
      body: HomesOverview(
        homes: homes,
        busy: busy,
        error: error,
        onRefresh: onRefresh ?? () async {},
        onJoin: onJoin ?? () {},
        onOpen: onOpen ?? (_) {},
        onRename: onRename ?? (_) {},
      ),
    ),
    size: size,
    textScale: scale,
  );

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 180);
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'opening and renaming are separate, with server role controlling rename',
    (tester) async {
      final opened = <String>[], renamed = <String>[];
      var joined = 0;
      await show(
        tester,
        onJoin: () => joined++,
        onOpen: (h) => opened.add(h.id),
        onRename: (h) => renamed.add(h.id),
      );
      await tester.tap(find.byKey(const Key('homes-join-shortcut')));
      expect(joined, 1);
      final rename = find.byTooltip(AppText.rename);
      await reveal(tester, rename);
      await tester.tap(rename);
      expect(renamed, ['one']);
      expect(opened, isEmpty);
      final second = find.byKey(const Key('home-open-two'));
      await reveal(tester, second);
      expect(
        find.descendant(of: second, matching: find.byTooltip(AppText.rename)),
        findsNothing,
      );
      await tester.tap(second);
      expect(opened, ['two']);
    },
  );

  testWidgets('two columns on wide screens become one at large text', (
    tester,
  ) async {
    await show(tester, size: const Size(1000, 1300));
    final first = find.byKey(const Key('home-open-one'));
    final second = find.byKey(const Key('home-open-two'));
    expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
    expect(
      tester.getTopLeft(first).dx,
      greaterThan(tester.getTopLeft(second).dx),
      reason: 'first card is on the RTL leading side',
    );
    await show(tester, size: const Size(1000, 2000), scale: 2);
    expect(
      tester.getTopLeft(second).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'small landscape and 200% text allow scrolling through the last home',
    (tester) async {
      await show(tester, size: const Size(320, 360), scale: 2);
      final last = find.byKey(const Key('home-open-two'));
      await reveal(tester, last);
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text(AppText.roleViewer), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty guidance and load errors do not invent a home count', (
    tester,
  ) async {
    await show(tester, homes: const []);
    await reveal(tester, find.text(AppText.homesEmptyTitle));
    expect(find.textContaining('عدد المنازل:'), findsNothing);
    var retried = 0;
    await show(
      tester,
      error: 'تعذر تحديث القائمة',
      onRefresh: () async {
        retried++;
      },
    );
    await reveal(tester, find.text(AppText.retry));
    await tester.tap(find.text(AppText.retry));
    expect(retried, 1);
    expect(find.byKey(const Key('home-open-one')), findsNothing);
    expect(find.textContaining('عدد المنازل:'), findsNothing);
  });
}
