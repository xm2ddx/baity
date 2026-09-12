# Privacy design inventory — internal draft

هذه مواصفة داخلية لا سياسة منشورة ولا رأي قانوني. يراجع المشغل المختار الأغراض والأساس النظامي والإقامة والنقل والاحتفاظ وفق [مركز معرفة سدايا](https://dgp.sdaia.gov.sa/wps/portal/pdp/knowledgecenter/) و[اللائحة التنفيذية](https://dgp.sdaia.gov.sa/wps/portal/pdp/knowledgecenter/details/PDPL2/). لا ندعي امتثال PDPL قبل مطابقة السلوك والعقود والمراجعة المختصة.

## جرد البيانات

كل مدد الجدول **اقتراحات منتج** تحتاج اعتماد المشغل ومراجعة قانونية قبل الإنتاج؛ ليست مددًا مفروضة بالنظام. لا يوجد جمع فعلي في PHASE 0/1.

| Field/category | الغرض | أساس تشغيلي/نظامي للمراجعة | احتفاظ مقترح وحذف | Processor |
| --- | --- | --- | --- | --- |
| Auth email/provider ID/session | دخول وحماية الحساب | تقديم الخدمة/أمن؛ يراجع الأساس الملائم | حتى حذف الحساب، sessions revoke فورًا | Supabase Auth + SMTP/OAuth المختار |
| display_name/locale/timezone | تجربة المستخدم والمواعيد | تقديم الخدمة | حتى حذف الحساب | Supabase |
| home name/tenure/rooms | تنظيم السجل | تقديم الخدمة | حتى حذف المنزل، purge completion target 7d | Supabase |
| brand/model/serial/condition | تعريف الأصل وصيانته | تقديم الخدمة؛ serial خاص | حتى حذف الأصل/المنزل؛ لا global analytics | Supabase |
| invoices/contracts/contact/amount | ضمان وإثبات ومصروفات | طلب المستخدم؛ يتضمن بيانات أطراف أخرى | حتى حذف الوثيقة/المنزل؛ offline off | Supabase Storage؛ scan worker |
| inspection originals/notes/meters | تقرير توثيقي | طلب المستخدم؛ اختيار حفظ الأصل | يحتفظ المستخدم حتى الحذف؛ derivative منفصل | Storage/isolated worker |
| EXIF/GPS incidental | لا غرض افتراضي للواجهة | لا استخراج للموقع؛ الأصل optional | إزالة من المشتقات؛ الأصل خاص حتى حذفه | worker؛ لا analytics |
| emergency phone/location descriptions | معلومات وقت الانقطاع | اختيار المستخدم؛ بلا جهات اتصال تلقائية | حتى حذف المنزل/cache choice | Supabase؛ جهاز مشفر |
| OCR candidates/value/source | تسريع إدخال حقول محددة | طلب صريح وvendor notice؛ مراجعة أساس المعالجة | rejected/raw transient ≤24h؛ accepted provenance ضمن السجل | لم يختر، flag off |
| diagnostic question/context | فرز أولي آمن | opt-in لغرض محدد | transient ≤24h؛ history اختياري منفصل لاحقًا | لم يختر، flag off |
| device push token/preferences | تنبيه عام | إذن OS وتفضيلات المستخدم | revoke عند logout؛ inactive tokens 90d purge | APNs/FCM لاحقًا |
| support consent/reason/scope | دعم محدود | موافقة صريحة محددة | grant صالح ≤24h؛ audit 90d مقترح | فريق مخول، لا default content |
| audit actor/resource/correlation | أمن وسجل أعمال | أمن/تشغيل؛ مراجعة الأساس | 90d مقترح؛ pseudonymize عند الحذف ما لم التزام موثق | DB + archive منفصل |
| metrics/error code/latency | صحة وتكلفة النظام | تشغيل وأمن | raw metrics 30d ثم aggregates بلا هوية | مزود مراقبة لم يختر |
| exports/temp/quarantine | استجابة طلب/فحص | نفس غرض الأصل | export وrejected temp ≤24h؛ jobs معلقة ≤7d قبل معالجة | private worker/storage |
| encrypted backups/deletion ledger | استعادة ومنع إحياء محذوف | استمرارية؛ مراجعة retention | backup ≤30d مقترح؛ ledger يغطي أقدم نسخة وretry ثم يحذف | مزود مستقل لم يختر |

## الإفصاح والموافقة

لا address ولا precise geolocation مطلوبين، ولا جمع contacts أو advertising IDs أو training data. قد يظهر عنوان داخل فاتورة؛ لا نستخرج إلا brand/model/serial/purchase date/price/seller إذا طلب المستخدم. credentials/payment card/tax ID غير مطلوبة للاستخراج. بيانات المستند قد تمر بعامل scan؛ لا تُرسل لمزود AI إلا عند الطلب وبعد الإفصاح عن الغرض والمزود والمنطقة والاحتفاظ.

consent events تحتفظ policy_version والغرض والوقت والسحب. رفض OCR لا يمنع manual. سحب consent يوقف jobs الجديدة ويلغي الجاري حيث يمكن قبل side effect؛ لا وعد باسترجاع بيانات processed بالفعل، ويطبق deletion لدى processor وفق عقده. privacy policy النهائية تنشأ من inventory الفعلي واختبار الشبكة لا من قائمة ميزات مستقبلية.

## النقل والأطراف الثالثة

hosting region لا يختار تلقائيًا من latency؛ [مناطق Supabase](https://supabase.com/docs/guides/platform/regions) مرجع لتقييم التوفر وقت التجهيز، لا إثبات إقامة سعودية. سجل DPA/subprocessors/support access/backup region/SMTP/push/OCR/AI قبل production. إن لم تثبت ملاءمة النقل، بيانات مصطنعة فقط حتى حل القرار. لا دعوى عامة بأن كل البيانات تبقى داخل المملكة.

## حقوق المستخدم والسحب والحذف

داخل الإعدادات: بيانات الحساب، consent، notifications، الأجهزة والجلسات، export، delete. export asynchronous scoped وreauth للحساس، رابط تحميل مؤقت authenticated؛ لا بريد برابط عام دائم. deletion يوضح active حذف ثم purge/backup expiry حسب policy؛ لا «حذف فوري من كل نسخة» بينما النسخ موجودة. [DATABASE](DATABASE.md) و[BACKUP_RESTORE](BACKUP_RESTORE.md) يعرفان سير العمل.

الملكية المشتركة تتطلب فصل حق المستخدم في حذف هويته عن تاريخ أنشأه للمنزل؛ تزال النسبة الشخصية وفق مراجعة retention ولا يحذف منزل يملكه شخص آخر تلقائيًا. لا يتم transfer جميع الفواتير الشخصية تلقائيًا عند البيع؛ selected/redacted export فقط. التقرير «تقرير توثيقي من التطبيق» دون صفة اعتماد قانوني.

## المتاجر والإثبات

قبل النشر: طابق traffic وSDK inventory مع [Apple App Privacy](https://developer.apple.com/app-store/app-privacy-details/) و[Google Data Safety](https://support.google.com/googleplay/android-developer/answer/10787469). لا نملأ disclosures وكأن vendors حُسمت. افتح release gate إذا ظهر collector جديد أو تغيرت الوجهات/retention. فحص سجلات crash يمنع email/phone/address/serial/signed URLs/document contents.
