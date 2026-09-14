// Debug-only preview of the app without email sign-in or a server.
//
// Run from apps/mobile:
//   flutter run -t demo/main_demo.dart
//
// This entry point lives outside lib/, so the shipped app never contains it:
// the real app (lib/main.dart) keeps its email sign-in untouched. Everything
// here is in-memory sample data from the test fakes and vanishes on restart.
import 'package:bayti/app/app_dependencies.dart';
import 'package:bayti/app/bayti_app.dart';
import 'package:bayti/app/home_scope.dart';
import 'package:bayti/features/alerts/domain/attention.dart';
import 'package:bayti/features/timeline/domain/timeline.dart';
import 'package:bayti/features/assets/domain/asset.dart';
import 'package:bayti/features/emergency/domain/emergency.dart';
import 'package:bayti/features/expenses/domain/expense.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/invoices/data/mlkit_invoice_services.dart';
import 'package:bayti/features/invoices/domain/invoice_ports.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../test/support/account_fake.dart';
import '../test/support/attention_fake.dart';
import '../test/support/document_fake.dart';
import '../test/support/document_picker_fake.dart';
import '../test/support/emergency_fake.dart';
import '../test/support/expense_fake.dart';
import '../test/support/fakes.dart';
import '../test/support/health_fake.dart';
import '../test/support/inspection_fake.dart' show FakeInspectionRepository;
import '../test/support/maintenance_fake.dart';
import '../test/support/notification_preferences_fake.dart';
import '../test/support/timeline_fake.dart';
import '../test/support/warranty_fake.dart';

void main() {
  if (kReleaseMode) {
    throw StateError('The demo entry point is for debug previews only.');
  }
  WidgetsFlutterBinding.ensureInitialized();

  // Already signed in. After "sign out", any email and any code signs back in.
  final auth = FakeAuthRepository()..currentUserId = 'demo-user';

  final homes = FakeHomeRepository()
    ..homes.addAll(const [
      Home(
        id: 'home-1',
        name: 'فيلا الرياض',
        role: HomeRole.owner,
        revision: 1,
        tenure: 'owner',
      ),
      Home(
        id: 'home-2',
        name: 'شقة جدة',
        role: HomeRole.owner,
        revision: 1,
        tenure: 'tenant',
      ),
    ])
    ..memberRows.add(
      HomeMember(
        userId: 'demo-user',
        role: HomeRole.owner,
        displayName: 'أنت',
        joinedAt: DateTime(2026, 1, 10),
      ),
    );

  final assets = FakeAssetRepository()
    ..roomRows.addAll(const [
      Room(id: 'room-1', name: 'الصالة', revision: 1, assetCount: 2),
      Room(id: 'room-2', name: 'المطبخ', revision: 1, assetCount: 1),
      Room(
        id: 'room-3',
        name: 'غرفة النوم الرئيسية',
        floorLabel: 'الدور الأول',
        revision: 1,
        assetCount: 1,
      ),
    ])
    ..assetRows.addAll([
      Asset(
        id: 'asset-1',
        name: 'مكيف الصالة',
        categoryCode: 'air_conditioner',
        brand: 'Gree',
        roomId: 'room-1',
        condition: AssetCondition.good,
        lifecycle: AssetLifecycle.active,
        purchasedOn: DateTime(2024, 5, 20),
        revision: 1,
      ),
      const Asset(
        id: 'asset-2',
        name: 'تلفزيون',
        categoryCode: 'other',
        brand: 'Samsung',
        roomId: 'room-1',
        condition: AssetCondition.good,
        lifecycle: AssetLifecycle.active,
        revision: 1,
      ),
      const Asset(
        id: 'asset-3',
        name: 'ثلاجة',
        categoryCode: 'other',
        roomId: 'room-2',
        condition: AssetCondition.fair,
        lifecycle: AssetLifecycle.active,
        revision: 1,
      ),
      const Asset(
        id: 'asset-4',
        name: 'مكيف غرفة النوم',
        categoryCode: 'air_conditioner',
        roomId: 'room-3',
        condition: AssetCondition.poor,
        lifecycle: AssetLifecycle.active,
        revision: 1,
      ),
    ]);

  final maintenance = FakeMaintenanceRepository()
    ..taskRows.addAll([
      fakeTask('task-1', title: 'تنظيف فلتر مكيف الصالة', overdue: true),
      fakeTask(
        'task-2',
        title: 'فحص غاز مكيف غرفة النوم',
        assetId: 'asset-4',
        dueOn: DateTime(2026, 10, 5),
      ),
    ])
    ..planRows.add(fakePlan('plan-1', title: 'تنظيف الفلتر كل 3 أشهر'));

  final expenses = FakeExpenseRepository()
    ..rows.addAll([
      fakeExpense('expense-1', notes: 'صيانة المكيف', assetId: 'asset-1'),
      fakeExpense(
        'expense-2',
        amount: '1250.0000',
        kind: ExpenseKind.values.first,
        notes: 'شراء ثلاجة',
        assetId: 'asset-3',
      ),
    ]);

  final documents = FakeDocumentRepository()
    ..documents.add(fakeDocument('doc-1', title: 'فاتورة المكيف'));

  final emergency = FakeEmergencyRepository()
    ..snapshot = EmergencySnapshot(
      information: fakeInformation(
        water: 'بجانب خزان السطح',
        extinguishers: const ['المطبخ'],
        smoke: const ['الممر'],
      ),
      contacts: [
        fakeContact('contact-1'),
        fakeContact('contact-2', name: 'الإسعاف', phone: '997', sortOrder: 1),
      ],
      canManageContacts: true,
    );

  final ports = HomePorts(
    homes: homes,
    assets: assets,
    warranties: FakeWarrantyRepository(),
    documents: documents,
    evidence: documents,
    maintenance: maintenance,
    health: FakeHealthRepository()..report = fakeReport(),
    expenses: expenses,
    attention: FakeAttentionRepository()
      ..items = [
        HomeAttention(
          kind: AttentionKind.maintenance,
          sourceId: 'task-1',
          assetId: 'asset-1',
          assetName: 'مكيف الصالة',
          title: 'تنظيف فلتر مكيف الصالة',
          dueOn: DateTime.now().subtract(const Duration(days: 3)),
          daysRemaining: -3,
          priority: AttentionPriority.urgent,
        ),
        HomeAttention(
          kind: AttentionKind.maintenance,
          sourceId: 'task-2',
          assetId: 'asset-4',
          assetName: 'مكيف غرفة النوم',
          title: 'فحص غاز المكيف',
          dueOn: DateTime.now().add(const Duration(days: 22)),
          daysRemaining: 22,
          priority: AttentionPriority.soon,
        ),
      ],
    timeline: FakeTimelineRepository()
      ..rows.addAll([
        fakeTimelineEvent(
          'expense-1',
          on: DateTime(2026, 9, 1),
          assetName: 'مكيف الصالة',
        ),
        fakeTimelineEvent(
          'expense-2',
          subkind: 'purchase',
          amount: '1250.0000',
          on: DateTime(2026, 9, 1),
          assetName: 'ثلاجة',
        ),
        fakeTimelineEvent(
          'event-1',
          kind: TimelineKind.maintenance,
          subkind: 'completed',
          on: DateTime(2026, 9, 1),
          title: 'صيانة المكيف',
          assetName: 'مكيف الصالة',
        ),
        fakeTimelineEvent(
          'report-1',
          kind: TimelineKind.inspection,
          subkind: 'move_in',
          on: DateTime(2026, 8, 3),
        ),
      ]),
    notificationPreferences: FakeNotificationPreferencesRepository(),
    emergency: emergency,
    inspections: FakeInspectionRepository(),
    documentPicker: FakeDocumentPicker(),
    account: FakeAccountRepository(),
    // Real on-phone reading, so the invoice screen can be tried with a photo.
    invoiceReading: defaultTargetPlatform == TargetPlatform.android
        ? InvoiceReadingServices(
            photos: ImagePickerInvoiceSource(),
            reader: MlKitInvoiceTextReader(),
            translator: MlKitInvoiceTranslator(),
          )
        : null,
  );

  runApp(
    BaytiApp(
      dependencies: AppDependencies(authRepository: auth, homePorts: ports),
    ),
  );
}
