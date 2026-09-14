import 'package:bayti/app/home_scope.dart';
import 'package:bayti/features/account/domain/account.dart';
import 'package:bayti/features/alerts/domain/push_registration.dart';
import 'package:bayti/features/emergency/domain/emergency_offline.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/invoices/domain/invoice_ports.dart';
import 'package:bayti/features/timeline/domain/timeline.dart';

import 'document_fake.dart';
import 'document_picker_fake.dart';
import 'emergency_fake.dart';
import 'inspection_fake.dart';
import 'fakes.dart';
import 'expense_fake.dart';
import 'health_fake.dart';
import 'maintenance_fake.dart';
import 'warranty_fake.dart';
import 'attention_fake.dart';
import 'notification_preferences_fake.dart';

/// Builds the scope a home screen needs from in-memory ports. A test passes only
/// the fakes it cares about; the rest are empty rather than null, so a screen
/// that reaches an unexpected port fails loudly on its data, not on a null check.
HomeScope testScope({
  HomeRole role = HomeRole.owner,
  Home? home,
  FakeHomeRepository? homes,
  FakeAssetRepository? assets,
  FakeWarrantyRepository? warranties,
  FakeDocumentRepository? documents,
  FakeMaintenanceRepository? maintenance,
  FakeHealthRepository? health,
  FakeExpenseRepository? expenses,
  FakeAttentionRepository? attention,
  FakeNotificationPreferencesRepository? notificationPreferences,
  FakeEmergencyRepository? emergency,
  FakeInspectionRepository? inspections,
  FakeDocumentPicker? documentPicker,
  EmergencyOfflineServices? emergencyOffline,
  PushRegistration? pushRegistration,
  AccountRepository? account,
  InvoiceReadingServices? invoiceReading,
  TimelineRepository? timeline,
}) {
  // One adapter serves the document port and the evidence port, exactly as the
  // Supabase adapter does in the app.
  final documentPort = documents ?? FakeDocumentRepository();
  return HomePorts(
    homes: homes ?? FakeHomeRepository(),
    assets: assets ?? FakeAssetRepository(),
    warranties: warranties ?? FakeWarrantyRepository(),
    documents: documentPort,
    evidence: documentPort,
    maintenance: maintenance ?? FakeMaintenanceRepository(),
    health: health ?? FakeHealthRepository(),
    expenses: expenses ?? FakeExpenseRepository(),
    attention: attention ?? FakeAttentionRepository(),
    notificationPreferences:
        notificationPreferences ?? FakeNotificationPreferencesRepository(),
    emergency: emergency ?? FakeEmergencyRepository(),
    inspections: inspections ?? FakeInspectionRepository(),
    documentPicker: documentPicker ?? FakeDocumentPicker(),
    emergencyOffline: emergencyOffline,
    pushRegistration: pushRegistration,
    account: account,
    invoiceReading: invoiceReading,
    timeline: timeline,
  ).scope(
    home ?? Home(id: 'home-1', name: 'فيلا الرياض', role: role, revision: 1),
  );
}
