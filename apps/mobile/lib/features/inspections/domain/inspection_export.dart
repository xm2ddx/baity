import 'dart:typed_data';

class InspectionExportReceipt {
  const InspectionExportReceipt({required this.id, required this.expiresAt});
  final String id;
  final DateTime expiresAt;
}

/// The server always keeps one JSON snapshot; a PDF is drawn on the device from
/// that same snapshot, so both formats carry exactly the same selection.
enum InspectionExportFormat {
  json(maxBytes: 4194304),
  pdf(maxBytes: 20971520);

  const InspectionExportFormat({required this.maxBytes});

  /// Also enforced by the Android channel before anything is written.
  final int maxBytes;

  /// A file of this format must start with these bytes (`{` or `%PDF-`).
  List<int> get signature => switch (this) {
    json => const [0x7B],
    pdf => const [0x25, 0x50, 0x44, 0x46, 0x2D],
  };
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

/// Turns downloaded export JSON into a PDF of the same content.
abstract interface class InspectionPdfRenderer {
  Future<Uint8List> render(Uint8List exportJson);
}

abstract interface class InspectionExportSaver {
  bool get supported;

  /// Select the destination first, then re-authorize the download before writing.
  Future<bool> save(
    Future<Uint8List> Function() download, {
    required InspectionExportFormat format,
  });
}
