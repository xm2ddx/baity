import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/domain/home_repository.dart';
import 'package:bayti/features/homes/presentation/home_detail_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

const _ownedHome = Home(
  id: 'home-1',
  name: 'منزلي',
  role: HomeRole.owner,
  revision: 4,
);
const _viewedHome = Home(
  id: 'home-2',
  name: 'شقة',
  role: HomeRole.viewer,
  revision: 2,
);

void main() {
  late FakeHomeRepository repository;

  HomeDetailController controllerFor(Home home) =>
      HomeDetailController(repository: repository, home: home);

  setUp(() => repository = FakeHomeRepository());

  test('an owner loads the directory and the open invitations', () async {
    repository.memberRows.add(
      const HomeMember(
        userId: 'user-1',
        role: HomeRole.owner,
        displayName: 'مالك',
      ),
    );
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.members, hasLength(1));
    expect(repository.invitationsCalls, 1);
    expect(controller.loaded, isTrue);
  });

  test(
    'a viewer never asks for invitations, since the server would refuse',
    () async {
      final controller = controllerFor(_viewedHome);
      addTearDown(controller.dispose);
      await controller.load();
      expect(repository.invitationsCalls, 0);
      expect(controller.invitations, isEmpty);
    },
  );

  test('refuses a malformed invitation address', () async {
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    expect(await controller.invite('nope', HomeRole.member), isNull);
    expect(controller.error, isNotNull);
    expect(repository.invitationRows, isEmpty);
  });

  test('refuses to invite a second owner or an unknown role', () async {
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    expect(await controller.invite('new@example.test', HomeRole.owner), isNull);
    expect(
      await controller.invite('new@example.test', HomeRole.unknown),
      isNull,
    );
    expect(repository.invitationRows, isEmpty);
  });

  test(
    'a created invitation returns the token once and refreshes the list',
    () async {
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      final invitation = await controller.invite(
        ' New@Example.Test ',
        HomeRole.viewer,
      );
      expect(invitation, isNotNull);
      expect(invitation!.token, hasLength(64));
      expect(repository.invitationRows.single.invitedEmail, 'new@example.test');
      expect(controller.invitations, hasLength(1));
    },
  );

  test('revoking a member drops them from the directory', () async {
    repository.memberRows.addAll(const [
      HomeMember(userId: 'user-1', role: HomeRole.owner),
      HomeMember(userId: 'user-2', role: HomeRole.member),
    ]);
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    expect(await controller.revokeMember('user-2'), isTrue);
    expect(repository.revokedMembers, ['user-2']);
    expect(controller.members.map((member) => member.userId), ['user-1']);
  });

  test(
    'a reauth code with the wrong shape never reaches the verifier',
    () async {
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      expect(await controller.verifyReauthCode('challenge', '12'), isFalse);
      expect(repository.verifiedChallenges, isEmpty);
      expect(
        await controller.verifyReauthCode('challenge', ' 123456 '),
        isTrue,
      );
      expect(repository.verifiedChallenges, ['challenge']);
    },
  );

  test('delete and transfer carry the challenge the server opened', () async {
    repository.homes.add(_ownedHome);
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    final challenge = await controller.beginReauth(HomeReauthOperation.delete);
    expect(challenge, 'challenge-delete_home');
    expect(await controller.deleteHome(challenge!), isTrue);
    expect(repository.deletedHomeId, 'home-1');

    final transferChallenge = await controller.beginReauth(
      HomeReauthOperation.transfer,
      target: 'user-2',
    );
    expect(await controller.transfer('user-2', transferChallenge!), isTrue);
    expect(repository.transferredTo, 'user-2');
  });

  test(
    'a failed command surfaces guidance and keeps the previous data',
    () async {
      repository.memberRows.add(
        const HomeMember(userId: 'user-1', role: HomeRole.owner),
      );
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      await controller.load();
      repository.failuresRemaining = 1;
      expect(await controller.revokeMember('user-1'), isFalse);
      expect(controller.error, isNotNull);
      expect(controller.members, hasLength(1));
    },
  );
}
