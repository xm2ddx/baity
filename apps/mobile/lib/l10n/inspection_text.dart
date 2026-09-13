/// Arabic copy for inspection reports.
abstract final class InspectionText {
  static const title = 'المعاينات';
  static const tileSubtitle = 'توثيق حالة المنزل عند الاستلام والتسليم ودوريًا';

  static const documentaryNotice =
      'تقرير توثيقي من التطبيق، وليس اعتمادًا قانونيًا. يسجل ما رُصد، ولا يحدد سبب أي ضرر أو المسؤول عنه.';
  static const notAvailableForRole = 'المعاينات غير متاحة لدورك في هذا المنزل.';
  static const notAvailable = 'هذا التقرير غير متاح لك.';
  static const emptyTitle = 'لا توجد معاينات بعد';
  static const emptyBody =
      'ابدأ معاينة عند استلام المنزل أو تسليمه، أو دوريًا، لتوثيق حالة كل غرفة.';

  static const start = 'بدء معاينة';
  static const kind = 'نوع المعاينة';
  static const compareWith = 'مقارنة مع تقرير مُغلق';
  static const noComparison = 'بدون مقارنة';
  static const refresh = 'تحديث التقرير وحالة الصور';

  static const kindMoveIn = 'معاينة استلام';
  static const kindMoveOut = 'معاينة تسليم';
  static const kindPeriodic = 'معاينة دورية';
  static const kindUnknown = 'نوع غير معروف';

  static const stateDraft = 'مسودة — يمكن تعديلها';
  static const stateUploading = 'بانتظار اكتمال رفع الصور';
  static const stateFinalized = 'مُغلق — لا يمكن تعديله';
  static const stateUnknown = 'حالة غير معروفة';

  static const conditionGood = 'سليمة';
  static const conditionMinorDamage = 'ضرر بسيط';
  static const conditionMajorDamage = 'ضرر كبير';
  static const conditionNotInspected = 'لم تُفحص';
  static const conditionUnknown = 'حالة غير معروفة';

  static String startedOn(String date) => 'بدأت: $date';
  static String finalizedAt(String when) => 'أُغلق: $when (وقت استلام الخادم)';
  static String counts(int items, int damaged, int notInspected) =>
      '$items عنصر · $damaged بها ضرر · $notInspected لم تُفحص';
  static const isCorrection = 'تصحيح لتقرير سابق';
  static const correctionNotice =
      'هذا تصحيح لتقرير مُغلق. التقرير الأصلي باقٍ كما هو.';

  static const readings = 'العدادات والمفاتيح';
  static const electricity = 'قراءة عداد الكهرباء';
  static const water = 'قراءة عداد الماء';
  static const readingHelper = 'أرقام فقط، حتى 3 خانات عشرية.';
  static const keysCount = 'عدد المفاتيح';
  static const remotesCount = 'عدد أجهزة التحكم';
  static const notes = 'ملاحظات عامة';
  static const saveDetails = 'حفظ العدادات والملاحظات';
  static const notRecorded = 'غير مسجل';

  static const items = 'الغرف والعناصر';
  static const noItems = 'لا توجد غرف في هذا التقرير. أضف غرفة قبل الإغلاق.';
  static const editItem = 'تسجيل الحالة';
  static const condition = 'الحالة';
  static const itemNotes = 'ملاحظات (اختياري)';
  static const addRoom = 'إضافة غرفة';
  static const addRoomTitle = 'إضافة غرفة إلى التقرير';
  static const allRoomsIncluded = 'كل غرف المنزل موجودة في التقرير.';
  static const roomsUnavailable = 'تعذر تحميل غرف المنزل.';

  // Photos
  static const photosNote =
      'تُرفع الصور بعد إزالة بيانات الموقع منها على جهازك، ولا يُغلق التقرير قبل اكتمال فحص كل صورة.';
  static const addPhoto = 'إضافة صورة';
  static const photo = 'صورة';
  static const photoTitleSuffix = 'صورة معاينة';
  static const photoRestricted =
      'صورة أضافها شخص آخر، ولا تملك صلاحية عرض تفاصيلها';
  static const removePhoto = 'إزالة الصورة من التقرير';
  static const photoScanning = 'قيد الفحص';
  static const photoReady = 'جاهزة';
  static const photoRejected = 'مرفوضة بعد الفحص — أزلها قبل الإغلاق';
  static const photoDeleting = 'قيد الحذف';
  static const photoUnknown = 'حالة غير معروفة';
  static const photoCamera = 'تصوير';
  static const photoGallery = 'من الصور';
  static const uploadPhoto = 'رفع الصورة';
  static const retryAttach = 'إعادة ربط الصورة';
  static const photoUploadedNotAttached =
      'رُفعت الصورة، لكن لم تُربط بالغرفة بعد. أعد المحاولة؛ لن تُرفع مرة ثانية.';
  static String photosPending(int pending, int total) =>
      'تم تأكيد ${total - pending} من $total صورة. انتظر اكتمال فحص الباقي، ثم حدّث التقرير وأغلقه.';
  static String photosUnusable(int count) =>
      '$count من الصور مرفوضة أو غير متاحة. أزلها من التقرير قبل الإغلاق.';

  static const finalize = 'إغلاق التقرير';
  static const finalizeTitle = 'إغلاق التقرير نهائيًا؟';
  static String finalizeWarning(int notInspected) => notInspected == 0
      ? 'بعد الإغلاق لا يمكن تعديل أي حالة أو ملاحظة أو صورة. أي تصحيح يكون بتقرير جديد يشير إلى هذا التقرير.'
      : 'بعد الإغلاق لا يمكن تعديل أي حالة أو ملاحظة أو صورة. $notInspected من العناصر ستبقى «لم تُفحص» في التقرير.';
  static const deleteDraft = 'حذف المسودة';
  static const deleteDraftTitle = 'حذف المسودة؟';
  static const deleteDraftWarning =
      'ستُحذف هذه المسودة وكل ما سُجل فيها. الصور المرفوعة تبقى في مستندات المنزل.';
  static const startCorrection = 'فتح تقرير تصحيح';

  static const comparison = 'المقارنة';
  static const comparisonNotice =
      'تعرض المقارنة ما سُجل في التقريرين فقط، ولا تحدد سبب أي اختلاف أو المسؤول عنه.';
  static const comparisonUnavailable = 'التقرير المقارَن غير متاح حاليًا.';
  static const notInReport = 'غير موجود في التقرير';
  static const conditionChanged = 'تغيّرت الحالة';
  static String comparisonLine({
    required String before,
    required String after,
    required bool changed,
  }) => 'قبل: $before\nبعد: $after${changed ? '\n$conditionChanged' : ''}';
}
