import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/presentation/home_dashboard_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump.dart';

void main() {
  testWidgets('dashboard preserves long Arabic names at large text scale', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      Scaffold(
        body: ListView(
          children: const [
            HomeDashboardHeader(
              home: Home(
                id: 'home',
                name: 'منزل العائلة في الحي الجديد',
                role: HomeRole.owner,
                revision: 1,
              ),
            ),
          ],
        ),
      ),
      size: const Size(320, 480),
      textScale: 2,
    );
    expect(find.text('منزل العائلة في الحي الجديد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('actions use RTL columns and stack when text grows', (
    tester,
  ) async {
    Widget screen() => const Scaffold(
      body: SingleChildScrollView(
        child: HomeDashboardActions(
          children: [
            Card(
              key: Key('first'),
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('الطوارئ'),
              ),
            ),
            Card(
              key: Key('second'),
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('الصيانة'),
              ),
            ),
          ],
        ),
      ),
    );
    await pumpScreen(tester, screen(), size: const Size(900, 900));
    final first = find.byKey(const Key('first'));
    final second = find.byKey(const Key('second'));
    expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
    expect(
      tester.getTopLeft(first).dx,
      greaterThan(tester.getTopLeft(second).dx),
    );
    await pumpScreen(
      tester,
      screen(),
      size: const Size(900, 900),
      textScale: 2,
    );
    expect(
      tester.getTopLeft(second).dy,
      greaterThan(tester.getBottomLeft(first).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
