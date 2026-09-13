import '../../../l10n/emergency_text.dart';
import '../domain/emergency.dart';

String emergencyKindLabel(EmergencyContactKind kind) => switch (kind) {
  EmergencyContactKind.emergencyService => EmergencyText.kindEmergencyService,
  EmergencyContactKind.family => EmergencyText.kindFamily,
  EmergencyContactKind.neighbor => EmergencyText.kindNeighbor,
  EmergencyContactKind.landlord => EmergencyText.kindLandlord,
  EmergencyContactKind.buildingManagement =>
    EmergencyText.kindBuildingManagement,
  EmergencyContactKind.utility => EmergencyText.kindUtility,
  EmergencyContactKind.technician => EmergencyText.kindTechnician,
  EmergencyContactKind.other => EmergencyText.kindOther,
  EmergencyContactKind.unknown => EmergencyText.kindUnknown,
};
