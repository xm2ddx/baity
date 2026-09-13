/// Arabic copy for deleting an account.
abstract final class AccountText {
  static const deleteAccount = 'حذف الحساب';
  static const intro =
      'يُحذف حسابك وكل ما يخصه نهائيًا بعد 30 يومًا. خلال هذه المدة يمكنك التراجع بتسجيل الدخول.';
  static const whatHappens = 'ما الذي سيحدث';
  static const lockNow =
      'يُقفل الحساب فورًا: لن تستطيع استخدام التطبيق حتى تتراجع عن الحذف.';
  static const finalAfter =
      'بعد 30 يومًا يُحذف الحساب نهائيًا، ولا يمكن استرجاعه.';
  static const backupsNote =
      'قد تبقى نسخ احتياطية مشفّرة على الخادم مدة محدودة قبل أن تنتهي صلاحيتها.';
  static const blockedTitle = 'منازل يجب نقل ملكيتها أولًا';
  static const blockedBody =
      'هذه المنازل فيها أعضاء آخرون. انقل ملكيتها لأحدهم من صفحة المنزل، ثم عد لحذف الحساب.';
  static const deletedTitle = 'منازل تُحذف مع الحساب';
  static const deletedBody =
      'تملكها وحدك، فتُحذف بكل غرفها وأجهزتها ووثائقها وصورها في نهاية المدة.';
  static const noOwnedHomes =
      'لا تملك منازل؛ تُحذف عضويتك في منازل الآخرين فقط.';
  static const understand = 'فهمت أن الحذف يصبح نهائيًا بعد 30 يومًا.';
  static const continueWithCode = 'متابعة برمز التأكيد';
  static String scheduled(String date) =>
      'جُدول حذف حسابك في $date. سيُسجَّل خروجك الآن.';

  // Pending screen after signing in to a scheduled account.
  static const pendingTitle = 'حسابك مجدول للحذف';
  static String pendingBody(String date) =>
      'سيُحذف حسابك نهائيًا في $date. يمكنك التراجع قبل هذا التاريخ.';
  static const cancelDeletion = 'التراجع عن حذف الحساب';
  static const cancelled = 'أُلغي حذف الحساب.';
  static const statusUnavailable =
      'تعذر التحقق من حالة حسابك. تحقق من الإنترنت ثم أعد المحاولة.';
}
