import '../../../l10n/document_text.dart';
import '../domain/document.dart';

String documentStateLabel(DocumentState state) => switch (state) {
  DocumentState.reserved => DocumentText.stateReserved,
  DocumentState.quarantined ||
  DocumentState.scanning => DocumentText.stateScanning,
  DocumentState.ready => DocumentText.stateReady,
  DocumentState.rejected => DocumentText.stateRejected,
  DocumentState.deleting => DocumentText.stateDeleting,
  DocumentState.unknown => DocumentText.stateUnknown,
};

String documentKindLabel(DocumentKind kind) => switch (kind) {
  DocumentKind.invoice => DocumentText.kindInvoice,
  DocumentKind.warranty => DocumentText.kindWarranty,
  DocumentKind.manual => DocumentText.kindManual,
  DocumentKind.contract => DocumentText.kindContract,
  DocumentKind.maintenanceReceipt => DocumentText.kindMaintenanceReceipt,
  DocumentKind.insurance => DocumentText.kindInsurance,
  DocumentKind.inspectionReport => DocumentText.kindInspectionReport,
  DocumentKind.other => DocumentText.kindOther,
  DocumentKind.unknown => DocumentText.stateUnknown,
};

/// Sizes are shown in whole units: an exact byte count tells the user nothing and
/// a fake precision ("1.03 ميجابايت") is worse than a rounded one.
String documentSizeLabel(int bytes) {
  if (bytes >= 1048576) return '${(bytes / 1048576).round()} ميجابايت';
  if (bytes >= 1024) return '${(bytes / 1024).round()} كيلوبايت';
  return '$bytes بايت';
}
