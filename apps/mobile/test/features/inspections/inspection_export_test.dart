import 'dart:convert';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/inspections/data/android_inspection_export_saver.dart';
import 'package:bayti/features/inspections/domain/inspection.dart';
import 'package:bayti/features/inspections/domain/inspection_export.dart';
import 'package:bayti/features/inspections/presentation/inspection_export_page.dart';
import 'package:bayti/l10n/inspection_export_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/inspection_fake.dart';
import '../../support/pump.dart';

final _json = Uint8List.fromList(utf8.encode('{"schema":"x"}'));
final _pdf = Uint8List.fromList(ascii.encode('%PDF-1.7 test'));

class _Repository implements InspectionExportRepository {
  final keys = <String>[];
  final selections = <List<String>>[];
  final notes = <bool>[], media = <bool>[];
  int downloads = 0;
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
  Future<Uint8List> download(String homeId, String exportId) async {
    downloads++;
    return _json;
  }
}

class _Saver implements InspectionExportSaver {
  final formats = <InspectionExportFormat>[];
  final written = <Uint8List>[];
  int get saves => written.length;
  @override
  bool get supported => true;
  @override
  Future<bool> save(
    Future<Uint8List> Function() download, {
    required InspectionExportFormat format,
  }) async {
    formats.add(format);
    written.add(await download());
    return true;
  }
}

class _Renderer implements InspectionPdfRenderer {
  final inputs = <Uint8List>[];
  Object? failure;
  @override
  Future<Uint8List> render(Uint8List exportJson) async {
    inputs.add(exportJson);
    final pending = failure;
    if (pending != null) throw pending;
    return _pdf;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final channel = AndroidInspectionExportSaver.channel;
  final calls = <String>[];
  final requestedFormats = <Object?>[];
  Object? destination = 'ticket';
  bool writeOk = true;
  setUp(() {
    destination = 'ticket';
    writeOk = true;
    calls.clear();
    requestedFormats.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'choose') {
            requestedFormats.add(call.arguments['format']);
            return destination;
          }
          if (call.method == 'write') {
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

  group('Android saver', () {
    test('chooses destination before re-authorizing and writing', () async {
      expect(
        await AndroidInspectionExportSaver().save(() async {
          calls.add('download');
          return _json;
        }, format: InspectionExportFormat.json),
        isTrue,
      );
      expect(calls, ['choose', 'download', 'write']);
      expect(requestedFormats, ['json']);
    });

    test('a PDF export asks the picker for a PDF file', () async {
      expect(
        await AndroidInspectionExportSaver().save(
          () async => _pdf,
          format: InspectionExportFormat.pdf,
        ),
        isTrue,
      );
      expect(calls, ['choose', 'write']);
      expect(requestedFormats, ['pdf']);
    });

    test('bytes that are not the chosen format are never written', () async {
      await expectLater(
        AndroidInspectionExportSaver().save(
          () async => _json,
          format: InspectionExportFormat.pdf,
        ),
        throwsA(isA<AppFailure>()),
      );
      expect(calls, ['choose', 'discard']);

      calls.clear();
      await expectLater(
        AndroidInspectionExportSaver().save(
          () async => _pdf,
          format: InspectionExportFormat.json,
        ),
        throwsA(isA<AppFailure>()),
      );
      expect(calls, ['choose', 'discard']);
    });

    test('cancelled picker never downloads', () async {
      destination = null;
      expect(
        await AndroidInspectionExportSaver().save(() async {
          fail('must not download');
        }, format: InspectionExportFormat.pdf),
        isFalse,
      );
      expect(calls, ['choose']);
    });

    test('revoked download discards target without writing', () async {
      await expectLater(
        AndroidInspectionExportSaver().save(() async {
          throw const AppFailure(FailureCode.denied);
        }, format: InspectionExportFormat.json),
        throwsA(isA<AppFailure>()),
      );
      expect(calls, ['choose', 'discard']);
    });

    test('unconfirmed write is not reported as success', () async {
      writeOk = false;
      await expectLater(
        AndroidInspectionExportSaver().save(
          () async => _json,
          format: InspectionExportFormat.json,
        ),
        throwsA(isA<AppFailure>()),
      );
      expect(calls, ['choose', 'write', 'discard']);
    });
  });

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 200);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The format chips sit above the consent box, so a format is chosen before
  /// scrolling down to agree.
  Future<void> prepareAndAgree(WidgetTester tester, {Key? format}) async {
    await tapVisible(tester, find.text('تجهيز النسخة المختارة'));
    if (format != null) await tapVisible(tester, find.byKey(format));
    await tapVisible(tester, find.byKey(const Key('export-consent')));
  }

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
      final consent = find.byKey(const Key('export-consent'));
      await tester.ensureVisible(consent);
      await tester.tap(consent);
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(saver.saves, 1);
      expect(saver.formats, [
        InspectionExportFormat.json,
      ], reason: 'without a PDF renderer only JSON is offered');
      expect(find.byKey(const Key('export-format-pdf')), findsNothing);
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

  group('PDF', () {
    late _Repository repo;
    late _Saver saver;
    late _Renderer renderer;

    Future<void> show(WidgetTester tester, {double scale = 1}) {
      repo = _Repository();
      saver = _Saver();
      renderer = _Renderer();
      return pumpScreen(
        tester,
        InspectionExportPage(
          homeId: 'home',
          report: fakeReport('report', state: InspectionState.finalized),
          repository: repo,
          saver: saver,
          pdfRenderer: renderer,
        ),
        textScale: scale,
      );
    }

    testWidgets(
      'PDF is the default, drawn from the download re-authorized at save time',
      (tester) async {
        await show(tester);
        await prepareAndAgree(tester);
        expect(renderer.inputs, isEmpty, reason: 'nothing drawn before saving');

        await tapVisible(tester, find.text('اختيار مكان الحفظ'));

        expect(saver.formats, [InspectionExportFormat.pdf]);
        expect(repo.downloads, 1);
        expect(renderer.inputs.single, _json);
        expect(saver.written.single, _pdf);
        await tester.scrollUntilVisible(
          find.text(InspectionExportText.savedPdf),
          200,
        );
        expect(find.text(InspectionExportText.savedPdf), findsOneWidget);
      },
    );

    testWidgets('choosing JSON saves the snapshot without drawing a PDF', (
      tester,
    ) async {
      await show(tester);
      await prepareAndAgree(tester, format: const Key('export-format-json'));
      await tapVisible(tester, find.text('اختيار مكان الحفظ'));

      expect(saver.formats, [InspectionExportFormat.json]);
      expect(saver.written.single, _json);
      expect(renderer.inputs, isEmpty);
      await tester.scrollUntilVisible(
        find.text(InspectionExportText.savedJson),
        200,
      );
    });

    testWidgets('a report too large for one PDF says so and points to JSON', (
      tester,
    ) async {
      await show(tester);
      renderer.failure = const AppFailure(FailureCode.invalidInput);
      await prepareAndAgree(tester);
      await tapVisible(tester, find.text('اختيار مكان الحفظ'));

      await tester.scrollUntilVisible(
        find.text(InspectionExportText.tooLargeForPdf),
        200,
      );
      expect(find.text(InspectionExportText.tooLargeForPdf), findsOneWidget);
      expect(saver.written, isEmpty);
    });

    testWidgets('choosing a format and saving works at 200% text', (
      tester,
    ) async {
      await show(tester, scale: 2);
      await prepareAndAgree(tester, format: const Key('export-format-json'));
      await tapVisible(tester, find.text('اختيار مكان الحفظ'));

      expect(tester.takeException(), isNull);
      expect(saver.formats, [InspectionExportFormat.json]);
    });
  });
}
