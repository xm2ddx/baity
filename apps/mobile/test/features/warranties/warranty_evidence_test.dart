import 'package:bayti/core/failure.dart';
import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/warranties/domain/warranty.dart';
import 'package:bayti/features/warranties/presentation/warranty_evidence_controller.dart';
import 'package:bayti/features/warranties/presentation/warranty_evidence_page.dart';
import 'package:bayti/l10n/warranty_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/document_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';
import '../../support/warranty_fake.dart';

const _warranty = Warranty(
  id: 'warranty-1',
  revision: 4,
  draft: WarrantyDraft(coverageScope: 'المحرك', term: WarrantyTerm.fixed),
);

Home _home(HomeRole role) =>
    Home(id: 'home-1', name: 'فيلا', role: role, revision: 1);

void main() {
  late FakeWarrantyRepository warranties;
  late FakeDocumentRepository documents;

  WarrantyEvidenceController controllerFor(HomeRole role) =>
      WarrantyEvidenceController(
        repository: warranties,
        documents: documents,
        home: _home(role),
        warranty: _warranty,
      );

  setUp(() {
    warranties = FakeWarrantyRepository();
    documents = FakeDocumentRepository();
  });

  group('controller', () {
    test('only cleared documents are offered as evidence', () async {
      documents.documents.addAll([
        fakeDocument('doc-1'),
        fakeDocument('doc-2', state: DocumentState.scanning),
        fakeDocument('doc-3', state: DocumentState.rejected),
      ]);
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);

      expect(await controller.load(), isTrue);
      expect(controller.candidates.map((document) => document.id), ['doc-1']);
      expect(controller.attached, isEmpty);
    });

    test('an attachment carries the revision the list knew', () async {
      documents.documents.add(fakeDocument('doc-1'));
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);
      await controller.load();

      expect(
        await controller.attach(
          controller.candidates.single,
          locator: ' صفحة 2 ',
        ),
        isTrue,
      );
      expect(warranties.attachments, ['doc-1']);
      expect(
        warranties.lastLocator,
        'صفحة 2',
        reason: 'the locator is trimmed, not dropped',
      );
      expect(controller.attached.single.documentId, 'doc-1');
      expect(controller.completed, isTrue);
    });

    test(
      'an empty locator is sent as absent rather than as an empty fact',
      () async {
        documents.documents.add(fakeDocument('doc-1'));
        final controller = controllerFor(HomeRole.owner);
        addTearDown(controller.dispose);
        await controller.load();

        await controller.attach(controller.candidates.single, locator: '   ');
        expect(warranties.lastLocator, isNull);
      },
    );

    test(
      'a second attach is refused because the held revision is stale',
      () async {
        documents.documents.addAll([
          fakeDocument('doc-1'),
          fakeDocument('doc-2'),
        ]);
        final controller = controllerFor(HomeRole.owner);
        addTearDown(controller.dispose);
        await controller.load();
        await controller.attach(controller.candidates.first);

        expect(await controller.attach(fakeDocument('doc-2')), isFalse);
        expect(warranties.attachments, ['doc-1']);
        expect(controller.error, isNotNull);
      },
    );

    test('an unscanned document never reaches the server', () async {
      final scanning = fakeDocument('doc-1', state: DocumentState.quarantined);
      documents.documents.add(scanning);
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);
      await controller.load();

      expect(await controller.attach(scanning), isFalse);
      expect(warranties.attachments, isEmpty);
    });

    test('an oversized locator is refused locally', () async {
      documents.documents.add(fakeDocument('doc-1'));
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);
      await controller.load();

      expect(
        await controller.attach(
          controller.candidates.single,
          locator: 'x' * 201,
        ),
        isFalse,
      );
      expect(warranties.attachments, isEmpty);
    });

    test('a viewer may not attach', () async {
      documents.documents.add(fakeDocument('doc-1'));
      final controller = controllerFor(HomeRole.viewer);
      addTearDown(controller.dispose);
      await controller.load();

      expect(controller.canAttach, isFalse);
      expect(await controller.attach(fakeDocument('doc-1')), isFalse);
      expect(warranties.attachments, isEmpty);
    });

    test('a retry after an uncertain result reuses the same key', () async {
      documents.documents.add(fakeDocument('doc-1'));
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);
      await controller.load();

      warranties.attachFailure = const AppFailure(FailureCode.unavailable);
      expect(await controller.attach(fakeDocument('doc-1')), isFalse);
      warranties.attachFailure = null;
      expect(await controller.attach(fakeDocument('doc-1')), isTrue);
      expect(warranties.attachKeys, hasLength(2));
      expect(
        warranties.attachKeys.first,
        warranties.attachKeys.last,
        reason: 'the same payload must not create a second attachment',
      );
      expect(warranties.attachments, hasLength(1));
    });

    test('a failed read reports guidance, not a provider error', () async {
      warranties.evidenceFailure = const AppFailure(FailureCode.unavailable);
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);

      expect(await controller.load(), isFalse);
      expect(controller.error, isNotNull);
      expect(controller.error, isNot(contains('AppFailure')));
    });
  });

  group('screen', () {
    Future<void> pumpEvidence(
      WidgetTester tester,
      HomeRole role, {
      double scale = 1,
    }) => pumpScreen(
      tester,
      WarrantyEvidencePage(
        scope: testScope(
          home: _home(role),
          warranties: warranties,
          documents: documents,
        ),
        warranty: _warranty,
      ),
      textScale: scale,
    );

    testWidgets('the two limits are stated before the user acts', (
      tester,
    ) async {
      await pumpEvidence(tester, HomeRole.owner);
      expect(find.text(WarrantyText.evidenceNotVerification), findsWidgets);
      expect(find.text(WarrantyText.evidenceInvalidation), findsOneWidget);
      expect(find.text(WarrantyText.evidenceEmpty), findsOneWidget);
    });

    testWidgets('a viewer is offered no attach control', (tester) async {
      await pumpEvidence(tester, HomeRole.viewer);
      expect(find.byKey(const Key('warranty-evidence-attach')), findsNothing);
    });

    testWidgets('with nothing ready the dialog explains why', (tester) async {
      documents.documents.add(
        fakeDocument('doc-1', state: DocumentState.scanning),
      );
      await pumpEvidence(tester, HomeRole.owner);
      await tester.tap(find.byKey(const Key('warranty-evidence-attach')));
      await tester.pumpAndSettle();
      expect(find.text(WarrantyText.evidenceNoCandidates), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('evidence-attach-submit')),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('attaching closes the screen so the list can reload', (
      tester,
    ) async {
      documents.documents.add(fakeDocument('doc-1'));
      await pumpEvidence(tester, HomeRole.owner);
      await tester.tap(find.byKey(const Key('warranty-evidence-attach')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('evidence-locator-field')),
        'صفحة 3',
      );
      await tester.tap(find.byKey(const Key('evidence-attach-submit')));
      await tester.pumpAndSettle();

      expect(warranties.attachments, ['doc-1']);
      expect(warranties.lastLocator, 'صفحة 3');
      expect(
        find.byType(WarrantyEvidencePage),
        findsNothing,
        reason: 'the screen popped',
      );
    });

    testWidgets('attached evidence shows its title and locator', (
      tester,
    ) async {
      warranties.evidenceRows['warranty-1'] = const [
        WarrantyEvidence(
          documentId: 'doc-1',
          title: 'فاتورة الشراء',
          locator: 'صفحة 2',
        ),
      ];
      await pumpEvidence(tester, HomeRole.owner);
      expect(find.text('فاتورة الشراء'), findsOneWidget);
      expect(find.text('صفحة 2'), findsOneWidget);
      expect(find.text(WarrantyText.evidenceEmpty), findsNothing);
    });

    testWidgets('large text survives the screen', (tester) async {
      warranties.evidenceRows['warranty-1'] = const [
        WarrantyEvidence(documentId: 'doc-1', title: 'فاتورة الشراء'),
      ];
      await pumpEvidence(tester, HomeRole.owner, scale: 2);
      expect(tester.takeException(), isNull);
    });
  });
}
