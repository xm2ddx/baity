import 'package:bayti/core/failure.dart';
import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/documents/domain/document_file.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/inspections/domain/inspection.dart';
import 'package:bayti/features/inspections/presentation/inspection_controllers.dart';
import 'package:bayti/features/inspections/presentation/inspection_report_page.dart';
import 'package:bayti/l10n/document_text.dart';
import 'package:bayti/l10n/inspection_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/document_fake.dart';
import '../../support/document_picker_fake.dart';
import '../../support/inspection_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

void main() {
  late FakeInspectionRepository inspections;
  late FakeDocumentRepository documents;
  late FakeDocumentPicker picker;

  setUp(() {
    inspections = FakeInspectionRepository();
    documents = FakeDocumentRepository()..intake = true;
    picker = FakeDocumentPicker();
  });

  InspectionReportController controllerFor(String id) =>
      InspectionReportController(
        repository: inspections,
        home: Home(
          id: 'home-1',
          name: 'فيلا الرياض',
          role: HomeRole.owner,
          revision: 1,
        ),
        reportId: id,
      );

  group('controller', () {
    test(
      'a retried attach reuses its client id, so a photo is attached once',
      () async {
        inspections.reports['r1'] = fakeReport('r1');
        final controller = controllerFor('r1');
        await controller.load();
        inspections.failuresRemaining = 1;

        final item = controller.report!.items.single;
        expect(await controller.attachPhoto(item, 'doc-9'), isFalse);
        expect(await controller.attachPhoto(item, 'doc-9'), isTrue);

        expect(inspections.attachRequests, hasLength(2));
        expect(
          inspections.attachRequests[0].clientMediaId,
          inspections.attachRequests[1].clientMediaId,
        );
        expect(controller.report!.items.single.media, hasLength(1));
      },
    );

    test('a report with photos still being scanned does not close', () async {
      inspections.reports['r1'] = fakeReport(
        'r1',
        items: [
          fakeItem(
            'i1',
            media: [
              fakeMedia('m1'),
              fakeMedia('m2', state: DocumentState.scanning),
              fakeMedia('m3', state: DocumentState.quarantined),
            ],
          ),
        ],
      );
      final controller = controllerFor('r1');
      await controller.load();

      expect(await controller.finalize(), isFalse);
      expect(controller.error, InspectionText.photosPending(2, 3));
      expect(
        inspections.finalized,
        isEmpty,
        reason: 'nothing is sent while photos wait',
      );
    });

    test(
      'a rejected photo must be removed before the report can close',
      () async {
        inspections.reports['r1'] = fakeReport(
          'r1',
          items: [
            fakeItem(
              'i1',
              media: [
                fakeMedia('m1'),
                fakeMedia('m2', state: DocumentState.rejected),
              ],
            ),
          ],
        );
        final controller = controllerFor('r1');
        await controller.load();

        expect(await controller.finalize(), isFalse);
        expect(controller.error, InspectionText.photosUnusable(1));

        final rejected = controller.report!.items.single.media.last;
        expect(await controller.removePhoto(rejected), isTrue);
        expect(await controller.finalize(), isTrue);
        expect(controller.report!.state, InspectionState.finalized);
      },
    );

    test(
      'a finalized report refuses photo changes before anything is sent',
      () async {
        inspections.reports['r1'] = fakeReport(
          'r1',
          state: InspectionState.finalized,
          finalizedAt: DateTime.utc(2026, 9, 13, 9),
          items: [
            fakeItem('i1', media: [fakeMedia('m1')]),
          ],
        );
        final controller = controllerFor('r1');
        await controller.load();
        final item = controller.report!.items.single;

        expect(await controller.attachPhoto(item, 'doc-9'), isFalse);
        expect(await controller.removePhoto(item.media.single), isFalse);
        expect(inspections.attachRequests, isEmpty);
        expect(inspections.removedMedia, isEmpty);
      },
    );
  });

  group('screens', () {
    Future<void> pumpReport(
      WidgetTester tester,
      String id, {
      double scale = 1,
    }) => pumpScreen(
      tester,
      InspectionReportPage(
        scope: testScope(
          inspections: inspections,
          documents: documents,
          documentPicker: picker,
        ),
        reportId: id,
      ),
      textScale: scale,
    );

    Future<void> scrollTo(WidgetTester tester, Finder finder) =>
        tester.scrollUntilVisible(
          finder,
          200,
          scrollable: find.byType(Scrollable).first,
        );

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'photos are listed under their room with their state in words',
      (tester) async {
        inspections.reports['r1'] = fakeReport(
          'r1',
          items: [
            fakeItem(
              'i1',
              media: [
                fakeMedia('m1'),
                fakeMedia('m2', state: DocumentState.scanning),
                fakeMedia('m3', state: DocumentState.rejected),
                fakeMedia('m4', readable: false),
              ],
            ),
          ],
        );
        await pumpReport(tester, 'r1');
        await scrollTo(tester, find.byKey(const Key('inspection-photo-m4')));
        expect(find.text(InspectionText.photoReady), findsWidgets);
        expect(find.text(InspectionText.photoScanning), findsOneWidget);
        expect(find.text(InspectionText.photoRejected), findsOneWidget);
        expect(find.text(InspectionText.photoRestricted), findsOneWidget);
      },
    );

    testWidgets(
      'a finalized report shows its photos with nothing to add or remove',
      (tester) async {
        inspections.reports['r1'] = fakeReport(
          'r1',
          state: InspectionState.finalized,
          finalizedAt: DateTime.utc(2026, 9, 13, 9),
          items: [
            fakeItem('i1', media: [fakeMedia('m1')]),
          ],
        );
        await pumpReport(tester, 'r1');
        final photo = find.byKey(const Key('inspection-photo-m1'));
        await scrollTo(tester, photo);
        expect(photo, findsOneWidget);
        expect(
          find.byKey(const Key('inspection-remove-photo-m1')),
          findsNothing,
        );
        expect(find.byKey(const Key('inspection-add-photo-i1')), findsNothing);
      },
    );

    testWidgets(
      'adding a photo uploads it cleared, then attaches it to the room',
      (tester) async {
        inspections.reports['r1'] = fakeReport('r1', items: [fakeItem('i1')]);
        picker.next = ChosenFile(
          name: 'IMG_0001.jpg',
          bytes: jpegWithMetadata(),
        );
        await pumpReport(tester, 'r1');

        final add = find.byKey(const Key('inspection-add-photo-i1'));
        await scrollTo(tester, add);
        await tapVisible(tester, add);
        await tester.tap(find.byKey(const Key('inspection-photo-gallery')));
        await tester.pumpAndSettle();
        expect(find.text(DocumentText.imageMetadataCleared), findsOneWidget);

        await tester.tap(find.byKey(const Key('inspection-photo-consent')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('inspection-photo-submit')));
        await tester.pumpAndSettle();

        final request = documents.uploadRequests.single;
        expect(request.kind, DocumentKind.inspectionReport);
        expect(request.title, 'الصالة — ${InspectionText.photoTitleSuffix}');
        expect(
          containsAscii(documents.uploadedContent.single.bytes, 'GPSLatitude'),
          isFalse,
        );
        expect(inspections.attachRequests.single.documentId, 'doc-intent-1');
        expect(find.byKey(const Key('inspection-photo-submit')), findsNothing);
        await scrollTo(tester, find.text(InspectionText.photoScanning));
        expect(find.text(InspectionText.photoScanning), findsOneWidget);
      },
    );

    testWidgets(
      'a failed attach retries the attach only, never a second upload',
      (tester) async {
        inspections.reports['r1'] = fakeReport('r1', items: [fakeItem('i1')]);
        picker.next = ChosenFile(
          name: 'IMG_0002.png',
          bytes: pngWithMetadata(),
        );
        await pumpReport(tester, 'r1');

        final add = find.byKey(const Key('inspection-add-photo-i1'));
        await scrollTo(tester, add);
        await tapVisible(tester, add);
        await tester.tap(find.byKey(const Key('inspection-photo-gallery')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('inspection-photo-consent')));
        await tester.pumpAndSettle();

        inspections.failuresRemaining = 1;
        inspections.failure = const AppFailure(FailureCode.unavailable);
        await tester.tap(find.byKey(const Key('inspection-photo-submit')));
        await tester.pumpAndSettle();

        expect(
          find.text(InspectionText.photoUploadedNotAttached),
          findsOneWidget,
        );
        expect(find.text(InspectionText.retryAttach), findsOneWidget);

        await tester.tap(find.byKey(const Key('inspection-photo-submit')));
        await tester.pumpAndSettle();

        expect(documents.uploadRequests, hasLength(1), reason: 'uploaded once');
        expect(documents.uploadedContent, hasLength(1));
        expect(inspections.attachRequests, hasLength(2));
        expect(find.byKey(const Key('inspection-photo-submit')), findsNothing);
      },
    );

    testWidgets(
      'trying to close with a photo still scanning says how many are confirmed',
      (tester) async {
        inspections.reports['r1'] = fakeReport(
          'r1',
          items: [
            fakeItem(
              'i1',
              media: [
                fakeMedia('m1'),
                fakeMedia('m2', state: DocumentState.scanning),
              ],
            ),
          ],
        );
        await pumpReport(tester, 'r1');
        final finalize = find.byKey(const Key('inspection-finalize'));
        await scrollTo(tester, finalize);
        await tapVisible(tester, finalize);
        await tester.tap(find.byKey(const Key('inspection-confirm-finalize')));
        await tester.pumpAndSettle();

        await scrollTo(tester, find.text(InspectionText.photosPending(1, 2)));
        expect(find.text(InspectionText.photosPending(1, 2)), findsOneWidget);
        expect(inspections.finalized, isEmpty);
      },
    );

    testWidgets('a report with photos survives the largest font setting', (
      tester,
    ) async {
      inspections.reports['r1'] = fakeReport(
        'r1',
        items: [
          fakeItem(
            'i1',
            media: [
              fakeMedia(
                'm1',
                title: 'غرفة نوم الضيوف — صورة معاينة للجدار الشمالي',
              ),
              fakeMedia('m2', state: DocumentState.rejected),
            ],
          ),
        ],
      );
      await pumpReport(tester, 'r1', scale: 2);
      expect(tester.takeException(), isNull);
      await scrollTo(tester, find.byKey(const Key('inspection-add-photo-i1')));
      expect(tester.takeException(), isNull);
    });
  });
}
