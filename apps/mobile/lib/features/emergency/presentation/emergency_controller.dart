import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../../l10n/emergency_text.dart';
import '../../homes/domain/home.dart';
import '../domain/emergency.dart';
import '../domain/emergency_offline.dart';

/// The emergency record for one home.
///
/// Every command reloads the record from the server afterwards, so the screen
/// shows what is stored rather than what the app assumes it stored. When the
/// server cannot be reached, an offline copy the user chose to keep is shown
/// instead — only within its lease, never for editing, and never after the
/// server has said this user has no access.
class EmergencyController extends ChangeNotifier {
  EmergencyController({
    required this.repository,
    required this.home,
    this.offline,
    DateTime Function()? wallClock,
  }) : _wallClock = wallClock ?? DateTime.now;

  final EmergencyRepository repository;
  final Home home;
  final EmergencyOfflineServices? offline;
  final DateTime Function() _wallClock;

  EmergencySnapshot? snapshot;
  bool busy = false;
  bool loaded = false;

  /// The server returned nothing for this user: not "no record", but no access.
  bool denied = false;
  String? error;
  bool _disposed = false;
  Object? _lastFailure;
  final _contactKey = IdempotencyKey();

  /// The screen shows the copy saved on this phone, not the server's record.
  bool showingOfflineCopy = false;

  /// When the copy on screen was saved, for display.
  DateTime? offlineSavedAt;

  /// A copy exists but cannot be shown, and why.
  OfflineLeaseState? offlineLock;

  /// The user chose to keep a copy of this home on this phone.
  bool offlineEnabled = false;

  /// This platform offers a boot-bound clock, so a lease can be kept at all.
  bool offlineSupported = false;

  bool get canEditInformation =>
      loaded && !denied && !showingOfflineCopy && home.role != HomeRole.viewer;

  /// Members may correct an existing contact.
  bool get canEditContacts => canEditInformation;

  /// Adding and removing contacts is the server's call, and the role must agree.
  bool get canManageContacts =>
      canEditInformation &&
      (snapshot?.canManageContacts ?? false) &&
      (home.role == HomeRole.owner || home.role == HomeRole.admin);

  /// The offline choice is offered only with fresh server data in hand.
  bool get canChangeOfflineCopy =>
      offline != null &&
      offlineSupported &&
      loaded &&
      !denied &&
      !showingOfflineCopy &&
      snapshot != null &&
      !busy;

  Future<bool> load() async {
    final fromServer = await _run(() async {});
    if (!fromServer && _lastFailure != null && !_disposed) {
      await _fallBackToOfflineCopy();
      if (!_disposed) notifyListeners();
    }
    return fromServer;
  }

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

  /// Saves a copy of the record as the server returns it right now, so the
  /// lease starts from a real confirmation, not from whatever was on screen.
  Future<bool> enableOffline() async {
    final services = offline;
    final userId = services?.currentUserId();
    if (!canChangeOfflineCopy || services == null || userId == null) {
      return false;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      final now = await services.clock.now();
      if (now == null) {
        offlineSupported = false;
        error = EmergencyText.offlineUnsupported;
        return false;
      }
      final fresh = await repository.read(home.id);
      snapshot = fresh;
      denied = fresh == null;
      if (fresh == null) return false;
      await services.store.write(_copyOf(userId, fresh, now));
      offlineEnabled = true;
      return true;
    } on AppFailure catch (failure) {
      error = failureMessage(failure);
      return false;
    } catch (_) {
      error = EmergencyText.offlineSaveFailed;
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> disableOffline() async {
    final services = offline;
    final userId = services?.currentUserId();
    if (services == null || userId == null || busy) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await services.store.delete(userId, home.id);
      offlineEnabled = false;
      return true;
    } catch (_) {
      error = EmergencyText.offlineRemoveFailed;
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  EmergencyOfflineCopy _copyOf(
    String userId,
    EmergencySnapshot record,
    BootClock now,
  ) => EmergencyOfflineCopy(
    userId: userId,
    homeId: home.id,
    snapshot: record,
    savedAt: _wallClock(),
    bootCount: now.bootCount,
    verifiedElapsed: now.elapsed,
  );

  /// After every successful server read: an opted-in copy is refreshed with a
  /// new lease, and a server that says "no access" removes it.
  Future<void> _afterServerRead(EmergencySnapshot? result) async {
    final services = offline;
    final userId = services?.currentUserId();
    if (services == null || userId == null) return;
    try {
      final now = await services.clock.now();
      offlineSupported = now != null;
      final existing = await services.store.read(userId, home.id);
      if (existing == null) {
        offlineEnabled = false;
        return;
      }
      if (result == null || now == null) {
        await services.store.delete(userId, home.id);
        offlineEnabled = false;
        return;
      }
      await services.store.write(_copyOf(userId, result, now));
      offlineEnabled = true;
    } catch (_) {
      // Local storage failing never hides the server's answer.
    }
  }

  /// Only when nothing from the server is on screen, and only for a network
  /// failure: a refusal is an answer, and the copy is removed instead.
  Future<void> _fallBackToOfflineCopy() async {
    final services = offline;
    final userId = services?.currentUserId();
    if (services == null || userId == null || loaded) return;
    try {
      final existing = await services.store.read(userId, home.id);
      if (existing == null) return;
      final failure = _lastFailure;
      if (failure is AppFailure && failure.code == FailureCode.denied) {
        await services.store.delete(userId, home.id);
        offlineEnabled = false;
        return;
      }
      offlineEnabled = true;
      final state = evaluateOfflineLease(existing, await services.clock.now());
      if (state != OfflineLeaseState.valid) {
        offlineLock = state;
        return;
      }
      snapshot = existing.snapshot;
      denied = false;
      loaded = true;
      showingOfflineCopy = true;
      offlineSavedAt = existing.savedAt;
      offlineLock = null;
      error = null;
    } catch (_) {
      // An unreadable local copy leaves the network error on screen.
    }
  }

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
    _lastFailure = null;
    notifyListeners();
    try {
      await command();
      final result = await repository.read(home.id);
      snapshot = result;
      denied = result == null;
      // Only a successful read marks the record as loaded: a failure must never
      // render as "nothing recorded yet".
      loaded = true;
      showingOfflineCopy = false;
      offlineSavedAt = null;
      offlineLock = null;
      await _afterServerRead(result);
      return true;
    } catch (failure) {
      _lastFailure = failure;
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
