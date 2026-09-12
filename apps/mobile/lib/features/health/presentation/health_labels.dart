import '../../../l10n/health_text.dart';

/// Component codes and reason codes come from the server's formula version, so a
/// code this release does not know is shown as unknown rather than guessed.
String healthComponentLabel(String code) => switch (code) {
  'asset_condition' => HealthText.componentAssetCondition,
  'maintenance' => HealthText.componentMaintenance,
  'warranty' => HealthText.componentWarranty,
  'safety' => HealthText.componentSafety,
  'critical_alerts' => HealthText.componentCriticalAlerts,
  'documentation' => HealthText.componentDocumentation,
  _ => HealthText.componentUnknown,
};

String healthReasonLabel(String code) => switch (code) {
  'condition_unknown' => HealthText.reasonConditionUnknown,
  'no_eligible_tasks' => HealthText.reasonNoEligibleTasks,
  'open_tasks_in_window' => HealthText.reasonOpenTasks,
  'warranty_status_unknown' => HealthText.reasonWarrantyUnknown,
  'no_safety_tasks' => HealthText.reasonNoSafetyTasks,
  'alerting_not_implemented' => HealthText.reasonAlertingNotImplemented,
  'no_document_linked' => HealthText.reasonNoDocument,
  _ => HealthText.reasonUnknown,
};

String healthDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
