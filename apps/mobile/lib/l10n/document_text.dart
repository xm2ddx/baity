/// Arabic copy for private documents, kept beside the feature like the warranty
/// strings. Wording follows the product rule that an unavailable source is said
/// out loud instead of being shown as an empty list (§43).
abstract final class DocumentText {
  static const title = 'المستندات';
  static const assetDocuments = 'مستندات الجهاز';

  static const emptyTitle = 'لا توجد مستندات';
  static const emptyBody =
      'المستندات الخاصة (فواتير، ضمانات، أدلة) تُحفظ مشفّرة ولا تُشارك إلا بقرار صريح منك.';
  static const assetEmptyBody = 'لم يُربط أي مستند بهذا الجهاز بعد.';

  static const intakeDisabledTitle = 'إضافة المستندات غير مفعّلة';
  static const intakeDisabledBody =
      'لم يُفعّل مشغّل الخدمة استقبال الملفات بعد. لا يمكن رفع مستند حتى يُفعّل التخزين وفحص الملفات.';
  static const captureUnavailable =
      'التقاط الملفات من الجهاز لم يُضف إلى التطبيق بعد. تظهر هنا المستندات المسجّلة على الخادم، ويمكنك ربطها وإلغاء ربطها وحذفها.';
  static const contentUnavailable =
      'عرض محتوى الملف داخل التطبيق لم يُنفَّذ بعد؛ لا يُعرض الملف ولا يُنزَّل من هنا.';

  static const link = 'ربط مستند';
  static const unlink = 'إلغاء الربط';
  static const linkHint =
      'اختر مستندًا جاهزًا من مستندات المنزل لربطه بهذا الجهاز.';
  static const noLinkCandidates =
      'لا توجد مستندات جاهزة لربطها. المستند قيد الفحص لا يُربط قبل اكتمال فحصه.';
  static const delete = 'حذف المستند';
  static const deleteWarning =
      'يُزال المستند وملفه نهائيًا بعد تأكيد الخادم. لا تراجع بعد الحذف.';
  static const linkedAlready = 'مرتبط بهذا الجهاز';

  // States
  static const stateReserved = 'بانتظار الرفع';
  static const stateScanning = 'قيد الفحص';
  static const stateReady = 'جاهز';
  static const stateRejected = 'مرفوض بعد الفحص';
  static const stateDeleting = 'قيد الحذف';
  static const stateUnknown = 'حالة غير معروفة';

  // Kinds
  static const kindInvoice = 'فاتورة';
  static const kindWarranty = 'ضمان';
  static const kindManual = 'دليل';
  static const kindContract = 'عقد';
  static const kindMaintenanceReceipt = 'إيصال صيانة';
  static const kindInsurance = 'تأمين';
  static const kindInspectionReport = 'تقرير معاينة';
  static const kindOther = 'أخرى';
}
