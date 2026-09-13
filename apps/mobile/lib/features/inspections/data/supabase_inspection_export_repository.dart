import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/inspection_export.dart';

class SupabaseInspectionExportRepository implements InspectionExportRepository {
  SupabaseInspectionExportRepository(this.client);
  final SupabaseClient client;
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(const Duration(seconds: 20));
    } on PostgrestException catch (e) {
      throw AppFailure(switch (e.code) {
        '42501' => FailureCode.denied,
        '40001' => FailureCode.conflict,
        '22023' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  @override
  Future<InspectionExportReceipt> request(
    String homeId,
    String reportId,
    int revision, {
    required List<String> items,
    required bool notes,
    required bool media,
    required String key,
  }) => _guard(() async {
    final data = await client.rpc(
      'request_inspection_export',
      params: {
        'p_home': homeId,
        'p_report': reportId,
        'p_revision': revision,
        'p_items': items,
        'p_notes': notes,
        'p_media': media,
        'p_key': key,
      },
    ) as Map<String, dynamic>;
    if (data['format'] != 'json') {
      throw const AppFailure(FailureCode.unavailable);
    }
    return InspectionExportReceipt(
      id: data['id'] as String,
      expiresAt: DateTime.parse(data['expires_at'] as String),
    );
  });

  @override
  Future<Uint8List> download(
    String homeId,
    String exportId,
  ) => _guard(() async {
    final user = client.auth.currentUser?.id;
    if (user == null) throw const AppFailure(FailureCode.denied);
    final data = await client.rpc(
      'read_inspection_export',
      params: {'p_home': homeId, 'p_export': exportId},
    );
    if (client.auth.currentUser?.id != user) {
      throw const AppFailure(FailureCode.denied);
    }
    if (data is! Map ||
        data['schema'] != 'baity.inspection-export' ||
        data['version'] != 1 ||
        data['items'] is! List ||
        (data['items'] as List).isEmpty) {
      throw const AppFailure(FailureCode.unavailable);
    }
    // Preserve numeric readings as strings; never reinterpret or round them.
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));
    if (bytes.length > 4194304) throw const AppFailure(FailureCode.unavailable);
    return bytes;
  });
}
