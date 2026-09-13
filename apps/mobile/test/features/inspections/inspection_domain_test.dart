import 'package:bayti/features/inspections/domain/inspection.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/inspection_fake.dart';

void main() {
  test(
    'readings: Arabic digits and separator normalise; nothing is rounded',
    () {
      expect(normalizeReading('١٢٣٤٥٫٥'), '12345.5');
      expect(normalizeReading('۶۷۸'), '678');
      expect(normalizeReading(' 678.125 '), '678.125');
      expect(normalizeReading(''), '');
      for (final bad in ['-1', '1.2345', '1e3', '12,5', 'abc', '1234567890']) {
        expect(normalizeReading(bad), isNull, reason: bad);
      }
    },
  );

  test('stored readings lose only the trailing zeros', () {
    expect(displayReading('12345.500'), '12345.5');
    expect(displayReading('100.000'), '100');
    expect(displayReading('7'), '7');
    expect(displayReading(null), isNull);
  });

  test('a comparison lines rooms up and marks what changed', () {
    final before = fakeReport(
      'before',
      items: [
        fakeItem(
          'b1',
          roomId: 'r1',
          roomName: 'الصالة',
          condition: ItemCondition.good,
        ),
        fakeItem(
          'b2',
          roomId: 'r2',
          roomName: 'المطبخ',
          condition: ItemCondition.minorDamage,
        ),
        fakeItem(
          'b3',
          roomId: 'r3',
          roomName: 'غرفة النوم',
          condition: ItemCondition.good,
        ),
      ],
    );
    final after = fakeReport(
      'after',
      items: [
        fakeItem(
          'a1',
          roomId: 'r1',
          roomName: 'الصالة',
          condition: ItemCondition.majorDamage,
        ),
        fakeItem(
          'a2',
          roomId: 'r2',
          roomName: 'المطبخ',
          condition: ItemCondition.minorDamage,
        ),
        fakeItem(
          'a3',
          roomId: 'r9',
          roomName: 'الحديقة',
          condition: ItemCondition.good,
        ),
      ],
    );

    final rows = compareInspections(before, after);

    expect(rows.map((row) => row.roomName), [
      'الصالة',
      'المطبخ',
      'الحديقة',
      'غرفة النوم',
    ]);
    expect(rows[0].before, ItemCondition.good);
    expect(rows[0].after, ItemCondition.majorDamage);
    expect(rows[0].changed, isTrue);
    expect(rows[1].changed, isFalse);
    expect(
      rows[2].before,
      isNull,
      reason: 'the garden was not in the earlier report',
    );
    expect(
      rows[3].after,
      isNull,
      reason: 'the bedroom is not in the later report',
    );
  });

  test('a deleted room is still matched by the name both reports kept', () {
    final before = fakeReport(
      'before',
      items: [
        fakeItem(
          'b1',
          roomId: null,
          roomName: 'غرفة النوم',
          condition: ItemCondition.good,
        ),
      ],
    );
    final after = fakeReport(
      'after',
      items: [
        fakeItem(
          'a1',
          roomId: null,
          roomName: 'غرفة النوم',
          condition: ItemCondition.minorDamage,
        ),
      ],
    );
    final row = compareInspections(before, after).single;
    expect(row.before, ItemCondition.good);
    expect(row.after, ItemCondition.minorDamage);
  });

  test('not inspected is never counted as good', () {
    final report = fakeReport(
      'r',
      items: [
        fakeItem('i1', condition: ItemCondition.notInspected),
        fakeItem('i2', roomId: 'room-2', condition: ItemCondition.good),
      ],
    );
    expect(report.notInspectedCount, 1);
    expect(ItemCondition.notInspected.isDamage, isFalse);
  });
}
