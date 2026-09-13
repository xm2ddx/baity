/// Arabic copy for reading an English invoice on the phone.
abstract final class InvoiceText {
  static const readInvoice = 'قراءة فاتورة إنجليزية';
  static const title = 'قراءة فاتورة';
  static const intro =
      'يقرأ الجوال نص الفاتورة الإنجليزية ويقترح المبلغ والتاريخ. الصورة ونصها لا يغادران جوالك.';
  static const limits =
      'يقرأ الحروف الإنجليزية فقط: الفواتير العربية والأرقام العربية (١٢٣) لا تُقرأ. راجع كل اقتراح قبل استخدامه.';
  static const camera = 'تصوير الفاتورة';
  static const gallery = 'من الصور';
  static const nothingRead =
      'لم يُقرأ نص من الصورة. صوّر الفاتورة بإضاءة جيدة ومن قرب ثم أعد المحاولة.';

  static const suggestions = 'اقتراحات تحتاج تأكيدك';
  static const amount = 'المبلغ';
  static const date = 'التاريخ';
  static const notFound = 'غير قادر على القراءة';
  static String readFrom(String line) => 'من السطر: $line';
  static const ambiguousDate =
      'التاريخ في الفاتورة يحتمل ترتيبين لليوم والشهر، فلن يُقترح. اختر التاريخ بنفسك.';
  static String otherCurrency(String currency) =>
      'المبلغ بعملة $currency، والمصروف بالريال؛ لن يُنقل تلقائيًا.';
  static const useSuggestions = 'استخدام المبلغ والتاريخ في المصروف';

  static const text = 'نص الفاتورة';
  static const original = 'الأصل (إنجليزي)';
  static const arabic = 'الترجمة (عربي)';
  static const translationHint =
      'ترجمة آلية للاطلاع فقط وقد تكون غير دقيقة؛ الأصل هو المرجع.';
  static const translationOffer =
      'لعرض الترجمة العربية ينزّل الجوال ملفات اللغة من Google مرة واحدة (حوالي 30 ميغابايت لكل لغة) على الواي فاي فقط. الترجمة نفسها تتم على جوالك.';
  static const downloadTranslation = 'تنزيل ملفات الترجمة على الواي فاي';
  static const translationNeedsWifi =
      'لم تُنزّل ملفات الترجمة. وصّل الجوال بالواي فاي ثم أعد المحاولة.';
}
