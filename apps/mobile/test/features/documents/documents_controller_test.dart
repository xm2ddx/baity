import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/documents/presentation/documents_controller.dart';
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
const _viewedHome = Home(
  id: 'home-1',
  name: 'فيلا',
  role: HomeRole.viewer,
  revision: 1,
);

void main() {
  late FakeDocumentRepository repository;

  DocumentsController controllerFor(Home home) =>
      DocumentsController(repository: repository, home: home);

  setUp(() => repository = FakeDocumentRepository());

  test(
    'intake disabled is loaded as its own fact, not as an empty list',
    () async {
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      expect(await controller.load(), isTrue);
      expect(controller.intakeEnabled, isFalse);
      expect(controller.documents, isEmpty);
      expect(controller.loaded, isTrue);
      expect(
        controller.error,
        isNull,
        reason: 'a disabled feature is not a failure',
      );
    },
  );

  test('a failed load never presents itself as an empty home', () async {
    repository.failuresRemaining = 1;
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    expect(await controller.load(), isFalse);
    expect(
      controller.loaded,
      isFalse,
      reason: 'an unloaded screen must not render an empty state',
    );
    expect(controller.error, isNotNull);
  });

  test('documents are listed with their states', () async {
    repository.intake = true;
    repository.documents.addAll([
      fakeDocument('doc-1'),
      fakeDocument('doc-2', state: DocumentState.quarantined),
      fakeDocument('doc-3', state: DocumentState.rejected),
    ]);
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.documents, hasLength(3));
    expect(controller.intakeEnabled, isTrue);
  });

  test('only a cleared document is offered for attaching', () async {
    repository.documents.addAll([
      fakeDocument('doc-1'),
      fakeDocument('doc-2', state: DocumentState.scanning),
      fakeDocument('doc-3', state: DocumentState.rejected),
      fakeDocument('doc-4', state: DocumentState.reserved),
    ]);
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.linkable.map((document) => document.id), ['doc-1']);
  });

  test(
    'a member may attach but not delete, and a viewer may do neither',
    () async {
      final member = controllerFor(_memberHome);
      addTearDown(member.dispose);
      expect(member.canLink, isTrue);
      expect(member.canDelete, isFalse);

      final viewer = controllerFor(_viewedHome);
      addTearDown(viewer.dispose);
      expect(viewer.canLink, isFalse);
      expect(viewer.canDelete, isFalse);
    },
  );

  test(
    'a member deletion is refused locally before a command is spent',
    () async {
      repository.documents.add(fakeDocument('doc-1'));
      final controller = controllerFor(_memberHome);
      addTearDown(controller.dispose);
      await controller.load();
      expect(await controller.delete(controller.documents.single), isFalse);
      expect(repository.deleted, isEmpty);
      expect(controller.error, isNotNull);
    },
  );

  test('an owner deletion reloads the list from the server', () async {
    repository.documents.addAll([fakeDocument('doc-1'), fakeDocument('doc-2')]);
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(await controller.delete(controller.documents.first), isTrue);
    expect(repository.deleted, ['doc-1']);
    expect(controller.documents.map((document) => document.id), ['doc-2']);
  });

  test('a rejected deletion keeps the row and explains why', () async {
    repository.documents.add(fakeDocument('doc-1'));
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    repository.failuresRemaining = 1;
    expect(await controller.delete(controller.documents.single), isFalse);
    expect(controller.documents, hasLength(1));
    expect(controller.error, isNotNull);
    expect(controller.error, isNot(contains('Exception')));
  });

  test('a document the server withholds is never listed', () async {
    repository.documents.addAll([fakeDocument('doc-1'), fakeDocument('doc-2')]);
    repository.unreadable.add('doc-2');
    final controller = controllerFor(_memberHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.documents.map((document) => document.id), ['doc-1']);
  });
}
