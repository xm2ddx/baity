/// Arabic copy for the household ledger.
abstract final class ExpenseText {
  static const title = 'المصروفات';
  static const overviewIntro =
      'ما دفعته على منزلك وأجهزته، مع مجموع لكل عملة على حدة.';
  static const assetExpenses = 'مصروفات الجهاز';
  static const emptyTitle = 'لا توجد مصروفات مسجلة';
  static const emptyBody =
      'سجّل ما تدفعه على الصيانة والشراء والإصلاح، ليصبح لديك تاريخ حقيقي لتكلفة منزلك.';

  static const add = 'تسجيل مصروف';
  static const edit = 'تعديل';
  static const remove = 'حذف';
  static const removeWarning =
      'حذف المصروف يزيله من تاريخ التكلفة. لا تراجع بعده.';
  static const amount = 'المبلغ';
  static const amountHint = 'مثال: 450.00';
  static const amountInvalid = 'أدخل مبلغًا صحيحًا بأرقام إنجليزية، مثل 450.00';
  static const amountPrecision = 'عدد الخانات العشرية أكثر مما تسمح به العملة.';
  static const currency = 'العملة';
  static const occurredOn = 'تاريخ الصرف';
  static const occurredInFuture = 'لا يمكن تسجيل مصروف بتاريخ في المستقبل.';
  static const kind = 'النوع';
  static const notes = 'ملاحظات (اختياري)';

  static const kindPurchase = 'شراء';
  static const kindInstallation = 'تركيب';
  static const kindMaintenance = 'صيانة';
  static const kindRepair = 'إصلاح';
  static const kindReplacement = 'استبدال';
  static const kindRefund = 'استرجاع';
  static const kindOther = 'أخرى';
  static const kindUnknown = 'نوع غير معروف';

  static const totals = 'الإجماليات';
  static const totalsPerCurrency =
      'تُعرض الإجماليات لكل عملة على حدة. لا نجمع عملتين دون سعر صرف موثق بتاريخه.';
  static const refundSeparate =
      'الاسترجاع يُعرض في سطر مستقل ولا يُطرح تلقائيًا، حتى يبقى ما صُرف وما عاد ظاهرين.';
  static String entries(int count) => '$count عملية';
  static const linkedToMaintenance = 'مرتبط بعملية صيانة';
}
