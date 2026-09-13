abstract final class WarrantyText {
  static const title = 'الضمانات';
  static const overviewIntro =
      'ما سجّلته عن ضمان هذا الجهاز والوثائق المرفقة به. السجل ليس تأكيدًا من الشركة المصنّعة.';
  static const add = 'إضافة ضمان';
  static const edit = 'تعديل الضمان';
  static const empty = 'لا توجد ضمانات مسجلة لهذا الجهاز.';
  static const emptyHint =
      'عدم وجود سجل لا يعني أن الجهاز بلا ضمان. أضف المعلومات التي تعرفها فقط.';
  static const scope = 'ما الذي يغطيه الضمان؟';
  static const provider = 'جهة الضمان (اختياري)';
  static const term = 'مدة الضمان';
  static const fixed = 'ينتهي بتاريخ محدد';
  static const lifetime = 'مدى الحياة حسب شروط الجهة';
  static const unknown = 'المدة غير معروفة';
  static const unsupported = 'نوع غير مدعوم في هذا الإصدار';
  static const start = 'تاريخ البداية (اختياري)';
  static const end = 'تاريخ النهاية';
  static const dateHint = 'YYYY-MM-DD — مثال: 2028-09-12';
  static const notes = 'شروط واستثناءات التغطية (اختياري)';
  static const contact = 'طريقة التواصل للمطالبة (اختياري)';
  static const confirmed = 'راجعت هذه المعلومات وأؤكد صحتها';
  static const manualHint =
      'هذا سجل يدوي. تأكيدك لا يعني أن الشركة تحققت من الضمان.';
  static const userVerified = 'أكدها المستخدم';
  static const unverified = 'لم يؤكدها المستخدم';
  static const unknownVerification = 'حالة التحقق غير معروفة';
  static const remove = 'حذف الضمان';
  static const deleteHint =
      'سيُحذف هذا السجل. إذا انتهت التغطية، يمكنك الاحتفاظ به ضمن تاريخ الجهاز.';

  // Evidence
  static const evidence = 'دليل الضمان';
  static const evidenceEmpty = 'لا يوجد دليل مرفق بهذا السجل.';
  static const evidenceNotVerification =
      'المستند المرفق يوثّق مصدر ما أدخلته، ولا يعني أن الشركة أكدت التغطية.';
  static const evidenceInvalidation =
      'تعديل بيانات الضمان بعد الإرفاق يلغي ارتباط الدليل تلقائيًا، لأن المصدر لم يعد يطابق ما هو مسجل.';
  static const evidenceAttach = 'إرفاق مستند كدليل';
  static const evidenceNoCandidates =
      'لا توجد مستندات جاهزة للإرفاق. المستند قيد الفحص لا يُرفق قبل اكتمال فحصه.';
  static const evidenceLocator = 'موضع المعلومة في المستند (اختياري)';
  static const evidenceLocatorHint = 'مثال: صفحة 2، بند التغطية';
  static const evidenceAttached = 'أُرفق الدليل. أعيد تحميل السجل من الخادم.';
}
