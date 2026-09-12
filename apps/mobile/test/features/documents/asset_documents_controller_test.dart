import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/documents/presentation/asset_documents_controller.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/document_fake.dart';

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
const _asset = 'asset-1';

void main() {
  late FakeDocumentRepository repository;

  AssetDocumentsController controllerFor(Home home) => AssetDocumentsController(
    repository: repository,
    home: home,
    assetId: _asset,
  );

  setUp(() => repository = FakeDocumentRepository());

  test(
    'an asset with no link lists nothing and offers the ready documents',
    () async {
      repository.documents.addAll([
        fakeDocument('doc-1'),
        fakeDocument('doc-2', state: DocumentState.scanning),
      ]);
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      expect(await controller.load(), isTrue);
      expect(controller.linked, isEmpty);
      expect(controller.candidates.map((document) => document.id), ['doc-1']);
    },
  );

  test('attaching moves the document out of the candidates', () async {
    repository.documents.addAll([fakeDocument('doc-1'), fakeDocument('doc-2')]);
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();

    expect(await controller.link(controller.candidates.first), isTrue);
    expect(controller.linked.map((document) => document.id), ['doc-1']);
    expect(controller.candidates.map((document) => document.id), ['doc-2']);
  });

  test(
    'a document still being scanned is refused before the command',
    () async {
      final scanning = fakeDocument('doc-1', state: DocumentState.quarantined);
      repository.documents.add(scanning);
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      await controller.load();

      expect(await controller.link(scanning), isFalse);
      expect(repository.linksByAsset[_asset] ?? const <String>{}, isEmpty);
      expect(controller.error, isNotNull);
    },
  );

  test('a member may attach but not detach', () async {
    repository.documents.add(fakeDocument('doc-1'));
    final controller = controllerFor(_memberHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.canLink, isTrue);
    expect(controller.canUnlink, isFalse);

    expect(await controller.link(controller.candidates.single), isTrue);
    expect(await controller.unlink(controller.linked.single), isFalse);
    expect(
      controller.linked,
      hasLength(1),
      reason: 'the server keeps the link',
    );
    expect(controller.error, isNotNull);
  });

  test('an owner detaches and the listing follows the server', () async {
    repository.documents.add(fakeDocument('doc-1'));
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    await controller.link(controller.candidates.single);

    expect(await controller.unlink(controller.linked.single), isTrue);
    expect(controller.linked, isEmpty);
    expect(controller.candidates.map((document) => document.id), ['doc-1']);
  });

  /// Attaching a document to a shared asset must not reveal it: the linked list
  /// is filtered by what the caller may read, exactly as the server filters it.
  test('a link to a document the caller cannot read stays invisible', () async {
    repository.documents.add(fakeDocument('doc-1'));
    repository.linksByAsset[_asset] = {'doc-1'};
    repository.unreadable.add('doc-1');
    final controller = controllerFor(_memberHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.linked, isEmpty);
    expect(controller.candidates, isEmpty);
  });

  test('a failed load reports guidance and leaves both lists empty', () async {
    repository.failuresRemaining = 1;
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    expect(await controller.load(), isFalse);
    expect(controller.error, isNotNull);
    expect(controller.linked, isEmpty);
    expect(controller.candidates, isEmpty);
  });
}
