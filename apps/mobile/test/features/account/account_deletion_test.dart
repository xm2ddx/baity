import 'package:bayti/core/failure.dart';
import 'package:bayti/features/account/domain/account.dart';
import 'package:bayti/features/account/presentation/account_controllers.dart';
import 'package:bayti/features/account/presentation/account_deletion_page.dart';
import 'package:bayti/l10n/account_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/account_fake.dart';
import '../../support/pump.dart';

void main() {
  late FakeAccountRepository repository;

  setUp(() => repository = FakeAccountRepository());

  group('controller', () {
    test('a shared home blocks the request before any code is sent', () async {
      repository.plan = const AccountDeletionPlan(
        blockedHomes: [PlannedHome(id: 'h', name: 'منزل مشترك')],
        deletedHomes: [],
      );
      final controller = AccountDeletionController(repository);
      await controller.loadPlan();

      expect(await controller.sendCode(), isFalse);
      expect(repository.calls, ['plan']);
    });

    test(
      'the code is checked, verified, then the deletion is scheduled',
      () async {
        final controller = AccountDeletionController(repository);
        await controller.loadPlan();
        expect(await controller.sendCode(), isTrue);

        expect(await controller.confirm('12ab'), isFalse);
        expect(
          controller.error,
          failureMessage(const AppFailure(FailureCode.invalidInput)),
        );

        expect(await controller.confirm(' 482913 '), isTrue);
        expect(repository.calls, [
          'plan',
          'begin',
          'code:challenge-1',
          'verify:challenge-1:482913',
          'delete:challenge-1',
        ]);
        expect(controller.scheduledFor, repository.due);
      },
    );

    test('a refused code schedules nothing', () async {
      final controller = AccountDeletionController(repository);
      await controller.loadPlan();
      await controller.sendCode();
      repository.failure = const AppFailure(FailureCode.denied);

      expect(await controller.confirm('482913'), isFalse);
      expect(repository.calls.where((c) => c.startsWith('delete')), isEmpty);
      expect(controller.scheduledFor, isNull);
    });
  });

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await scrollTo(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('deletion screen', () {
    testWidgets('a shared home is named and nothing can be requested', (
      tester,
    ) async {
      repository.plan = const AccountDeletionPlan(
        blockedHomes: [PlannedHome(id: 'h', name: 'منزل مشترك')],
        deletedHomes: [PlannedHome(id: 's', name: 'منزلي وحدي')],
      );
      await pumpScreen(
        tester,
        AccountDeletionPage(repository: repository, onScheduled: () async {}),
      );

      await scrollTo(tester, find.byKey(const Key('account-blocked-homes')));
      expect(find.text('• منزل مشترك'), findsOneWidget);
      expect(find.byKey(const Key('account-send-code')), findsNothing);
      expect(find.byKey(const Key('account-understand')), findsNothing);
    });

    testWidgets(
      'consent, code and confirmation schedule the deletion and sign out, at 200% text',
      (tester) async {
        var signedOut = 0;
        await pumpScreen(
          tester,
          AccountDeletionPage(
            repository: repository,
            onScheduled: () async => signedOut++,
          ),
          textScale: 2,
        );
        // At 200% the list of homes sits below the intro and the consequences.
        await scrollTo(tester, find.byKey(const Key('account-deleted-homes')));
        expect(find.text('• فيلا الرياض'), findsOneWidget);

        final send = find.byKey(const Key('account-send-code'));
        await scrollTo(tester, send);
        expect(
          tester.widget<FilledButton>(send).onPressed,
          isNull,
          reason: 'nothing is sent before the user confirms they understand',
        );

        await tapVisible(tester, find.byKey(const Key('account-understand')));
        await tapVisible(tester, send);
        await scrollTo(tester, find.byKey(const Key('account-code-field')));
        await tester.enterText(
          find.byKey(const Key('account-code-field')),
          '482913',
        );
        await tapVisible(
          tester,
          find.byKey(const Key('account-confirm-deletion')),
        );

        expect(repository.calls.last, 'delete:challenge-1');
        expect(signedOut, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('after sign-in', () {
    testWidgets('a scheduled account sees the date and can cancel', (
      tester,
    ) async {
      repository.current = AccountStatus(
        state: AccountState.deleting,
        deletionDueAt: DateTime.utc(2026, 10, 13, 12),
      );
      await pumpScreen(
        tester,
        AccountGate(
          account: repository,
          onSignOut: () async {},
          child: const Text('HOMES'),
        ),
      );

      expect(find.text('HOMES'), findsNothing);
      // The date is written in the Arabic locale's own digits, as elsewhere in
      // the app, so the sentence around it is what is checked.
      expect(find.textContaining('سيُحذف حسابك نهائيًا في'), findsOneWidget);
      await tester.tap(find.byKey(const Key('account-cancel-deletion')));
      await tester.pumpAndSettle();

      expect(repository.calls, contains('cancel'));
      expect(find.text('HOMES'), findsOneWidget);
    });

    testWidgets(
      'an active account, or a failed check, opens the app as usual',
      (tester) async {
        await pumpScreen(
          tester,
          AccountGate(
            account: repository,
            onSignOut: () async {},
            child: const Text('HOMES'),
          ),
        );
        expect(find.text('HOMES'), findsOneWidget);

        repository.statusFailure = const AppFailure(FailureCode.unavailable);
        await pumpScreen(
          tester,
          AccountGate(
            key: const ValueKey('second'),
            account: repository,
            onSignOut: () async {},
            child: const Text('HOMES'),
          ),
        );
        expect(find.text('HOMES'), findsOneWidget);
        expect(find.text(AccountText.pendingTitle), findsNothing);
      },
    );
  });
}
