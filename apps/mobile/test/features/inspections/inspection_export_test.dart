import 'dart:typed_data';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/inspections/data/android_inspection_export_saver.dart';
import 'package:bayti/features/inspections/domain/inspection.dart';
import 'package:bayti/features/inspections/domain/inspection_export.dart';
import 'package:bayti/features/inspections/presentation/inspection_export_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/inspection_fake.dart';
import '../../support/pump.dart';

class _Repository implements InspectionExportRepository {
  final keys = <String>[];
  final selections = <List<String>>[];
  final notes = <bool>[], media = <bool>[];
  bool fail = false;
  @override
  Future<InspectionExportReceipt> request(
    String homeId,
    String reportId,
    int revision, {
    required List<String> items,
    required bool notes,
    required bool media,
    required String key,
  }) async {
    keys.add(key);
    selections.add(items);
    this.notes.add(notes);
    this.media.add(media);
    if (fail) throw const AppFailure(FailureCode.unavailable);
    return InspectionExportReceipt(id: 'export', expiresAt: DateTime(2030));
  }

  @override
  Future<Uint8List> download(String homeId, String exportId) async =>
      Uint8List.fromList([123, 125]);
}

class _Saver implements InspectionExportSaver {
  int saves = 0;
  @override
  bool get supported => true;
  @override
  Future<bool> save(Future<Uint8List> Function() download) async {
    await download();
    saves++;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final channel = AndroidInspectionExportSaver.channel;
  final calls = <String>[];
  Object? destination = 'ticket';
  bool writeOk = true;
  setUp(() {
    destination = 'ticket';
    writeOk = true;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'chooseJson') return destination;
          if (call.method == 'writeJson') {
            expect(call.arguments['target'], 'ticket');
            return writeOk;
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );
  test('chooses destination before re-authorizing and writing', () async {
    expect(
      await AndroidInspectionExportSaver().save(() async {
        calls.add('download');
        return Uint8List.fromList([123, 125]);
      }),
      isTrue,
    );
    expect(calls, ['chooseJson', 'download', 'writeJson']);
  });
  test('cancelled picker never downloads', () async {
    destination = null;
    expect(
      await AndroidInspectionExportSaver().save(() async {
        fail('must not download');
      }),
      isFalse,
    );
    expect(calls, ['chooseJson']);
  });
  test('revoked download discards target without writing', () async {
    await expectLater(
      AndroidInspectionExportSaver().save(() async {
        throw const AppFailure(FailureCode.denied);
      }),
      throwsA(isA<AppFailure>()),
    );
    expect(calls, ['chooseJson', 'discard']);
  });
  test('unconfirmed write is not reported as success', () async {
    writeOk = false;
    await expectLater(
      AndroidInspectionExportSaver().save(
        () async => Uint8List.fromList([123, 125]),
      ),
      throwsA(isA<AppFailure>()),
    );
    expect(calls, ['chooseJson', 'writeJson', 'discard']);
  });
  testWidgets(
    'retry retains identity; notes and manifest default off; changed selection gets new identity',
    (tester) async {
      final repo = _Repository()..fail = true;
      final saver = _Saver();
      await pumpScreen(
        tester,
        InspectionExportPage(
          homeId: 'home',
          report: fakeReport('report', state: InspectionState.finalized),
          repository: repo,
          saver: saver,
        ),
      );
      final prepare = find.text('تجهيز النسخة المختارة');
      await tester.ensureVisible(prepare);
      await tester.tap(prepare);
      await tester.pumpAndSettle();
      repo.fail = false;
      await tester.tap(prepare);
      await tester.pumpAndSettle();
      expect(repo.keys[0], repo.keys[1]);
      expect(repo.notes, everyElement(isFalse));
      expect(repo.media, everyElement(isFalse));
      final save = find.text('اختيار مكان الحفظ');
      await tester.scrollUntilVisible(save, 200);
      expect(
        tester
            .widget<OutlinedButton>(
              find.ancestor(of: save, matching: find.byType(OutlinedButton)),
            )
            .onPressed,
        isNull,
      );
      final consent = find.byType(CheckboxListTile).last;
      await tester.ensureVisible(consent);
      await tester.tap(consent);
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(saver.saves, 1);
      await tester.scrollUntilVisible(
        find.text('تضمين الملاحظات المكتوبة'),
        -200,
      );
      await tester.tap(find.text('تضمين الملاحظات المكتوبة'));
      await tester.pumpAndSettle();
      expect(find.text('اختيار مكان الحفظ'), findsNothing);
      await tester.ensureVisible(prepare);
      await tester.tap(prepare);
      await tester.pumpAndSettle();
      expect(repo.keys.last, isNot(repo.keys.first));
      expect(repo.notes.last, isTrue);
    },
  );
}
