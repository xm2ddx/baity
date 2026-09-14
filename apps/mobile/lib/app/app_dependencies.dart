import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/account/data/supabase_account_repository.dart';
import '../features/alerts/data/secure_push_device_store.dart';
import '../features/alerts/data/supabase_attention_repository.dart';
import '../features/alerts/data/supabase_notification_preferences_repository.dart';
import '../features/alerts/domain/push_registration.dart';
import '../features/invoices/data/mlkit_invoice_services.dart';
import '../features/invoices/domain/invoice_ports.dart';
import '../features/timeline/data/supabase_timeline_repository.dart';

import '../features/assets/data/supabase_asset_repository.dart';
import '../features/expenses/data/supabase_expense_repository.dart';
import '../features/health/data/supabase_health_repository.dart';
import '../features/maintenance/data/supabase_maintenance_repository.dart';
import 'home_scope.dart';
import 'app_config.dart';
import '../features/documents/data/supabase_document_content_repository.dart';
import '../features/documents/data/device_document_picker.dart';
import '../features/documents/data/supabase_document_repository.dart';
import '../features/emergency/data/android_monotonic_clock.dart';
import '../features/emergency/data/secure_emergency_offline_store.dart';
import '../features/emergency/data/supabase_emergency_repository.dart';
import '../features/emergency/domain/emergency_offline.dart';
import '../features/inspections/data/supabase_inspection_repository.dart';
import '../features/inspections/data/supabase_inspection_export_repository.dart';
import '../features/inspections/data/android_inspection_export_saver.dart';
import '../features/inspections/data/inspection_pdf.dart';
import '../features/warranties/data/supabase_warranty_repository.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/homes/data/supabase_home_repository.dart';

/// Composition root. Widgets receive ports, never the provider client, so tests
/// substitute fakes without a network or a Supabase instance.
class AppDependencies {
  const AppDependencies({
    required this.authRepository,
    required this.homePorts,
  });

  /// [push] is null when this build has no Firebase settings or the platform
  /// has no push adapter yet; the app then offers no phone alerts.
  factory AppDependencies.supabase(
    SupabaseClient client, {
    required AppConfig config,
    PushTokenSource? push,
  }) => AppDependencies(
    authRepository: SupabaseAuthRepository(client),
    homePorts: _ports(client, config, push),
  );

  final AuthRepository authRepository;
  final HomePorts homePorts;

  /// One document adapter serves both the document port and the evidence port.
  static HomePorts _ports(
    SupabaseClient client,
    AppConfig config,
    PushTokenSource? push,
  ) {
    final documents = SupabaseDocumentRepository(client);
    final notificationPreferences = SupabaseNotificationPreferencesRepository(
      client,
    );
    String? currentUserId() => client.auth.currentUser?.id;
    return HomePorts(
      homes: SupabaseHomeRepository(client),
      assets: SupabaseAssetRepository(client),
      warranties: SupabaseWarrantyRepository(client),
      documents: documents,
      documentContent: SupabaseDocumentContentRepository(client, config),
      evidence: documents,
      maintenance: SupabaseMaintenanceRepository(client),
      health: SupabaseHealthRepository(client),
      expenses: SupabaseExpenseRepository(client),
      attention: SupabaseAttentionRepository(client),
      emergency: SupabaseEmergencyRepository(client),
      inspections: SupabaseInspectionRepository(client),
      inspectionExports: SupabaseInspectionExportRepository(client),
      exportSaver: AndroidInspectionExportSaver(),
      inspectionPdf: AssetInspectionPdfRenderer(),
      documentPicker: DeviceDocumentPicker(),
      emergencyOffline: EmergencyOfflineServices(
        store: SecureEmergencyOfflineStore(),
        clock: const AndroidMonotonicClock(),
        currentUserId: currentUserId,
      ),
      notificationPreferences: notificationPreferences,
      pushRegistration: push == null
          ? null
          : PushRegistration(
              repository: notificationPreferences,
              source: push,
              store: SecurePushDeviceStore(),
              currentUserId: currentUserId,
            ),
      account: SupabaseAccountRepository(client),
      // ML Kit runs on Android and on iOS 15.5+ (ios/Podfile, docs/IOS.md).
      invoiceReading:
          !kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS)
          ? InvoiceReadingServices(
              photos: ImagePickerInvoiceSource(),
              reader: MlKitInvoiceTextReader(),
              translator: MlKitInvoiceTranslator(),
            )
          : null,
      timeline: SupabaseTimelineRepository(client),
    );
  }
}
