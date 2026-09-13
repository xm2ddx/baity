import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/emergency.dart';

class SupabaseEmergencyRepository implements EmergencyRepository {
  SupabaseEmergencyRepository(this.client);

  final SupabaseClient client;

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '40001' => FailureCode.conflict,
        '22023' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      // Includes a payload of an unexpected shape: failing visibly beats
      // rendering half of an emergency record as if it were all of it.
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  @override
  Future<EmergencySnapshot?> read(String homeId) => _guard(() async {
    final data = await client.rpc(
      'get_home_emergency',
      params: {'p_home': homeId},
    );
    if (data == null) return null;
    final map = data as Map<String, dynamic>;
    final information = map['information'];
    return EmergencySnapshot(
      information: information == null
          ? null
          : _information(information as Map<String, dynamic>),
      contacts: [
        for (final row in map['contacts'] as List)
          _contact(row as Map<String, dynamic>),
      ],
      canManageContacts: map['can_manage_contacts'] as bool,
    );
  });

  EmergencyInformation _information(
    Map<String, dynamic> row,
  ) => EmergencyInformation(
    mainBreakerLocation: row['main_breaker_location'] as String?,
    waterShutoffLocation: row['water_shutoff_location'] as String?,
    extinguisherLocations: [
      for (final item in row['extinguisher_locations'] as List) item as String,
    ],
    smokeAlarmLocations: [
      for (final item in row['smoke_alarm_locations'] as List) item as String,
    ],
    instructions: row['instructions'] as String?,
    insuranceDocumentId: row['insurance_document_id'] as String?,
    insuranceDocumentRestricted: row['insurance_document_restricted'] as bool,
    revision: row['revision'] as int,
    updatedAt: DateTime.parse(row['updated_at'] as String),
  );

  EmergencyContact _contact(Map<String, dynamic> row) => EmergencyContact(
    id: row['id'] as String,
    name: row['name'] as String,
    phone: row['phone'] as String,
    kind: EmergencyContactKind.fromCode(row['kind']),
    sortOrder: row['sort_order'] as int,
    revision: row['revision'] as int,
  );

  @override
  Future<int> saveInformation(
    String homeId,
    EmergencyDraft draft, {
    required int revision,
  }) => _guard(() async {
    final result = await client.rpc(
      'save_emergency_information',
      params: {
        'p_home': homeId,
        'p_main_breaker': draft.mainBreakerLocation,
        'p_water_shutoff': draft.waterShutoffLocation,
        'p_extinguishers': draft.extinguisherLocations,
        'p_smoke_alarms': draft.smokeAlarmLocations,
        'p_instructions': draft.instructions,
        'p_insurance_document': draft.insuranceDocumentId,
        'p_revision': revision,
      },
    );
    return result as int;
  });

  @override
  Future<String> saveContact(
    String homeId, {
    required String name,
    required String phone,
    required EmergencyContactKind kind,
    required int sortOrder,
    EmergencyContact? existing,
    String? key,
  }) => _guard(() async {
    if (existing == null && key == null) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    final result = await client.rpc(
      'save_emergency_contact',
      params: {
        'p_home': homeId,
        'p_contact': existing?.id,
        'p_name': name,
        'p_phone': phone,
        'p_kind': kind.code,
        'p_sort_order': sortOrder,
        // An edit is guarded by its revision; only an addition carries a key.
        'p_revision': existing?.revision,
        'p_key': existing == null ? key : null,
      },
    );
    return result as String;
  });

  @override
  Future<void> deleteContact(String homeId, EmergencyContact contact) =>
      _guard(() async {
        await client.rpc(
          'delete_emergency_contact',
          params: {
            'p_home': homeId,
            'p_contact': contact.id,
            'p_revision': contact.revision,
          },
        );
      });
}
