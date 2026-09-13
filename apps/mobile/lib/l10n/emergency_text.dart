/// Arabic copy for a home's emergency record.
abstract final class EmergencyText {
  static const title = 'معلومات الطوارئ';
  static const tileSubtitle =
      'مفتاح الكهرباء، محبس الماء، الطفايات، وجهات الاتصال';

  // No emergency numbers are hard-coded: a home records a timezone, not a
  // country, and a wrong number in an emergency is worse than none.
  static const immediateDanger =
      'في خطر فوري، اتصل برقم الطوارئ المحلي أولًا. هذه الصفحة معلومات مرجعية ولا تتصل بأحد.';
  static const notAvailableForRole =
      'معلومات الطوارئ غير متاحة لدورك في هذا المنزل.';

  static const locations = 'مواقع مهمة';
  static const editInformation = 'تعديل المعلومات';
  static const emptyTitle = 'لم تُسجَّل معلومات الطوارئ بعد';
  static const emptyBody =
      'سجّل مكان مفتاح الكهرباء الرئيسي ومحبس الماء والطفايات، ليجدها أهل البيت بسرعة وقت الحاجة.';
  static const notRecorded = 'غير مسجل';

  static const mainBreaker = 'مفتاح الكهرباء الرئيسي';
  static const mainBreakerHint = 'مثال: خلف باب المطبخ';
  static const waterShutoff = 'محبس الماء الرئيسي';
  static const extinguishers = 'طفايات الحريق';
  static const extinguishersHelper = 'موقع في كل سطر، حتى 10 مواقع.';
  static const smokeAlarms = 'كواشف الدخان';
  static const smokeAlarmsHelper = 'موقع في كل سطر، حتى 20 موقعًا.';
  static const locationsInvalid =
      'تكرر موقع، أو زاد موقع عن 120 حرفًا، أو تجاوزت العدد المسموح.';
  static const instructions = 'تعليمات إضافية';

  static const insurance = 'وثيقة التأمين';
  static const insuranceLinked = 'وثيقة تأمين مرتبطة بهذا المنزل.';
  static const insuranceNone = 'لا توجد وثيقة تأمين مرتبطة.';
  static const insuranceRestricted =
      'توجد وثيقة تأمين مرتبطة، لكن ليس لديك صلاحية عرضها.';
  static const insuranceKeptNote =
      'ربط وثيقة التأمين يبقى كما هو عند الحفظ. اختيار وثيقة من هذه الشاشة غير متاح بعد.';

  static const contacts = 'جهات الاتصال';
  static const noContacts = 'لا توجد جهات اتصال مسجلة.';
  static const addContact = 'إضافة جهة اتصال';
  static const editContact = 'تعديل جهة الاتصال';
  static const deleteContact = 'حذف جهة الاتصال';
  static const deleteWarning =
      'ستُحذف جهة الاتصال من معلومات الطوارئ لكل أهل المنزل.';
  static const contactName = 'الاسم';
  static const contactNameRequired = 'أدخل اسمًا.';
  static const contactPhone = 'رقم الهاتف';
  static const contactPhoneHelper =
      'أرقام فقط، مع + اختيارية في البداية. المسافات والشرطات مقبولة.';
  static const contactPhoneInvalid = 'رقم غير صالح: من 3 إلى 15 رقمًا.';
  static const contactKind = 'النوع';
  static const noPhoneSync =
      'جهات الاتصال هنا ما تكتبه أنت فقط؛ لا تُستورد من هاتفك.';
  static const needsConnection =
      'هذه الصفحة تحتاج اتصالًا بالإنترنت، ما لم تحفظ نسخة بدون إنترنت على هذا الجوال.';

  static const kindEmergencyService = 'جهة طوارئ';
  static const kindFamily = 'العائلة';
  static const kindNeighbor = 'جار';
  static const kindLandlord = 'المالك أو المؤجر';
  static const kindBuildingManagement = 'إدارة المبنى';
  static const kindUtility = 'خدمات الكهرباء أو الماء أو الغاز';
  static const kindTechnician = 'فني';
  static const kindOther = 'أخرى';
  static const kindUnknown = 'نوع غير معروف';

  // Offline copy
  static const offlineTitle = 'نسخة بدون إنترنت على هذا الجوال';
  static const offlineOffBody = 'احفظ نسخة مشفّرة تقرؤها وقت انقطاع الإنترنت.';
  static const offlineOnBody =
      'محفوظة ومشفّرة على هذا الجوال، وتُحدَّث كل مرة تفتح الصفحة وأنت متصل.';
  static const offlineConsentTitle = 'حفظ نسخة بدون إنترنت؟';
  static const offlineConsentBody =
      'ستُحفظ نسخة مشفّرة من معلومات الطوارئ وجهات الاتصال على هذا الجوال فقط.\n\n'
      '• تُقرأ دون إنترنت لمدة 24 ساعة من آخر تحديث.\n'
      '• تُقفل إذا أُعيد تشغيل الجوال، حتى يتصل بالإنترنت.\n'
      '• إذا سُحبت صلاحيتك، تبقى على الجوال حتى يتصل ثم تُحذف.\n'
      '• تُحذف عند تسجيل الخروج أو إيقاف هذا الخيار.';
  static const offlineConsentConfirm = 'حفظ النسخة';
  static String offlineBanner(String savedAt) =>
      'لا يوجد اتصال. تعرض نسخة محفوظة على جهازك من $savedAt، وقد تكون قديمة. التعديل غير متاح حتى تتصل.';
  static const offlineLockedRestarted =
      'توجد نسخة محفوظة، لكنها أُقفلت لأن الجوال أُعيد تشغيله. اتصل بالإنترنت لتحديثها.';
  static const offlineLockedExpired =
      'توجد نسخة محفوظة، لكن مضى أكثر من 24 ساعة على آخر تحديث لها فأُقفلت. اتصل بالإنترنت لتحديثها.';
  static const offlineLockedUnavailable =
      'توجد نسخة محفوظة، لكن تعذر التحقق من مدتها على هذا الجهاز.';
  static const offlineUnsupported =
      'النسخة بدون إنترنت متاحة حاليًا على أجهزة Android فقط.';
  static const offlineSaveFailed = 'تعذر حفظ النسخة على هذا الجوال.';
  static const offlineRemoveFailed =
      'تعذر حذف النسخة من هذا الجوال. حاول مرة أخرى.';
}
