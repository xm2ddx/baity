/// Arabic copy for the home health score.
///
/// Every phrase here is chosen against one rule: the number explains itself and
/// never reassures. There is no "منزلك آمن" in this file, and there never will
/// be one, because a score cannot certify safety (§8).
abstract final class HealthText {
  static const title = 'صحة المنزل';
  static const overviewIntro =
      'رقم يشرح نفسه: كل جزء منه يوضح وزنه وما ينقصه من بيانات. ليس شهادة سلامة.';
  static const outOf = 'من 100';

  static const notComputed = 'لم تُحسب بعد';
  static const notComputedBody =
      'احسب صحة المنزل لترى ما ينقص سجلّك. الحساب يتم على الخادم بمعادلة ثابتة، لا بتقدير ذكي.';
  static const insufficient = 'لا يمكن التقييم بعد';
  static const insufficientBody =
      'البيانات المسجلة أقل من الحد الذي يسمح برقم له معنى. الرقم الناقص أسوأ من عدمه، فلا نعرض تقديرًا.';
  static const partial = 'تقييم جزئي';
  static String coverage(int percent) => 'تغطية البيانات $percent٪';
  static String computedOn(String date) => 'حُسبت في $date';
  static const stale = 'تغيّرت بيانات المنزل بعد هذا الحساب';
  static const recompute = 'إعادة الحساب';
  static const details = 'تفاصيل الحساب';
  static const formulaVersion = 'إصدار المعادلة';

  static const notSafetyCertificate =
      'هذا الرقم يقيس اكتمال سجلّك وانضباط صيانتك، وليس شهادة سلامة ولا تقييمًا فنيًا للأجهزة.';
  static const weightLabel = 'الوزن';
  static const notMeasured = 'لا بيانات تُقاس';
  static const notMeasuredNote =
      'وزن هذا المكوّن أُسقط من الحساب ولم يُحتسب نجاحًا.';
  static String missingCount(int count) => 'ينقص $count عنصرًا';

  // Component names
  static const componentAssetCondition = 'حالة الأجهزة';
  static const componentMaintenance = 'انضباط الصيانة';
  static const componentWarranty = 'توثيق الضمانات';
  static const componentSafety = 'فحوص السلامة';
  static const componentCriticalAlerts = 'التنبيهات الحرجة';
  static const componentDocumentation = 'اكتمال المستندات';
  static const componentUnknown = 'مكوّن غير معروف';

  // Reason codes
  static const reasonConditionUnknown = 'أجهزة لم تُسجَّل حالتها.';
  static const reasonNoEligibleTasks = 'لا مهام صيانة ضمن آخر 90 يومًا.';
  static const reasonOpenTasks = 'مهام ما زالت مفتوحة ضمن النافذة.';
  static const reasonWarrantyUnknown =
      'أجهزة لا نعرف وضع ضمانها. تسجيل «لا يوجد ضمان» إجابة كاملة أيضًا.';
  static const reasonNoSafetyTasks =
      'لم تُضف فحوص سلامة. الغياب ليس نجاحًا، لذلك أُسقط وزن هذا المكوّن.';
  static const reasonAlertingNotImplemented =
      'نظام التنبيهات لم يُنفَّذ بعد، فلا تنبيهات حرجة لتُحتسب. العلامة الكاملة هنا ليست إقرارًا بالسلامة.';
  static const reasonNoDocument =
      'أجهزة بلا فاتورة أو دليل أو وثيقة ضمان مرتبطة.';
  static const reasonUnknown = 'سبب غير معروف في هذا الإصدار.';
}
