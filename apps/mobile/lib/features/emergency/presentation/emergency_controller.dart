import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../homes/domain/home.dart';
import '../domain/emergency.dart';

/// The emergency record for one home.
///
/// Every command reloads the record from the server afterwards, so the screen
/// shows what is stored rather than what the app assumes it stored.
class EmergencyController extends ChangeNotifier {
  EmergencyController({required this.repository, required this.home});

  final EmergencyRepository repository;
  final Home home;

  EmergencySnapshot? snapshot;
  bool busy = false;
  bool loaded = false;

  /// The server returned nothing for this user: not "no record", but no access.
  bool denied = false;
  String? error;
  bool _disposed = false;
  final _contactKey = IdempotencyKey();

  bool get canEditInformation =>
      loaded && !denied && home.role != HomeRole.viewer;

  /// Members may correct an existing contact.
  bool get canEditContacts => canEditInformation;

  /// Adding and removing contacts is the server's call, and the role must agree.
  bool get canManageContacts =>
      canEditInformation &&
      (snapshot?.canManageContacts ?? false) &&
      (home.role == HomeRole.owner || home.role == HomeRole.admin);

  Future<bool> load() => _run(() async {});

  Future<bool> saveInformation(EmergencyDraft draft) => _run(() async {
    if (!loaded) throw const AppFailure(FailureCode.unavailable);
    if (!canEditInformation) throw const AppFailure(FailureCode.denied);
    if (!_valid(draft)) throw const AppFailure(FailureCode.invalidInput);
    await repository.saveInformation(
      home.id,
      draft,
      revision: snapshot?.information?.revision ?? 0,
    );
  });

  Future<bool> saveContact({
    required String name,
    required String phone,
    required EmergencyContactKind kind,
    required int sortOrder,
    EmergencyContact? existing,
  }) => _run(() async {
    if (!loaded) throw const AppFailure(FailureCode.unavailable);
    if (existing == null ? !canManageContacts : !canEditContacts) {
      throw const AppFailure(FailureCode.denied);
    }
    final cleanName = name.trim();
    final cleanPhone = normalizePhone(phone);
    if (cleanName.isEmpty ||
        cleanName.runes.length > 80 ||
        cleanPhone == null ||
        kind == EmergencyContactKind.unknown ||
        sortOrder < 0 ||
        sortOrder > 99) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    // The key follows the normalised request, so retyping the same number with
    // different spacing is still the same request and cannot add it twice.
    final key = existing == null
        ? _contactKey.forPayload(
            jsonEncode([home.id, cleanName, cleanPhone, kind.code, sortOrder]),
          )
        : null;
    await repository.saveContact(
      home.id,
      name: cleanName,
      phone: cleanPhone,
      kind: kind,
      sortOrder: sortOrder,
      existing: existing,
      key: key,
    );
    if (existing == null) _contactKey.completed();
  });

  Future<bool> deleteContact(EmergencyContact contact) => _run(() async {
    if (!canManageContacts) throw const AppFailure(FailureCode.denied);
    await repository.deleteContact(home.id, contact);
  });

  static bool _valid(EmergencyDraft draft) {
    bool short(String? value, int max) =>
        value == null || value.runes.length <= max;
    bool locations(List<String> items, int max) =>
        parseLocations(items.join('\n'), max: max)?.length == items.length;
    return short(draft.mainBreakerLocation, 300) &&
        short(draft.waterShutoffLocation, 300) &&
        short(draft.instructions, 2000) &&
        locations(draft.extinguisherLocations, maxExtinguisherLocations) &&
        locations(draft.smokeAlarmLocations, maxSmokeAlarmLocations);
  }

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      final result = await repository.read(home.id);
      snapshot = result;
      denied = result == null;
      // Only a successful read marks the record as loaded: a failure must never
      // render as "nothing recorded yet".
      loaded = true;
      return true;
    } catch (failure) {
      error = failureMessage(failure);
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
