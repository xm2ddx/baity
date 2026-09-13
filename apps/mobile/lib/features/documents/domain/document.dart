/// Lifecycle of a private document, decided entirely by the server.
///
/// `quarantined` and `scanning` are separate from `ready` on purpose: a file the
/// scanner has not cleared is never presented as usable content, and `rejected`
/// is shown as rejected rather than quietly hidden.
enum DocumentState {
  reserved,
  quarantined,
  scanning,
  ready,
  rejected,
  deleting,
  unknown;

  static DocumentState fromCode(Object? code) => switch (code) {
    'reserved' => DocumentState.reserved,
    'quarantined' => DocumentState.quarantined,
    'scanning' => DocumentState.scanning,
    'ready' => DocumentState.ready,
    'rejected' => DocumentState.rejected,
    'deleting' => DocumentState.deleting,
    _ => DocumentState.unknown,
  };

  /// Only a cleared document may be attached to an asset or a warranty; the
  /// server enforces the same rule, this only decides what the UI offers.
  bool get isUsable => this == DocumentState.ready;
}

enum DocumentKind {
  invoice,
  warranty,
  manual,
  contract,
  maintenanceReceipt,
  insurance,
  inspectionReport,
  other,
  unknown;

  static DocumentKind fromCode(Object? code) => switch (code) {
    'invoice' => DocumentKind.invoice,
    'warranty' => DocumentKind.warranty,
    'manual' => DocumentKind.manual,
    'contract' => DocumentKind.contract,
    'maintenance_receipt' => DocumentKind.maintenanceReceipt,
    'insurance' => DocumentKind.insurance,
    'inspection_report' => DocumentKind.inspectionReport,
    'other' => DocumentKind.other,
    _ => DocumentKind.unknown,
  };

  /// The wire value; null only for a kind this build does not know.
  String? get code => switch (this) {
    DocumentKind.invoice => 'invoice',
    DocumentKind.warranty => 'warranty',
    DocumentKind.manual => 'manual',
    DocumentKind.contract => 'contract',
    DocumentKind.maintenanceReceipt => 'maintenance_receipt',
    DocumentKind.insurance => 'insurance',
    DocumentKind.inspectionReport => 'inspection_report',
    DocumentKind.other => 'other',
    DocumentKind.unknown => null,
  };
}

class Document {
  const Document({
    required this.id,
    required this.title,
    required this.kind,
    required this.state,
    required this.byteSize,
    required this.revision,
  });

  final String id;
  final String title;
  final DocumentKind kind;
  final DocumentState state;
  final int byteSize;
  final int revision;

  bool get isUsable => state.isUsable;
}

/// A document pointed at as the source of a recorded fact. Creating one records
/// that a user pointed at this file; it is never a claim that a manufacturer
/// confirmed anything (§7).
class EvidenceSource {
  const EvidenceSource({
    required this.id,
    required this.documentId,
    required this.title,
    this.locator,
  });

  final String id;
  final String documentId;
  final String title;

  /// Where in the document the claim sits, as the user described it.
  final String? locator;
}
