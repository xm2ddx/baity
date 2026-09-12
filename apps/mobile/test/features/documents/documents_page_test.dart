import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/documents/presentation/asset_documents_page.dart';
import 'package:bayti/features/documents/presentation/documents_page.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/l10n/document_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/document_fake.dart';
import '../../support/scope.dart';
import '../../support/pump.dart';

const _ownedHome = Home(
  id: 'home-1',
  name: 'فيلا',
  role: HomeRole.owner,
  revision: 1,
);
const _memberHome = Home(
  id: 'home-1',
  name: 'فيلا',
  role: HomeRole.member,
  revision: 1,
);

void main() {
  late FakeDocumentRepository repository;

  setUp(() => repository = FakeDocumentRepository());

  Future<void> pumpDocuments(
    WidgetTester tester,
    Home home, {
    double textScale = 1,
  }) => pumpScreen(
    tester,
    DocumentsPage(
      scope: testScope(home: home, documents: repository),
    ),
    textScale: textScale,
  );

  Future<void> pumpAssetDocuments(WidgetTester tester, Home home) => pumpScreen(
    tester,
    AssetDocumentsPage(
      scope: testScope(home: home, documents: repository),
      assetId: 'asset-1',
      assetName: 'مكيف الصالة',
    ),
  );

  testWidgets('a disabled intake says so instead of showing an add button', (
    tester,
  ) async {
    await pumpDocuments(tester, _ownedHome);
    expect(find.text(DocumentText.intakeDisabledTitle), findsOneWidget);
    expect(find.text(DocumentText.intakeDisabledBody), findsOneWidget);
    expect(find.text(DocumentText.emptyTitle), findsOneWidget);
  });

  testWidgets(
    'an enabled intake still explains that capture is not in the app yet',
    (tester) async {
      repository.intake = true;
      await pumpDocuments(tester, _ownedHome);
      expect(find.text(DocumentText.captureUnavailable), findsOneWidget);
      expect(find.text(DocumentText.intakeDisabledTitle), findsNothing);
    },
  );

  testWidgets('documents render with kind, state and size', (tester) async {
    repository.documents.add(fakeDocument('doc-1', title: 'مستند المكيف'));
    repository.documents.add(
      fakeDocument(
        'doc-2',
        title: 'ملف ثانٍ',
        state: DocumentState.quarantined,
      ),
    );
    await pumpDocuments(tester, _ownedHome);
    expect(find.text('مستند المكيف'), findsOneWidget);
    expect(find.textContaining(DocumentText.kindInvoice), findsNWidgets(2));
    expect(find.textContaining(DocumentText.stateScanning), findsOneWidget);
    expect(find.textContaining('كيلوبايت'), findsNWidgets(2));
    // Content is never offered from the list.
    expect(find.text(DocumentText.contentUnavailable), findsOneWidget);
  });

  testWidgets('a member sees no delete control', (tester) async {
    repository.documents.add(fakeDocument('doc-1'));
    await pumpDocuments(tester, _memberHome);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
  });

  testWidgets('an owner deletes only after confirming', (tester) async {
    repository.documents.add(fakeDocument('doc-1'));
    await pumpDocuments(tester, _ownedHome);
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text(DocumentText.deleteWarning), findsOneWidget);

    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(repository.deleted, isEmpty, reason: 'cancelling must not delete');

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(repository.deleted, ['doc-1']);
  });

  testWidgets('an asset with no documents explains the empty state', (
    tester,
  ) async {
    await pumpAssetDocuments(tester, _ownedHome);
    expect(find.text(DocumentText.assetEmptyBody), findsOneWidget);
    expect(find.byKey(const Key('asset-documents-link')), findsOneWidget);
  });

  testWidgets('attaching picks from readable ready documents', (tester) async {
    repository.documents.addAll([
      fakeDocument('doc-1', title: 'إيصال المكيف'),
      fakeDocument(
        'doc-2',
        title: 'ملف غير مفحوص',
        state: DocumentState.scanning,
      ),
    ]);
    await pumpAssetDocuments(tester, _ownedHome);
    await tester.tap(find.byKey(const Key('asset-documents-link')));
    await tester.pumpAndSettle();
    expect(
      find.text('ملف غير مفحوص'),
      findsNothing,
      reason: 'an unscanned file is not offered',
    );

    await tester.tap(find.text('إيصال المكيف'));
    await tester.pumpAndSettle();
    expect(repository.linksByAsset['asset-1'], {'doc-1'});
    expect(find.text('إيصال المكيف'), findsOneWidget);
  });

  testWidgets('with nothing to attach the dialog says why', (tester) async {
    repository.documents.add(
      fakeDocument('doc-1', state: DocumentState.rejected),
    );
    await pumpAssetDocuments(tester, _ownedHome);
    await tester.tap(find.byKey(const Key('asset-documents-link')));
    await tester.pumpAndSettle();
    expect(find.text(DocumentText.noLinkCandidates), findsOneWidget);
  });

  testWidgets('both screens survive a large font setting', (tester) async {
    repository.documents.add(fakeDocument('doc-1'));
    await pumpDocuments(tester, _ownedHome, textScale: 2);
    expect(tester.takeException(), isNull);
  });
}
