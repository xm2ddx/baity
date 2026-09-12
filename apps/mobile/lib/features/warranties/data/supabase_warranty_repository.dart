import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/warranty.dart';
import '../domain/warranty_repository.dart';

class SupabaseWarrantyRepository implements WarrantyRepository {
  SupabaseWarrantyRepository(this.client);
  final SupabaseClient client;

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '40001' || '23503' || '23001' => FailureCode.conflict,
        '22023' ||
        '22007' ||
        '22008' ||
        '23514' ||
        '23502' ||
        '23505' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  @override
  Future<List<Warranty>> list(String homeId, String assetId) =>
      _guard(() async {
        final rows = await client.rpc(
          'list_asset_warranties',
          params: {'p_home': homeId, 'p_asset': assetId},
        ) as List;
        return List.unmodifiable(
          rows.cast<Map<String, dynamic>>().map(
            (row) => Warranty(
              id: row['id'] as String,
              revision: (row['revision'] as num).toInt(),
              verification: row['verified_status'] as String,
              draft: WarrantyDraft(
                coverageScope: row['coverage_scope'] as String,
                term: WarrantyTerm.fromCode(row['term_kind']),
                provider: row['provider'] as String? ?? '',
                startDate: row['start_date'] as String? ?? '',
                endDate: row['end_date'] as String? ?? '',
                notes: row['coverage_notes'] as String? ?? '',
                contact: row['claim_contact'] as String? ?? '',
                // A correction needs fresh user confirmation, never a pre-checked claim.
              ),
            ),
          ),
        );
      });

  @override
  Future<void> save(
    String homeId,
    String assetId,
    Map<String, Object?> fields,
    String key, {
    Warranty? existing,
  }) => _guard(() async {
    await client.rpc(
      'save_warranty',
      params: {
        'p_home': homeId,
        'p_asset': assetId,
        'p_warranty': existing?.id,
        'p_revision': existing?.revision,
        'p_fields': fields,
        'p_key': key,
      },
    );
  });

  @override
  Future<void> delete(String homeId, Warranty warranty, String key) =>
      _guard(() async {
        await client.rpc(
          'delete_warranty',
          params: {
            'p_home': homeId,
            'p_warranty': warranty.id,
            'p_revision': warranty.revision,
            'p_key': key,
          },
        );
      });

  @override
  Future<List<WarrantyEvidence>> evidence(String homeId, String warrantyId) =>
      _guard(() async {
        final rows = await client.rpc(
          'list_warranty_evidence',
          params: {'p_home': homeId, 'p_warranty': warrantyId},
        ) as List;
        return List.unmodifiable(
          rows.cast<Map<String, dynamic>>().map(
            (row) => WarrantyEvidence(
              documentId: row['document_id'] as String,
              title: row['title'] as String,
              locator: row['locator'] as String?,
            ),
          ),
        );
      });

  @override
  Future<void> attachEvidence(
    String homeId,
    Warranty warranty,
    String documentId,
    String? locator,
    String key,
  ) => _guard(() async {
    await client.rpc(
      'attach_warranty_evidence',
      params: {
        'p_home': homeId,
        'p_warranty': warranty.id,
        'p_document': documentId,
        'p_locator': locator,
        'p_revision': warranty.revision,
        'p_key': key,
      },
    );
  });
}
