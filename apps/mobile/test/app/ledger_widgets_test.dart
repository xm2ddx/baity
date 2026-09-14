import 'package:bayti/app/app_theme.dart';
import 'package:bayti/app/motion.dart';
import 'package:bayti/app/widgets/ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/pump.dart';

void main() {
  test('dates read in Arabic with western digits', () {
    expect(ledgerDate(DateTime(2026, 9, 10)), '10 سبتمبر 2026');
    expect(arabicMonth(DateTime(2026, 12, 1)), 'ديسمبر');
  });

  testWidgets('a date block announces the full date', (tester) async {
    await pumpScreen(
      tester,
      Scaffold(
        body: Center(child: DateBlock(date: DateTime(2026, 10, 5))),
      ),
    );
    expect(find.bySemanticsLabel('5 أكتوبر 2026'), findsOneWidget);
  });

  testWidgets('counting up ends on the exact value', (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(body: Center(child: CountUpText(value: 87))),
    );
    expect(find.text('87'), findsOneWidget);
  });

  testWidgets('with animations off, motion takes no time at all', (
    tester,
  ) async {
    late Duration seen;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Builder(
          builder: (context) {
            seen = Motion.of(context, Motion.count);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(seen, Duration.zero);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: Builder(
          builder: (context) {
            seen = Motion.of(context, Motion.count);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(seen, Motion.count);
  });

  testWidgets('status tags and the donut render with their text', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: Column(
          children: [
            StatusTag(label: 'متأخرة', tone: TagTone.alert),
            DonutChart(
              segments: [
                DonutSegment(
                  value: 1250,
                  color: BaytiColors.orange,
                  label: 'شراء',
                ),
                DonutSegment(
                  value: 450,
                  color: BaytiColors.teal,
                  label: 'صيانة',
                ),
              ],
              center: Text('1,700'),
            ),
          ],
        ),
      ),
    );
    expect(find.text('متأخرة'), findsOneWidget);
    expect(find.text('1,700'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
