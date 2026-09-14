/// Texts of the «دفتر البيت» home: dashboard, bottom bar and timeline.
abstract final class LedgerText {
  // Bottom bar
  static const tabHome = 'الرئيسية';
  static const tabAssets = 'الأجهزة';
  static const tabTimeline = 'السجل';
  static const tabExpenses = 'المصروفات';

  // Dashboard
  static const appTitle = 'بيتي';
  static const switchHome = 'تبديل المنزل';
  static const manageHome = 'إدارة المنزل';
  static const healthLabel = 'صحة المنزل';
  static const healthUnavailable = 'البيانات غير كافية';
  static const healthPartial = 'تقييم جزئي';
  static const healthFull = 'تقييم كامل';
  static const excludesRefunds = 'ر.س، بدون المرتجعات';
  static const upcomingLabel = 'مهام قادمة';
  static String overdueCaption(int count) => count == 0
      ? 'لا شيء متأخر'
      : (count == 1 ? 'وحدة متأخرة' : '$count متأخرة');
  static String monthExpensesLabel(String month) => 'مصروفات $month';
  static const currency = 'ر.س';
  static const upcoming = 'القادم';
  static const seeAll = 'الكل';
  static const nothingUpcoming =
      'لا مواعيد قادمة. أضف خطة صيانة لجهاز لتظهر هنا.';
  static const overdue = 'متأخرة';
  static String inDays(int days) =>
      days == 0 ? 'اليوم' : (days == 1 ? 'بكرة' : 'بعد $days يوم');
  static const warrantyEnds = 'ينتهي الضمان';
  static const assets = 'أجهزة البيت';
  static String assetsCount(int count) => '$count أجهزة';
  static const noAssets = 'ما أضفت أجهزة بعد.';
  static const addFirstAsset = 'أضف أول جهاز';
  static const scanInvoice = 'صوّر فاتورة';
  static const scanInvoiceHint = 'نقرأ المبلغ والتاريخ ونترجمها';
  static const emergency = 'الطوارئ';
  static const emergencyHint = 'القاطع، المحبس، وأرقام الاتصال';
  static const more = 'كل الأقسام';
  static const sectionUnavailable = 'تعذر تحميل هذا القسم.';
  static const almaraiLicense = 'ترخيص خط المراعي';
  static const almaraiLicenseHint = 'خط واجهة التطبيق، برخصة SIL Open Font';

  // Timeline
  static const timelineTitle = 'سجل البيت';
  static const timelineIntro =
      'كل ما صار في البيت بالترتيب: صيانة، مصروفات، ومعاينات.';
  static const timelineEmptyTitle = 'السجل فارغ';
  static const timelineEmptyBody = 'أول صيانة أو مصروف تسجله يظهر هنا.';
  static const loadOlder = 'عرض الأقدم';
  static const maintenanceCompleted = 'تمت صيانة';
  static const maintenanceSkipped = 'تُخطّيت صيانة';
  static const repair = 'إصلاح';
  static const replacement = 'استبدال';
  static const note = 'ملاحظة';
  static const expense = 'مصروف';
  static const inspectionMoveIn = 'معاينة استلام';
  static const inspectionMoveOut = 'معاينة تسليم';
  static const inspectionPeriodic = 'معاينة دورية';
  static const event = 'حدث';
}
