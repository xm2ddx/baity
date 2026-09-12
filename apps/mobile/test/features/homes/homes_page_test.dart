import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/presentation/homes_page.dart';
import 'package:bayti/l10n/app_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/warranty_fake.dart';
import '../../support/pump.dart';

void main() {
  late FakeHomeRepository repository;
  late FakeAssetRepository assetRepository;

  setUp(() {
    repository = FakeHomeRepository();
    assetRepository = FakeAssetRepository();
  });

  Future<void> pumpHomes(WidgetTester tester, {double textScale = 1}) =>
      pumpScreen(
        tester,
        HomesPage(
          repository: repository,
          assetRepository: assetRepository,
          warrantyRepository: FakeWarrantyRepository(),
          onSignOut: () async {},
        ),
        textScale: textScale,
      );

  testWidgets('an account with no home sees guidance, not an empty screen', (
    tester,
  ) async {
    await pumpHomes(tester);
    expect(find.text(AppText.homesEmptyTitle), findsOneWidget);
    expect(find.byKey(const Key('homes-add')), findsOneWidget);
  });

  testWidgets('lists homes with the role the server granted', (tester) async {
    repository.homes.addAll(const [
      Home(
        id: 'home-1',
        name: 'فيلا الرياض',
        role: HomeRole.owner,
        revision: 1,
        tenure: 'owner',
      ),
      Home(id: 'home-2', name: 'شقة جدة', role: HomeRole.viewer, revision: 1),
    ]);
    await pumpHomes(tester);
    expect(find.text('فيلا الرياض'), findsOneWidget);
    expect(find.text('شقة جدة'), findsOneWidget);
    expect(find.textContaining(AppText.roleViewer), findsOneWidget);
  });

  testWidgets('rename is offered to an owner and withheld from a viewer', (
    tester,
  ) async {
    repository.homes.addAll(const [
      Home(
        id: 'home-1',
        name: 'فيلا الرياض',
        role: HomeRole.owner,
        revision: 1,
      ),
      Home(id: 'home-2', name: 'شقة جدة', role: HomeRole.viewer, revision: 1),
    ]);
    await pumpHomes(tester);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
  });

  testWidgets('creating a home sends one command and shows the result', (
    tester,
  ) async {
    await pumpHomes(tester);
    await tester.tap(find.byKey(const Key('homes-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('home-name-field')),
      'فيلا الرياض',
    );
    await tester.tap(find.byKey(const Key('home-create-submit')));
    await tester.pumpAndSettle();
    expect(repository.createKeys, hasLength(1));
    expect(find.text('فيلا الرياض'), findsOneWidget);
  });

  testWidgets('a failed load offers a retry instead of a blank list', (
    tester,
  ) async {
    repository.failuresRemaining = 1;
    await pumpHomes(tester);
    expect(find.text(AppText.retry), findsOneWidget);
    repository.homes.add(
      const Home(
        id: 'home-1',
        name: 'منزلي',
        role: HomeRole.owner,
        revision: 1,
      ),
    );
    await tester.tap(find.text(AppText.retry));
    await tester.pumpAndSettle();
    expect(find.text('منزلي'), findsOneWidget);
  });

  testWidgets('the list survives a large font setting', (tester) async {
    repository.homes.add(
      const Home(
        id: 'home-1',
        name: 'فيلا الرياض',
        role: HomeRole.owner,
        revision: 1,
      ),
    );
    await pumpHomes(tester, textScale: 2);
    expect(tester.takeException(), isNull);
  });
}
