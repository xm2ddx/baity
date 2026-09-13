/// Arabic copy for private documents, kept beside the feature like the warranty
/// strings. Wording follows the product rule that an unavailable source is said
/// out loud instead of being shown as an empty list (§43).
abstract final class DocumentText {
  static const overviewIntro =
      'وثائق منزلك وحالة فحص كل ملف، مع الوصول إلى الملفات الجاهزة.';
  static const title = 'المستندات';
  static const assetDocuments = 'مستندات الجهاز';

  static const emptyTitle = 'لا توجد مستندات';
  static const emptyBody =
      'المستندات الخاصة (فواتير، ضمانات، أدلة) تُحفظ مشفّرة ولا تُشارك إلا بقرار صريح منك.';
  static const assetEmptyBody = 'لم يُربط أي مستند بهذا الجهاز بعد.';

  static const intakeDisabledTitle = 'إضافة المستندات غير مفعّلة';
  static const intakeDisabledBody =
      'لم يُفعّل مشغّل الخدمة استقبال الملفات بعد. لا يمكن رفع مستند حتى يُفعّل التخزين وفحص الملفات.';
  static const uploadHint =
      'أضف فاتورة أو ضمانًا أو دليلًا من الكاميرا أو الصور أو الملفات. يُفحص كل ملف قبل أن يصبح جاهزًا للربط.';

  // Upload
  static const add = 'إضافة مستند';
  static const uploadTitle = 'إضافة مستند';
  static const acceptedTypes =
      'المقبول: ملف PDF حتى 20 ميجابايت، أو صورة JPEG أو PNG حتى 15 ميجابايت.';
  static const pickCamera = 'تصوير بالكاميرا';
  static const pickGallery = 'اختيار صورة';
  static const pickFile = 'اختيار ملف';
  static const pickFailed =
      'تعذر فتح الملف. تحقق من السماح للتطبيق بالوصول إلى الكاميرا أو الصور، ثم حاول مجددًا.';
  static const problemEmpty = 'الملف فارغ.';
  static const problemUnsupported =
      'نوع الملف غير مقبول. المقبول: PDF أو صورة JPEG أو PNG.';
  static const problemTooLarge = 'الملف أكبر من الحد المسموح.';
  static const problemDamaged =
      'تعذرت قراءة الملف كصورة سليمة، لذلك لم يُجهَّز للرفع.';
  static const imageMetadataCleared =
      'فُحصت الصورة على جهازك وأُزيلت منها بيانات الموقع والكاميرا والتعليقات، إن وُجدت، قبل رفعها.';
  static const pdfAsIs =
      'ملف PDF يُرفع كما هو، وقد يحتوي بيانات مثل اسم من أنشأه.';
  static const documentTitle = 'اسم المستند';
  static const documentKind = 'نوع المستند';
  static const consent =
      'أوافق على حفظ هذا الملف في التخزين الخاص لبيتي وفحصه آليًا قبل إتاحته. لا يُشارك إلا بقرار مني.';
  static const consentRequired = 'يلزم الموافقة قبل الرفع.';
  static const scanNote =
      'لا يصبح المستند قابلًا للربط بجهاز أو ضمان حتى ينتهي فحصه.';
  static const upload = 'رفع المستند';
  static const uploading = 'جارٍ الرفع…';
  static const uploadedScanning = 'رُفع المستند وهو الآن قيد الفحص.';
  static const uploadOutcomeUnknown =
      'انقطع الاتصال قبل تأكيد الرفع، ولا نعرف إن وصل الملف. ارجع إلى قائمة المستندات: إن ظهر المستند «قيد الفحص» فقد وصل، فلا ترفعه مرة ثانية.';
  static const backToList = 'العودة إلى المستندات';
  static const contentUnavailable =
      'اضغط على مستند جاهز لعرض الصورة أو صفحات PDF وتكبيرها.';
  static const previewHint = 'يمكنك تكبير الصورة بإصبعين وتحريكها.';
  static const previewFailed = 'تعذر عرض الملف. تحقق من الاتصال وحاول مجددًا.';
  static const previewDenied =
      'الملف غير متاح لهذه الجلسة أو لم يعد لديك إذن لعرضه.';
  static const previewHidden =
      'أُخفي المستند. اضغط لإعادة فتحه والتحقق من صلاحية الوصول.';
  static const pdfOpenFailed =
      'تعذر فتح PDF. قد يكون الملف تالفًا أو محميًا بكلمة مرور. الملفات المحمية بكلمة مرور غير مدعومة حاليًا.';
  static const previousPage = 'الصفحة السابقة';
  static const nextPage = 'الصفحة التالية';
  static String pdfPage(int page, int total) => 'صفحة $page من $total';
  static const reloadPreview = 'إعادة فتح المستند';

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
