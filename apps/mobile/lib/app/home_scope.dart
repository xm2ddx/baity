import '../features/account/domain/account.dart';
import '../features/assets/domain/asset_repository.dart';
import '../features/alerts/domain/attention.dart';
import '../features/alerts/domain/notification_preferences.dart';
import '../features/alerts/domain/push_registration.dart';
import '../features/documents/domain/document_picker.dart';
import '../features/documents/domain/document_content.dart';
import '../features/documents/domain/document_repository.dart';
import '../features/emergency/domain/emergency.dart';
import '../features/emergency/domain/emergency_offline.dart';
import '../features/inspections/domain/inspection.dart';
import '../features/inspections/domain/inspection_export.dart';
import '../features/invoices/domain/invoice_ports.dart';
import '../features/timeline/domain/timeline.dart';
import '../features/expenses/domain/expense_repository.dart';
import '../features/health/domain/health_repository.dart';
import '../features/homes/domain/home.dart';
import '../features/homes/domain/home_repository.dart';
import '../features/maintenance/domain/maintenance_repository.dart';
import '../features/warranties/domain/warranty_repository.dart';

/// The ports every home screen may need.
///
/// Screens below the home list are all scoped to one home and reach several
/// features at once — an appliance opens its warranties, a warranty opens its
/// evidence documents. Threading each port through every screen made adding one
/// feature a five-file edit, so they travel together instead.
class HomePorts {
  const HomePorts({
    required this.homes,
    required this.assets,
    required this.warranties,
    required this.documents,
    required this.evidence,
    required this.maintenance,
    required this.health,
    required this.expenses,
    required this.attention,
    required this.notificationPreferences,
    required this.emergency,
    required this.inspections,
    required this.documentPicker,
    this.documentContent,
    this.emergencyOffline,
    this.inspectionExports,
    this.exportSaver,
    this.inspectionPdf,
    this.pushRegistration,
    this.account,
    this.invoiceReading,
    this.timeline,
  });

  final HomeRepository homes;
  final AssetRepository assets;
  final WarrantyRepository warranties;
  final DocumentRepository documents;
  final EvidenceRepository evidence;
  final MaintenanceRepository maintenance;
  final HealthRepository health;
  final ExpenseRepository expenses;
  final AttentionRepository attention;
  final NotificationPreferencesRepository notificationPreferences;
  final EmergencyRepository emergency;
  final InspectionRepository inspections;
  final DocumentPicker documentPicker;
  final DocumentContentRepository? documentContent;

  /// Optional: without it the emergency screen offers no offline copy.
  final EmergencyOfflineServices? emergencyOffline;
  final InspectionExportRepository? inspectionExports;
  final InspectionExportSaver? exportSaver;
  final InspectionPdfRenderer? inspectionPdf;

  /// Optional: without it (no Firebase settings, or no adapter for this
  /// platform) the app offers no phone alerts.
  final PushRegistration? pushRegistration;

  /// Optional: without it the app offers no account deletion and skips the
  /// scheduled-deletion check after sign-in.
  final AccountRepository? account;

  /// Optional: without it the expense form offers no invoice reading.
  final InvoiceReadingServices? invoiceReading;

  /// Optional: without it the home has no «السجل» tab.
  final TimelineRepository? timeline;

  HomeScope scope(Home home) => HomeScope(home: home, ports: this);
}

/// One home plus the ports. Passing the pair keeps a screen from being opened
/// for a home whose ports were not resolved, which is how a stale home id ends
/// up querying with another home's context.
class HomeScope {
  const HomeScope({required this.home, required this.ports});

  final Home home;
  final HomePorts ports;

  HomeRepository get homes => ports.homes;
  AssetRepository get assets => ports.assets;
  WarrantyRepository get warranties => ports.warranties;
  DocumentRepository get documents => ports.documents;
  EvidenceRepository get evidence => ports.evidence;
  MaintenanceRepository get maintenance => ports.maintenance;
  HealthRepository get health => ports.health;
  ExpenseRepository get expenses => ports.expenses;
  AttentionRepository get attention => ports.attention;
  NotificationPreferencesRepository get notificationPreferences =>
      ports.notificationPreferences;
  EmergencyRepository get emergency => ports.emergency;
  InspectionRepository get inspections => ports.inspections;
  DocumentPicker get documentPicker => ports.documentPicker;
  DocumentContentRepository? get documentContent => ports.documentContent;
  EmergencyOfflineServices? get emergencyOffline => ports.emergencyOffline;
  InspectionExportRepository? get inspectionExports => ports.inspectionExports;
  InspectionExportSaver? get exportSaver => ports.exportSaver;
  InspectionPdfRenderer? get inspectionPdf => ports.inspectionPdf;
  PushRegistration? get pushRegistration => ports.pushRegistration;
  InvoiceReadingServices? get invoiceReading => ports.invoiceReading;
  TimelineRepository? get timeline => ports.timeline;
}
