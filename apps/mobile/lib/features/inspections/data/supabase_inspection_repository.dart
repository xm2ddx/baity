import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../../documents/domain/document.dart';
import '../domain/inspection.dart';

class SupabaseInspectionRepository implements InspectionRepository {
  SupabaseInspectionRepository(this.client);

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
      // Includes a payload of an unexpected shape: a half-read report must not
      // be shown as if it were the whole record.
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  static DateTime? _optionalDate(Object? value) =>
      value == null ? null : DateTime.parse(value as String);

  @override
  Future<List<InspectionSummary>?> list(String homeId) => _guard(() async {
    final data = await client.rpc(
      'list_inspection_reports',
      params: {'p_home': homeId},
    );
    if (data == null) return null;
    return [
      for (final row in data as List) _summary(row as Map<String, dynamic>),
    ];
  });

  InspectionSummary _summary(Map<String, dynamic> row) => InspectionSummary(
    id: row['id'] as String,
    kind: InspectionKind.fromCode(row['kind']),
    state: InspectionState.fromCode(row['state']),
    createdAt: DateTime.parse(row['created_at'] as String),
    finalizedAt: _optionalDate(row['server_finalized_at']),
    correctsReportId: row['corrects_report_id'] as String?,
    createdByMe: row['created_by_me'] as bool,
    items: row['items'] as int,
    notInspected: row['not_inspected'] as int,
    damaged: row['damaged'] as int,
  );

  @override
  Future<InspectionReport?> read(String homeId, String reportId) =>
      _guard(() async {
        final data = await client.rpc(
          'get_inspection_report',
          params: {'p_home': homeId, 'p_report': reportId},
        );
        if (data == null) return null;
        final row = data as Map<String, dynamic>;
        return InspectionReport(
          id: row['id'] as String,
          kind: InspectionKind.fromCode(row['kind']),
          state: InspectionState.fromCode(row['state']),
          createdAt: DateTime.parse(row['created_at'] as String),
          finalizedAt: _optionalDate(row['server_finalized_at']),
          createdByMe: row['created_by_me'] as bool,
          correctsReportId: row['corrects_report_id'] as String?,
          comparedReportId: row['compared_report_id'] as String?,
          electricityKwh: row['electricity_reading_kwh'] as String?,
          waterM3: row['water_reading_m3'] as String?,
          keysCount: row['keys_count'] as int?,
          remotesCount: row['remotes_count'] as int?,
          notes: row['notes'] as String?,
          revision: row['revision'] as int,
          expectedMediaCount: row['expected_media_count'] as int? ?? 0,
          canEdit: row['can_edit'] as bool,
          canCorrect: row['can_correct'] as bool,
          items: [
            for (final item in row['items'] as List)
              _item(item as Map<String, dynamic>),
          ],
        );
      });

  InspectionItem _item(Map<String, dynamic> row) => InspectionItem(
    id: row['id'] as String,
    roomId: row['room_id'] as String?,
    roomName: row['room_name'] as String,
    assetId: row['asset_id'] as String?,
    assetName: row['asset_name'] as String?,
    condition: ItemCondition.fromCode(row['condition']),
    notes: row['notes'] as String?,
    revision: row['revision'] as int,
    media: [
      for (final media in row['media'] as List? ?? const [])
        _media(media as Map<String, dynamic>),
    ],
  );

  InspectionMedia _media(Map<String, dynamic> row) => InspectionMedia(
    id: row['id'] as String,
    documentId: row['document_id'] as String,
    title: row['title'] as String?,
    state: DocumentState.fromCode(row['state']),
    readable: row['readable'] as bool,
    receivedAt: DateTime.parse(row['server_received_at'] as String),
  );

  @override
  Future<String> start(
    String homeId, {
    required InspectionKind kind,
    required String key,
    String? comparedReportId,
  }) => _guard(() async {
    if (kind == InspectionKind.unknown) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    final result = await client.rpc(
      'start_inspection',
      params: {
        'p_home': homeId,
        'p_kind': kind.code,
        'p_compared_report': comparedReportId,
        'p_key': key,
      },
    );
    return result as String;
  });

  @override
  Future<int> updateDetails(
    String homeId,
    InspectionReport report,
    ReportDetailsDraft draft,
  ) => _guard(() async {
    final result = await client.rpc(
      'update_inspection_report',
      params: {
        'p_home': homeId,
        'p_report': report.id,
        'p_electricity': draft.electricityKwh,
        'p_water': draft.waterM3,
        'p_keys': draft.keysCount,
        'p_remotes': draft.remotesCount,
        'p_notes': draft.notes,
        'p_revision': report.revision,
      },
    );
    return result as int;
  });

  @override
  Future<String> addItem(
    String homeId,
    String reportId, {
    required String roomId,
    required String key,
    String? assetId,
  }) => _guard(() async {
    final result = await client.rpc(
      'add_inspection_item',
      params: {
        'p_home': homeId,
        'p_report': reportId,
        'p_room': roomId,
        'p_asset': assetId,
        'p_key': key,
      },
    );
    return result as String;
  });

  @override
  Future<int> updateItem(
    String homeId,
    String reportId,
    InspectionItem item, {
    required ItemCondition condition,
    String? notes,
  }) => _guard(() async {
    if (condition == ItemCondition.unknown) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    final result = await client.rpc(
      'update_inspection_item',
      params: {
        'p_home': homeId,
        'p_report': reportId,
        'p_item': item.id,
        'p_condition': condition.code,
        'p_notes': notes,
        'p_revision': item.revision,
      },
    );
    return result as int;
  });

  @override
  Future<String> attachMedia(
    String homeId,
    String reportId, {
    required String itemId,
    required String documentId,
    required String clientMediaId,
  }) => _guard(() async {
    final result = await client.rpc(
      'attach_inspection_media',
      params: {
        'p_home': homeId,
        'p_report': reportId,
        'p_item': itemId,
        'p_document': documentId,
        'p_client_media': clientMediaId,
      },
    );
    return result as String;
  });

  @override
  Future<void> removeMedia(
    String homeId,
    String reportId,
    InspectionMedia media,
  ) => _guard(() async {
    await client.rpc(
      'remove_inspection_media',
      params: {'p_home': homeId, 'p_report': reportId, 'p_media': media.id},
    );
  });

  @override
  Future<DateTime> finalize(String homeId, InspectionReport report) =>
      _guard(() async {
        final result = await client.rpc(
          'finalize_inspection',
          params: {
            'p_home': homeId,
            'p_report': report.id,
            'p_revision': report.revision,
          },
        );
        return DateTime.parse(result as String);
      });

  @override
  Future<String> startCorrection(
    String homeId,
    String reportId, {
    required String key,
  }) => _guard(() async {
    final result = await client.rpc(
      'start_inspection_correction',
      params: {'p_home': homeId, 'p_report': reportId, 'p_key': key},
    );
    return result as String;
  });

  @override
  Future<void> deleteDraft(String homeId, InspectionReport report) =>
      _guard(() async {
        await client.rpc(
          'delete_inspection_draft',
          params: {
            'p_home': homeId,
            'p_report': report.id,
            'p_revision': report.revision,
          },
        );
      });
}
