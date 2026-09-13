import 'package:flutter/material.dart';

import '../../../l10n/inspection_text.dart';
import '../../documents/domain/document.dart';
import '../domain/inspection.dart';

String inspectionKindLabel(InspectionKind kind) => switch (kind) {
  InspectionKind.moveIn => InspectionText.kindMoveIn,
  InspectionKind.moveOut => InspectionText.kindMoveOut,
  InspectionKind.periodic => InspectionText.kindPeriodic,
  InspectionKind.unknown => InspectionText.kindUnknown,
};

String inspectionStateLabel(InspectionState state) => switch (state) {
  InspectionState.draft => InspectionText.stateDraft,
  InspectionState.uploading => InspectionText.stateUploading,
  InspectionState.finalized => InspectionText.stateFinalized,
  InspectionState.unknown => InspectionText.stateUnknown,
};

String conditionLabel(ItemCondition condition) => switch (condition) {
  ItemCondition.good => InspectionText.conditionGood,
  ItemCondition.minorDamage => InspectionText.conditionMinorDamage,
  ItemCondition.majorDamage => InspectionText.conditionMajorDamage,
  ItemCondition.notInspected => InspectionText.conditionNotInspected,
  ItemCondition.unknown => InspectionText.conditionUnknown,
};

/// A photo's state in words: a photo still being scanned is not evidence yet,
/// and a rejected one has to be removed before the report can close.
String photoStateLabel(DocumentState state) => switch (state) {
  DocumentState.reserved ||
  DocumentState.quarantined ||
  DocumentState.scanning => InspectionText.photoScanning,
  DocumentState.ready => InspectionText.photoReady,
  DocumentState.rejected => InspectionText.photoRejected,
  DocumentState.deleting => InspectionText.photoDeleting,
  DocumentState.unknown => InspectionText.photoUnknown,
};

String inspectionDate(BuildContext context, DateTime value) =>
    MaterialLocalizations.of(context).formatMediumDate(value.toLocal());

String inspectionDateTime(BuildContext context, DateTime value) {
  final local = value.toLocal();
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatMediumDate(local)} '
      '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}
