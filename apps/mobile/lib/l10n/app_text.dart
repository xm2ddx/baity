/// Single source for Arabic UI copy. One locale ships today, so a const class
/// keeps strings out of widgets without adding codegen; adding a second locale
/// is the trigger to move this file to ARB/gen-l10n (docs/PHASE_2_REVIEW.md).
abstract final class AppText {
  static const appName = 'بيتي';
  static const tagline = 'الملف الصحي والرقمي لمنزلك';
  static const aboutApp = 'عن التطبيق والتراخيص';
  static const licensesIntro =
      'يستخدم بيتي مكتبات وخطوطًا مفتوحة المصدر. يمكنك قراءة تراخيصها هنا دون تسجيل دخول أو اتصال بالإنترنت.';
  static const packageLicenses = 'تراخيص مكتبات التطبيق';
  static const packageLicensesHint = 'إشعارات التراخيص المضمّنة في هذه النسخة.';
  static const amiriLicense = 'ترخيص خط Amiri';
  static const amiriLicenseHint =
      'الخط المستخدم في تقارير PDF العربية — SIL Open Font License 1.1.';
  static const licenseUnavailable =
      'تعذر تحميل نص الترخيص المضمّن. حاول مجددًا.';

  // Sign in
  static const signInTitle = 'ابدأ سجل منزلك';
  static const signInConfirmTitle = 'تأكيد البريد';
  static const signInIntro =
      'ادخل بأمان برمز يصلك إلى بريدك. يمكنك تسجيل منزلك دون عنوان أو موقع جغرافي.';
  static const email = 'البريد الإلكتروني';
  static const codeSent =
      'إن أمكن إرسال الرمز فسيصلك خلال قليل. لا تشاركه مع أي شخص.';
  static const verificationCode = 'رمز التحقق';
  static const sendCode = 'إرسال رمز الدخول';
  static const confirmAndEnter = 'تأكيد والدخول';
  static const resendCode = 'إعادة إرسال الرمز';
  static const verifying = 'جارٍ التحقق…';
  static const signOut = 'تسجيل الخروج';

  // Homes
  static const homesTitle = 'منازلي';
  static const inventoryIntro =
      'أجهزتك مرتبة حسب الغرفة. افتح الجهاز لمتابعة بياناته وضمانه وسجل صيانته.';
  static const dashboardIntro =
      'تابع احتياجات منزلك، واحتفظ بتفاصيله وسجلاته في مكان واحد.';
  static const homeRecord = 'سجل منزلك';
  static const homesWelcome = 'تفاصيل منزلك،\nفي مكان واحد.';
  static const homesWelcomeBody =
      'رتّب أجهزة المنزل ووثائقه، وتابع الصيانة والمعاينات من سجل واحد.';
  static const homesOpenHint = 'اختر منزلًا للمتابعة إلى سجله.';
  static const openHomeRecord = 'فتح سجل المنزل';
  static String homesCount(int count) => 'عدد المنازل: $count';
  static const homesEmptyTitle = 'لا يوجد منزل بعد';
  static const homesEmptyBody =
      'أضف منزلك لتبدأ بتسجيل الغرف والأجهزة والضمانات. الاسم وحده يكفي.';
  static const addHome = 'إضافة منزل';
  static const homeName = 'اسم المنزل';
  static const homeNameHint = 'مثال: منزلي، فيلا الرياض';
  static const tenure = 'علاقتك بالمنزل';
  static const tenureOwner = 'مالك';
  static const tenureTenant = 'مستأجر';
  static const tenureOther = 'أخرى';
  static const rename = 'تعديل الاسم';
  static const save = 'حفظ';
  static const cancel = 'إلغاء';
  static const retry = 'إعادة المحاولة';
  static const refresh = 'تحديث';
  static const joinHome = 'الانضمام برمز دعوة';
  static const inviteToken = 'رمز الدعوة';
  static const join = 'انضمام';

  // Roles
  static const roleOwner = 'مالك';
  static const roleAdmin = 'مسؤول';
  static const roleMember = 'فرد من الأسرة';
  static const roleViewer = 'مشاهدة فقط';
  static const roleUnknown = 'دور غير معروف';

  // Members and invitations
  static const household = 'أفراد المنزل';
  static const householdScopeNote =
      'القائمة الكاملة تظهر للمالك والمسؤول فقط؛ بقية الأدوار ترى نفسها.';
  static const noName = 'بدون اسم';
  static const invite = 'دعوة عضو';
  static const inviteEmail = 'بريد المدعو';
  static const inviteRole = 'الدور';
  static const invitations = 'الدعوات';
  static const noInvitations = 'لا توجد دعوات.';
  static const inviteCreatedTitle = 'رمز الدعوة جاهز';
  static const inviteCreatedBody =
      'شارك الرمز عبر قناة تثق بها. لن نعرضه مرة أخرى، ولا يُقبل إلا من البريد الذي حددته.';
  static const copy = 'نسخ';
  static const copied = 'تم النسخ.';
  static const revoke = 'إلغاء الوصول';
  static const revokeInvitation = 'إلغاء الدعوة';
  static const invitePending = 'بانتظار القبول';
  static const inviteAccepted = 'مقبولة';
  static const inviteExpired = 'منتهية';
  static const inviteRevoked = 'ملغاة';

  // Sensitive operations
  static const dangerZone = 'عمليات حساسة';
  static const deleteHome = 'حذف المنزل';
  static const deleteHomeWarning =
      'الحذف يزيل سجل المنزل وعضوياته. لا تراجع بعد اكتمال الحذف.';
  static const transferOwnership = 'نقل الملكية';
  static const transferOwnershipWarning =
      'النقل يحتاج قبول الطرف الآخر أولًا، وتفقد أنت الوصول بعد إتمامه.';
  static const acceptOwnership = 'قبول الملكية المنقولة';
  static const reauthTitle = 'تأكيد الهوية';
  static const reauthBody =
      'هذه عملية حساسة. سنرسل رمزًا جديدًا إلى بريدك، وصلاحيته خمس دقائق.';
  static const reauthSend = 'إرسال رمز التأكيد';
  static const reauthConfirm = 'تأكيد ومتابعة';
  static const confirm = 'تأكيد';

  // Inventory: rooms and assets
  static const inventory = 'الغرف والأجهزة';
  static const rooms = 'الغرف';
  static const manageRooms = 'إدارة الغرف';
  static const addRoom = 'إضافة غرفة';
  static const roomName = 'اسم الغرفة';
  static const roomNameHint = 'مثال: الصالة، المطبخ';
  static const floorLabel = 'الدور (اختياري)';
  static const floorHint = 'مثال: الدور الأرضي';
  static const deleteRoom = 'حذف الغرفة';
  static const roomNotEmpty =
      'الغرفة تحتوي أجهزة. انقلها أولًا ثم احذف الغرفة.';
  static const allRooms = 'كل الأجهزة';
  static const withoutRoom = 'بدون غرفة';
  static const roomsEmpty = 'لا توجد غرف بعد. أضف غرفة لتنظيم الأجهزة.';
  static const assetCountLabel = 'عدد الأجهزة';

  static const assets = 'الأجهزة';
  static const addAsset = 'إضافة جهاز';
  static const assetName = 'اسم الجهاز';
  static const assetNameHint = 'مثال: مكيف الصالة';
  static const assetCategory = 'النوع';
  static const assetsEmptyTitle = 'لا توجد أجهزة بعد';
  static const assetsEmptyBody =
      'سجّل أول جهاز: النوع والاسم يكفيان للبدء، وأضف الرقم التسلسلي والضمان لاحقًا.';
  static const brand = 'الشركة المصنعة';
  static const model = 'الموديل';
  static const purchaseDate = 'تاريخ الشراء';
  static const purchaseDateFuture = 'تاريخ الشراء لا يكون في المستقبل.';
  static const pickDate = 'اختيار التاريخ';
  static const notRecorded = 'غير مسجل';
  static const editAsset = 'تعديل بيانات الجهاز';

  static const conditionLabel = 'الحالة';
  static const conditionGood = 'جيدة';
  static const conditionFair = 'مقبولة';
  static const conditionPoor = 'تحتاج صيانة';
  static const conditionUnknown = 'غير معروفة';
  static const lifecycleActive = 'قيد الاستخدام';
  static const lifecycleReplaced = 'مُستبدل';
  static const lifecycleRetired = 'خارج الخدمة';

  static const identifiers = 'المعرّفات';
  static const identifiersNote =
      'الرقم التسلسلي بيانات خاصة بممتلكاتك: لا يظهر لدور المشاهدة ولا يُستخدم في أي رابط.';
  static const addIdentifier = 'إضافة معرّف';
  static const identifierKind = 'النوع';
  static const identifierSerial = 'رقم تسلسلي';
  static const identifierBarcode = 'باركود';
  static const identifierOther = 'آخر';
  static const identifierValue = 'القيمة';
  static const identifierDuplicate =
      'هذه القيمة مسجلة على جهاز آخر في هذا المنزل. تحقق منها — حفظناها كما أدخلتها.';
  static const noIdentifiers = 'لا توجد معرّفات مسجلة.';

  static const properties = 'تفاصيل إضافية';
  static const propertiesEmpty = 'لا توجد تفاصيل إضافية لهذا النوع.';
  static const saveProperties = 'حفظ التفاصيل';

  static const replaceAsset = 'تسجيل استبدال';
  static const replaceAssetHint = 'اختر الجهاز الجديد الذي حلّ محل هذا الجهاز.';
  static const retireAsset = 'إخراج من الخدمة';
  static const deleteAsset = 'حذف الجهاز';
  static const deleteAssetWarning =
      'الحذف يزيل سجل الجهاز ومعرّفاته. لا تراجع بعده.';
  static const assetReferenced = 'لا يمكن حذف جهاز مسجّل كبديل لجهاز آخر.';
  static const viewerScopeNotice =
      'تعرض لك الأجهزة التي شاركها معك المالك فقط، وبدون الأرقام التسلسلية أو الوثائق.';

  // States
  static const loading = 'جارٍ التحميل…';
  static const configurationMissing =
      'إعداد الاتصال بالخدمة غير مكتمل. شغّل التطبيق مع SUPABASE_URL و SUPABASE_PUBLISHABLE_KEY.';
}
