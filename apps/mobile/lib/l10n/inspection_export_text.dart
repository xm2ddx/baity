/// Arabic copy for exporting a closed inspection report as JSON or PDF.
abstract final class InspectionExportText {
  // Export screen
  static const title = 'تصدير المعاينة';
  static const formatTitle = 'صيغة الملف';
  static const formatPdf = 'PDF للقراءة والطباعة';
  static const formatJson = 'JSON للأنظمة الأخرى';
  static const pdfBuiltOnDevice =
      'يُنشأ ملف PDF على جهازك من نفس النسخة المختارة، ويتضمن ما يتضمنه ملف JSON فقط، بدون الصور نفسها.';
  static const savedJson = 'حُفظ ملف JSON في المكان الذي اخترته.';
  static const savedPdf = 'حُفظ ملف PDF في المكان الذي اخترته.';
  static const tooLargeForPdf =
      'النسخة المختارة أكبر من أن تُجمع في ملف PDF واحد. اختر عناصر أقل أو صدّرها بصيغة JSON.';

  // PDF document
  static const appName = 'بيتي';
  static const pdfLabel = 'تقرير توثيقي من التطبيق';
  static const reportDetails = 'بيانات التقرير';
  static const home = 'المنزل';
  static const reportKind = 'نوع المعاينة';
  static const reportState = 'حالة التقرير';
  static const reportId = 'رقم التقرير';
  static const revision = 'رقم الإصدار';
  static const createdAt = 'بدأت المعاينة';
  static const finalizedAt = 'أُغلق التقرير (وقت استلام الخادم)';
  static const correctsReport = 'تصحيح للتقرير رقم';
  static const homeTimezone = 'المنطقة الزمنية للمنزل';
  static const timesInUtc =
      'كل الأوقات في هذا الملف بالتوقيت العالمي (UTC) كما سجلها الخادم.';

  static const scope = 'نطاق هذه النسخة';
  static const includedItems = 'العناصر المضمّنة';
  static const omittedItems = 'عناصر في التقرير لم تُضمَّن في هذه النسخة';
  static const notInspectedItems = 'عناصر مضمّنة لم تُفحص';
  static const notesIncluded = 'الملاحظات المكتوبة: مضمّنة';
  static const notesExcluded = 'الملاحظات المكتوبة: غير مضمّنة';
  static const mediaIncluded = 'سجل الصور وبصماتها: مضمّن';
  static const mediaExcluded = 'سجل الصور وبصماتها: غير مضمّن';
  static const filesNotIncluded =
      'ملفات الصور نفسها وهوية منشئ التقرير غير مضمّنة في هذا الملف.';

  static const photoCount = 'عدد الصور';
  static const noNotes = 'لا توجد';
  static const noPhotos = 'لا توجد صور لهذا العنصر.';
  static const photoReceived = 'وصلت إلى الخادم';
  static const photoFingerprint = 'بصمة SHA-256';
  static const exportedAt = 'وقت إنشاء النسخة';
  static const pageLabel = 'صفحة';
}
