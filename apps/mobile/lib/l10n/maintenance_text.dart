/// Arabic copy for maintenance. The wording keeps the product's distinctions
/// visible: a suggestion is not a manufacturer instruction, and a skipped task
/// is not a done one.
abstract final class MaintenanceText {
  static const overviewIntro =
      'تابع مواعيد الصيانة وسجّل ما أنجزته، أو سبب تخطي المهمة.';
  static const assetIntro =
      'خطط الصيانة ومصادرها، وسجل الأعمال المنجزة لهذا الجهاز.';
  static const title = 'الصيانة';
  static const tasks = 'المهام';
  static const assetMaintenance = 'صيانة الجهاز';

  static const emptyTitle = 'لا توجد مهام مفتوحة';
  static const emptyBody =
      'المهام تُنشأ من خطط الصيانة، أو تضيفها يدويًا عند الحاجة. لا مهام متأخرة الآن.';
  static const overdue = 'متأخرة';
  static const dueOn = 'موعدها';
  static const safety = 'تتعلق بالسلامة';

  static const complete = 'تسجيل الإنجاز';
  static const completedOn = 'تاريخ التنفيذ';
  static const completedFuture = 'لا يمكن تسجيل تنفيذ بتاريخ في المستقبل.';
  static const performedBy = 'نفّذها (اختياري)';
  static const performedByHint = 'مثال: مؤسسة الصيانة، أو بنفسي';
  static const notes = 'ملاحظات (اختياري)';
  static const skip = 'تخطي';
  static const skipReason = 'سبب التخطي';
  static const skipReasonHint = 'مثال: الجهاز غير مستخدم هذا الموسم';
  static const skipRequiresReason = 'التخطي يحتاج سببًا يُحفظ في السجل.';
  static const skipIsNotDone =
      'المهمة المتخطاة تُسجَّل كتخطٍّ لا كإنجاز، وتظهر في حساب صحة المنزل.';

  static const plans = 'خطط الصيانة';
  static const plansEmpty = 'لا توجد خطة صيانة لهذا الجهاز.';
  static const addPlan = 'إضافة خطة';
  static const planTitle = 'عنوان الخطة';
  static const planTitleHint = 'مثال: تنظيف فلتر المكيف';
  static const origin = 'مصدر التوصية';
  static const originManufacturer = 'توصية الشركة';
  static const originUser = 'من تحديدي';
  static const originSystem = 'اقتراح عام من التطبيق';
  static const originUnknown = 'مصدر غير معروف';
  static const originSystemNote =
      'الاقتراح العام ليس توصية الشركة المصنعة. لا نعرضه بهذا الوصف إلا بمصدر موثق منها.';
  static const originManufacturerNote =
      'توصية الشركة تحتاج مستندًا مصدرًا مرفقًا. بلا مصدر لن يقبلها الخادم.';
  static const evidenceMissing = 'لا يوجد مستند مصدر جاهز لربطه بهذه التوصية.';
  static const withEvidence = 'بمصدر موثق';

  static const recurrence = 'التكرار';
  static const recurrenceOnce = 'مرة واحدة';
  static const recurrenceDay = 'كل عدد من الأيام';
  static const recurrenceMonth = 'كل عدد من الأشهر';
  static const recurrenceUnknown = 'تكرار غير معروف';
  static const intervalCount = 'كل كم؟';
  static const anchorDate = 'تاريخ البداية';
  static const monthEndNote =
      'في الأشهر القصيرة يُحسب الموعد على آخر يوم متاح، وتُحسب كل مرة من تاريخ البداية لا من المرة السابقة.';
  static const deactivate = 'إيقاف الخطة';
  static const deactivateNote =
      'الإيقاف يلغي المهام المفتوحة ولا يحذف ما أُنجز.';
  static const inactive = 'موقوفة';
  static const generate = 'توليد المواعيد';
  static const generatedNone = 'لا مواعيد جديدة ضمن المدة المحددة.';
  static String generatedCount(int count) => 'أُضيفت $count مهمة.';

  static const history = 'السجل';
  static const historyEmpty = 'لا يوجد سجل صيانة لهذا الجهاز بعد.';
  static const eventCompleted = 'أُنجزت';
  static const eventSkipped = 'تُخطّيت';
  static const eventRepair = 'إصلاح';
  static const eventReplacement = 'استبدال';
  static const eventNote = 'ملاحظة';

  static const addManualTask = 'إضافة مهمة';
  static const manualTaskTitle = 'عنوان المهمة';
}
