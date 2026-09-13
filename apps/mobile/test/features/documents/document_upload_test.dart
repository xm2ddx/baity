import 'package:bayti/core/failure.dart';
import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/documents/domain/document_file.dart';
import 'package:bayti/features/documents/domain/document_picker.dart';
import 'package:bayti/features/documents/presentation/document_upload_controller.dart';
import 'package:bayti/features/documents/presentation/document_upload_page.dart';
import 'package:bayti/features/documents/presentation/documents_page.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/l10n/document_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/document_fake.dart';
import '../../support/document_picker_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

void main() {
  late FakeDocumentRepository documents;
  late FakeDocumentPicker picker;

  setUp(() {
    documents = FakeDocumentRepository()..intake = true;
    picker = FakeDocumentPicker();
  });

  DocumentUploadController controllerFor(HomeRole role) =>
      DocumentUploadController(
        repository: documents,
        picker: picker,
        home: Home(id: 'home-1', name: 'فيلا الرياض', role: role, revision: 1),
      );

  group('controller', () {
    test('a cancelled pick changes nothing', () async {
      final controller = controllerFor(HomeRole.owner);
      await controller.choose(PickSource.gallery);
      expect(controller.file, isNull);
      expect(controller.problem, isNull);
      expect(controller.error, isNull);
    });

    test('the photo sent is the cleared one, not the original', () async {
      final controller = controllerFor(HomeRole.member);
      picker.next = ChosenFile(name: 'فاتورة.jpg', bytes: jpegWithMetadata());
      await controller.choose(PickSource.camera);

      expect(
        await controller.upload(
          title: 'فاتورة',
          kind: DocumentKind.invoice,
          consent: true,
        ),
        isTrue,
      );
      final request = documents.uploadRequests.single;
      final sent = documents.uploadedContent.single.bytes;
      expect(containsAscii(sent, 'GPSLatitude'), isFalse);
      expect(
        request.bytes,
        sent.length,
        reason: 'the reservation declares the cleared size',
      );
      expect(request.mime, 'image/jpeg');
      expect(controller.uploaded, isTrue);
    });

    test('nothing is sent without consent, or by a viewer', () async {
      final owner = controllerFor(HomeRole.owner);
      picker.next = ChosenFile(name: 'دليل.pdf', bytes: pdfBytes());
      await owner.choose(PickSource.files);
      expect(
        await owner.upload(
          title: 'دليل',
          kind: DocumentKind.manual,
          consent: false,
        ),
        isFalse,
      );
      expect(owner.error, DocumentText.consentRequired);

      final viewer = controllerFor(HomeRole.viewer);
      await viewer.choose(PickSource.files);
      expect(
        await viewer.upload(
          title: 'دليل',
          kind: DocumentKind.manual,
          consent: true,
        ),
        isFalse,
      );
      expect(documents.uploadRequests, isEmpty);
    });

    test(
      'an unsupported or oversized file is named and cannot be uploaded',
      () async {
        final controller = controllerFor(HomeRole.owner);
        picker.next = ChosenFile(
          name: 'notes.txt',
          bytes: pdfBytes().sublist(1),
        );
        await controller.choose(PickSource.files);
        expect(controller.problem, DocumentProblem.unsupportedType);
        expect(controller.file, isNull);

        picker.failure = const DocumentTooLargeException();
        await controller.choose(PickSource.files);
        expect(controller.problem, DocumentProblem.tooLarge);
        expect(
          await controller.upload(
            title: 'x',
            kind: DocumentKind.other,
            consent: true,
          ),
          isFalse,
        );
        expect(documents.uploadRequests, isEmpty);
      },
    );

    test(
      'a reservation that failed uncertainly is retried with the same key',
      () async {
        final controller = controllerFor(HomeRole.owner);
        picker.next = ChosenFile(name: 'ضمان.png', bytes: pngWithMetadata());
        await controller.choose(PickSource.gallery);
        documents.requestFailures = 1;

        expect(
          await controller.upload(
            title: 'ضمان',
            kind: DocumentKind.warranty,
            consent: true,
          ),
          isFalse,
        );
        expect(
          await controller.upload(
            title: 'ضمان',
            kind: DocumentKind.warranty,
            consent: true,
          ),
          isTrue,
        );
        expect(documents.uploadRequests, hasLength(2));
        expect(
          documents.uploadRequests[0].key,
          documents.uploadRequests[1].key,
        );
      },
    );

    test(
      'once the bytes were refused, the next attempt reserves afresh',
      () async {
        final controller = controllerFor(HomeRole.owner);
        picker.next = ChosenFile(name: 'ضمان.pdf', bytes: pdfBytes());
        await controller.choose(PickSource.files);
        documents.uploadFailure = const AppFailure(FailureCode.denied);

        expect(
          await controller.upload(
            title: 'ضمان',
            kind: DocumentKind.warranty,
            consent: true,
          ),
          isFalse,
        );
        expect(controller.outcomeUnknown, isFalse);
        expect(
          await controller.upload(
            title: 'ضمان',
            kind: DocumentKind.warranty,
            consent: true,
          ),
          isTrue,
        );
        expect(
          documents.uploadRequests[1].key,
          isNot(documents.uploadRequests[0].key),
        );
      },
    );

    test(
      'a dropped connection is reported as unknown, not as a failure',
      () async {
        final controller = controllerFor(HomeRole.owner);
        picker.next = ChosenFile(name: 'فاتورة.pdf', bytes: pdfBytes());
        await controller.choose(PickSource.files);
        documents.uploadFailure = const UploadOutcomeUnknown();

        expect(
          await controller.upload(
            title: 'فاتورة',
            kind: DocumentKind.invoice,
            consent: true,
          ),
          isFalse,
        );
        expect(controller.outcomeUnknown, isTrue);
        expect(controller.error, DocumentText.uploadOutcomeUnknown);
        expect(controller.uploaded, isFalse);
      },
    );

    test(
      'a picker that fails says so without losing the chosen file',
      () async {
        final controller = controllerFor(HomeRole.owner);
        picker.next = ChosenFile(name: 'دليل.pdf', bytes: pdfBytes());
        await controller.choose(PickSource.files);
        picker.failure = Exception('camera permission denied');
        await controller.choose(PickSource.camera);
        expect(controller.error, DocumentText.pickFailed);
        expect(controller.file, isNotNull);
      },
    );
  });

  group('screens', () {
    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    // Separate tests: pumping the same screen twice in one test reuses its
    // state, so the second half would silently check the first half's page.
    testWidgets('a viewer is not offered an upload even with intake on', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        DocumentsPage(
          scope: testScope(role: HomeRole.viewer, documents: documents),
        ),
      );
      expect(find.text(DocumentText.uploadHint), findsOneWidget);
      expect(find.byKey(const Key('documents-add')), findsNothing);
    });

    testWidgets('nobody is offered an upload while intake is switched off', (
      tester,
    ) async {
      documents.intake = false;
      await pumpScreen(
        tester,
        DocumentsPage(scope: testScope(documents: documents)),
      );
      expect(find.text(DocumentText.intakeDisabledTitle), findsOneWidget);
      expect(find.byKey(const Key('documents-add')), findsNothing);
    });

    testWidgets('an owner with intake switched on is offered an upload', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        DocumentsPage(scope: testScope(documents: documents)),
      );
      expect(find.byKey(const Key('documents-add')), findsOneWidget);
    });

    testWidgets('uploading a photo returns to the list with it being scanned', (
      tester,
    ) async {
      picker.next = ChosenFile(
        name: 'فاتورة المكيف.jpg',
        bytes: jpegWithMetadata(),
      );
      await pumpScreen(
        tester,
        DocumentsPage(
          scope: testScope(documents: documents, documentPicker: picker),
        ),
      );
      await tapVisible(tester, find.byKey(const Key('documents-add')));
      await tapVisible(tester, find.byKey(const Key('upload-pick-gallery')));

      expect(
        find.textContaining(DocumentText.imageMetadataCleared),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('upload-title')))
            .controller!
            .text,
        'فاتورة المكيف',
      );

      await tapVisible(tester, find.byKey(const Key('upload-submit')));
      expect(find.text(DocumentText.consentRequired), findsOneWidget);
      expect(documents.uploadRequests, isEmpty);

      await tapVisible(tester, find.byKey(const Key('upload-consent')));
      await tapVisible(tester, find.byKey(const Key('upload-submit')));

      expect(find.byType(DocumentUploadPage), findsNothing);
      expect(find.text(DocumentText.uploadedScanning), findsOneWidget);
      expect(find.text('فاتورة المكيف'), findsOneWidget);
      expect(documents.uploadRequests.single.title, 'فاتورة المكيف');
    });

    testWidgets(
      'an unknown outcome keeps the user from uploading a second copy',
      (tester) async {
        picker.next = ChosenFile(name: 'دليل.pdf', bytes: pdfBytes());
        documents.uploadFailure = const UploadOutcomeUnknown();
        await pumpScreen(
          tester,
          DocumentUploadPage(
            scope: testScope(documents: documents, documentPicker: picker),
          ),
        );
        await tapVisible(tester, find.byKey(const Key('upload-pick-file')));
        expect(find.textContaining(DocumentText.pdfAsIs), findsOneWidget);
        await tapVisible(tester, find.byKey(const Key('upload-consent')));
        await tapVisible(tester, find.byKey(const Key('upload-submit')));

        expect(find.text(DocumentText.uploadOutcomeUnknown), findsOneWidget);
        // Bring the action slot on screen first: an absent button proves
        // nothing if that part of the list was never built.
        final back = find.byKey(const Key('upload-back'));
        await tester.scrollUntilVisible(
          back,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(back, findsOneWidget);
        expect(find.byKey(const Key('upload-submit')), findsNothing);
      },
    );

    testWidgets('a file that is not accepted is explained in words', (
      tester,
    ) async {
      picker.next = ChosenFile(name: 'page.html', bytes: pdfBytes().sublist(2));
      await pumpScreen(
        tester,
        DocumentUploadPage(
          scope: testScope(documents: documents, documentPicker: picker),
        ),
      );
      await tapVisible(tester, find.byKey(const Key('upload-pick-file')));
      expect(find.text(DocumentText.problemUnsupported), findsOneWidget);
      expect(find.byKey(const Key('upload-submit')), findsNothing);
    });

    testWidgets('the upload screen survives the largest font setting', (
      tester,
    ) async {
      picker.next = ChosenFile(
        name: 'فاتورة طويلة جدًا للمكيف المركزي.png',
        bytes: pngWithMetadata(),
      );
      await pumpScreen(
        tester,
        DocumentUploadPage(
          scope: testScope(documents: documents, documentPicker: picker),
        ),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await tapVisible(tester, find.byKey(const Key('upload-pick-gallery')));
      await tester.scrollUntilVisible(
        find.byKey(const Key('upload-submit')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
