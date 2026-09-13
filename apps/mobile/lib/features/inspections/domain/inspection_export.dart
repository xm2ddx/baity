import 'dart:typed_data';

class InspectionExportReceipt {
  const InspectionExportReceipt({required this.id, required this.expiresAt});
  final String id;
  final DateTime expiresAt;
}

abstract interface class InspectionExportRepository {
  Future<InspectionExportReceipt> request(
    String homeId,
    String reportId,
    int revision, {
    required List<String> items,
    required bool notes,
    required bool media,
    required String key,
  });
  Future<Uint8List> download(String homeId, String exportId);
}

abstract interface class InspectionExportSaver {
  bool get supported;

  /// Select the destination first, then re-authorize the download before writing.
  Future<bool> save(Future<Uint8List> Function() download);
}
