# بيتي — المخطط الكامل (Blueprint)

الإصدار 1.0 — 2026-09-14. يجمع هذا الملف في مكان واحد: تحليل المشروع، وسير عمل التطبيق، وهوية البراند، والمكونات، والحالات، والأخطاء، وتوثيق الـAPI، والأنميشن، وخطة ما بعد 1000 مستخدم، والاقتراحات.

**مصدر كل رقم هنا هو الكود نفسه عند كتابة الملف.** قائمة الدوال والجداول والأخطاء مولّدة من قاعدة بيانات حقيقية بعد تطبيق كل الترحيلات (`npm run api:catalogue`)، وقسم «التحقق» في آخر الملف يسجل نتيجة ثلاث دورات تأكد.

المحتويات:
1. [ملخص تنفيذي](#1-ملخص-تنفيذي)
2. [تحليل المشروع](#2-تحليل-المشروع)
3. [سير عمل التطبيق](#3-سير-عمل-التطبيق)
4. [هوية البراند](#4-هوية-البراند)
5. [المكونات](#5-المكونات)
6. [الحالات](#6-الحالات)
7. [الأخطاء](#7-الأخطاء)
8. [توثيق الـAPI](#8-توثيق-الـapi)
9. [الأنميشن](#9-الأنميشن)
10. [خطة ما بعد 1000 مستخدم](#10-خطة-ما-بعد-1000-مستخدم)
11. [اقتراحات لتحسين الإنتاجية والتطبيق](#11-اقتراحات-لتحسين-الإنتاجية-والتطبيق)
12. [العمل في VS Code](#12-العمل-في-vs-code)
13. [التحقق](#13-التحقق)

---

## 1. ملخص تنفيذي

«بيتي» سجل رقمي للمنزل باللغة العربية: الغرف والأجهزة، والوثائق والضمانات، والصيانة وصحة المنزل، والمصروفات، والتذكيرات، والطوارئ، ومعاينات الاستلام والتسليم. التطبيق Flutter لأندرويد، والخادم Supabase (PostgreSQL + دوال Edge + عمّال Node).

| المؤشر | القيمة |
| --- | --- |
| الملفات المتتبعة في Git | 452 (قبل هذه الدفعة) |
| أسطر الكود (Dart وSQL وJS/TS وKotlin وYAML) | نحو 42,500 |
| ترحيلات قاعدة البيانات | 35 |
| الجداول | 42، كلها بحماية على مستوى الصف (RLS) |
| دوال الخادم العامة | 117 (93 للتطبيق، 24 للخادم فقط) |
| دوال Edge | 3 |
| الشاشات | 32 |
| الاختبارات | 479 Flutter + 326 خادم (على PostgreSQL حقيقي) |

**الجاهزية:** الكود مختبر محليًا بشكل واسع، و**لم يُنشر بعد** على Supabase المستضاف، ولم يُجرَّب على جوال حقيقي. أهم ما يفصل المشروع عن الإطلاق: النشر الفعلي، وربط Firebase، واختيار التصميم النهائي، وجدولة العمّال، ومعرّف التطبيق النهائي.

---

## 2. تحليل المشروع

### 2.1 المشكلة والمستخدم

معلومات البيت متفرقة: فواتير في الواتساب، وضمانات ضائعة، وصيانة تُنسى، ولا أحد يعرف أين محبس الماء وقت الطوارئ. «بيتي» يجمعها في سجل واحد يشاركه أهل البيت.

| الشريحة | ما تحتاجه |
| --- | --- |
| مالك منزل | سجل الأجهزة والضمانات والصيانة الدورية وصحة المنزل |
| مستأجر | معاينة الاستلام والتسليم بالصور، ومعلومات الطوارئ |
| أفراد العائلة | الاطلاع حسب الصلاحية (مدير، عضو، مشاهد) |

### 2.2 المعمارية

```mermaid
flowchart LR
  subgraph Phone["الجوال — Flutter"]
    UI["الشاشات"] --> C["Controllers"]
    C --> P["المنافذ HomePorts"]
    P --> D["طبقة data (Supabase)"]
    P --> L["تخزين آمن محلي<br/>(الجلسة، نسخة الطوارئ)"]
    P --> ML["ML Kit على الجوال<br/>(قراءة وترجمة الفواتير)"]
  end
  D -->|RPC| DB[("PostgreSQL<br/>RLS + دوال definer")]
  D -->|HTTPS| EF["دوال Edge<br/>home-reauth<br/>documents-gateway<br/>notification-device"]
  EF --> DB
  EF --> ST[("Storage خاص")]
  W1["عامل الملفات"] --> DB
  W1 --> ST
  W2["عامل التذكيرات"] --> DB
  W2 --> FCM["Firebase Cloud Messaging"]
  W3["عامل حذف الحسابات"] --> DB
  FCM --> Phone
```

**قواعد ثابتة في التصميم:**
- التطبيق لا يقرأ أي جدول مباشرة. كل قراءة وكتابة عبر دالة خادم، ونداءات RPC كلها داخل طبقة data.
- كل دالة `security definer` مثبتة على `search_path=''`، ولا توجد دالة ينفذها `anon` أو `PUBLIC`.
- الأوامر تحمل مفتاح تكرار (`key`) لمنع التنفيذ مرتين، ورقم نسخة (`revision`) لمنع الكتابة فوق تعديل أحدث.
- المال `numeric(19,4)` مع رمز عملة، ولا تُجمع عملتان في رقم واحد.
- الملفات تمر بالحجر والفحص قبل أن تُعرض. الصور التي فيها موقع أو بيانات شخصية تُرفض.

### 2.3 الوحدات والحالة

| الوحدة | الحالة | التقرير |
| --- | --- | --- |
| الدخول والمنازل والأعضاء والصلاحيات | منجزة محليًا | `PHASE_2_REVIEW.md` |
| الغرف والأجهزة | منجزة محليًا | `PHASE_3_REVIEW.md` |
| الضمانات والمستندات والرفع والعرض | منجزة محليًا (الرفع مطفأ على الخادم حتى يعمل عامل الفحص) | `PHASE_4*` |
| الصيانة وصحة المنزل والمصروفات | منجزة محليًا | `PHASE_5*` |
| التنبيهات والتذكيرات والطوارئ | منجزة محليًا، والجدولة والربط الفعلي متبقيان | `PHASE_6*` |
| المعاينات والتصدير JSON/PDF | منجزة محليًا | `PHASE_7*` |
| قراءة الفواتير الإنجليزية وترجمتها | منجزة محليًا، والعربي غير مدعوم | `PHASE_8A_REVIEW.md` |
| التشخيص والاستدعاءات | لم تبدأ | `DISCOVERY.md` |
| تقوية الإنتاج (نسخ، سجلات، حذف الحساب، أمن) | منجزة محليًا | `PHASE_11*`، `SECURITY_REVIEW_2026-09-14.md` |

### 2.4 نقاط القوة

1. **أمن متعدد الطبقات ومختبر:** RLS على كل جدول، ودوال definer مقفلة، واختبارات سلبية على PostgreSQL حقيقي، واختبار دائم يمنع تسرب صلاحية تنفيذ أي دالة جديدة.
2. **سلامة البيانات:** مفاتيح التكرار، وأرقام النسخ، والمال الدقيق، وحذف متدرج بمهلة.
3. **خصوصية حقيقية:** قراءة الفواتير على الجوال، ولا بيانات موقع في الصور، وسجلات بلا بيانات شخصية، وحذف الحساب نهائيًا بعد 30 يومًا.
4. **عربي أولًا:** RTL من الـlocale، واختبارات بخط 200%، وPDF بخط Amiri.
5. **توثيق كثيف:** تقرير لكل شريحة، وقرارات معمارية، ومصادر لكل إصدار حزمة.

### 2.5 نقاط الضعف والفجوات

| # | الفجوة | الأثر | الأولوية |
| --- | --- | --- | --- |
| G1 | لم يُنشر شيء على الخادم الحقيقي | لا يوجد تطبيق يعمل للناس | حرجة |
| G2 | عامل فحص الملفات (`workers/media/compose.yaml` مع ClamAV) وعامل حذف ملفات المنازل (`npm run storage:purge`) **جاهزان ومختبران**، ويبقى تشغيل حاوية الفحص على خادم | الرفع يبقى مطفأ حتى تعمل الحاوية | حرجة |
| G3 | الجدولة جاهزة في `.github/workflows/scheduled-jobs.yml` وتبدأ تلقائيًا بعد ضبط أسرار GitHub | لا شيء يعمل قبل ضبط الأسرار | عالية |
| G4 | Firebase غير مربوط | لا إشعارات | عالية |
| G5 | ✅ التصميم «دفتر البيت» مطبّق: الهوية، والشاشة الرئيسية، والشريط السفلي، والسجل، والحركة | — | منجز |
| G6 | ✅ CI في `.github/workflows/ci.yml` على كل push | — | منجز |
| G7 | معرّف التطبيق مؤقت، ولا مفتاح توقيع بعد (R8 مفعّل تلقائيًا في Flutter) | لا يمكن النشر في المتجر | عالية |
| G8 | لا iOS | نصف السوق تقريبًا | متوسطة |
| G9 | ✅ تقارير أعطال بلا بيانات شخصية (ترحيل 0035 و`ErrorReporter`) | — | منجز |
| G10 | البريد الافتراضي في Supabase محدود جدًا | رموز الدخول لا تصل عند زيادة المستخدمين | حرجة قبل الإطلاق |

### 2.6 المخاطر

| الخطر | الاحتمال | الأثر | التخفيف |
| --- | --- | --- | --- |
| فشل وصول رموز الدخول بالبريد | عالٍ مع النمو | لا أحد يدخل | بريد مخصص (SMTP) وCAPTCHA، القسم 10 |
| ملف ضار مرفوع | متوسط | عالٍ | الحجر والفحص في عامل معزول (مصمم، يحتاج استضافة) |
| فقدان مفتاح توقيع التطبيق | منخفض | لا يمكن تحديث التطبيق أبدًا | نسختان احتياطيتان مشفرتان خارج المستودع |
| تكلفة التخزين | متوسط | متوسط | الحصص موجودة، وضغط الصور، وسياسة حذف |
| نص ML Kit/الترجمة غير دقيق | عالٍ | منخفض | الاقتراح يحتاج تأكيد المستخدم دائمًا |

### 2.7 قائمة جاهزية الإطلاق

- [ ] نشر الترحيلات الـ35 والدوال الثلاث (`docs/DEPLOY_SUPABASE.md`)
- [ ] بريد مخصص + CAPTCHA على الدخول
- [ ] ربط Firebase (`docs/FIREBASE_SETUP.md`)
- [ ] استضافة عامل الملفات وجدولة العمّال
- [ ] معرّف التطبيق النهائي + مفتاح توقيع + R8
- [x] اختيار التصميم وتطبيقه
- [ ] سياسة خصوصية منشورة وصفحة حذف حساب على الويب (متطلب Google Play)
- [x] CI على GitHub
- [ ] اختبار دخان على جوال حقيقي وعلى الخادم

---

## 3. سير عمل التطبيق

### 3.1 خريطة الشاشات

```mermaid
flowchart TD
  Start(["فتح التطبيق"]) --> Cfg{"إعداد الاتصال موجود؟"}
  Cfg -- لا --> CfgErr["شاشة: الإعداد غير مكتمل"]
  Cfg -- نعم --> Gate{"جلسة؟"}
  Gate -- لا --> SignIn["SignInPage<br/>بريد ← رمز 6 أرقام"]
  SignIn --> Gate
  Gate -- نعم --> Acc{"الحساب مجدول للحذف؟"}
  Acc -- نعم --> Pending["AccountPendingPage<br/>إلغاء الحذف أو خروج"]
  Acc -- لا --> Homes["HomesPage — منازلي"]
  Homes --> Join["JoinHomePage"]
  Homes --> About["AboutAppPage ← AmiriLicensePage"]
  Homes --> DelAcc["AccountDeletionPage"]
  Homes --> Shell["HomeShellPage — الشريط السفلي"]
  Shell --> Dash["HomeDashboardPage — بيتي"]
  Shell --> Inv
  Shell --> Timeline["TimelinePage — السجل"]
  Shell --> Exp
  Dash --> Home["HomeDetailPage — كل الأقسام والإدارة"]
  Home --> Rooms["RoomsPage"]
  Home --> Inv["InventoryPage"] --> Asset["AssetDetailPage"]
  Asset --> Warranty["WarrantyPage"] --> WEv["WarrantyEvidencePage"]
  Asset --> ADocs["AssetDocumentsPage"]
  Asset --> AMaint["AssetMaintenancePage"]
  Home --> Docs["DocumentsPage"]
  Docs --> Upload["DocumentUploadPage"]
  Docs --> Viewer["DocumentViewerPage"]
  Home --> Tasks["MaintenanceTasksPage"]
  Home --> Health["HealthPage"]
  Home --> Exp["ExpensesPage"] --> Invoice["InvoiceReadingPage"]
  Home --> Att["AttentionPage"]
  Home --> Emg["EmergencyPage"]
  Home --> Insp["InspectionsPage"] --> Rep["InspectionReportPage"] --> Export["InspectionExportPage"]
  Home --> Notif["NotificationSettingsPage"]
```

### 3.2 الدخول

```mermaid
sequenceDiagram
  actor U as المستخدم
  participant A as التطبيق
  participant Auth as Supabase Auth
  U->>A: يكتب البريد
  A->>Auth: signInWithOtp
  Auth-->>U: بريد فيه رمز 6 أرقام
  U->>A: يكتب الرمز
  A->>Auth: verifyOtp
  Auth-->>A: جلسة (تُحفظ في التخزين الآمن)
  A->>A: my_account ← إن كان "deleting" تظهر شاشة الانتظار
  A->>A: list_my_homes
```

- لا رابط سحري: الرمز يُكتب داخل التطبيق، وروابط الجلسة في العنوان مطفأة.
- 429 من Auth يظهر «طلبات كثيرة. انتظر قليلًا».

### 3.3 المنزل والأعضاء

1. **إنشاء منزل:** `create_home(name, tenure, key)`. المنشئ يصبح OWNER، وإعادة الطلب بنفس المفتاح تعيد نفس المنزل.
2. **دعوة:** OWNER يستدعي `invite_home_member(home, email, role)` ويحصل على رمز يُعرض مرة واحدة. يُخزَّن digest فقط، وصلاحيته 24 ساعة.
3. **انضمام:** المدعو يلصق الرمز في `JoinHomePage` ← `accept_home_invitation(token)`، وبريده الموثق يجب أن يطابق.
4. **صلاحيات دقيقة:** `grant_asset_scope` و`grant_document_scope` تعطي عضوًا جهازًا أو وثيقة بعينها.
5. **حذف المنزل ونقل الملكية** يحتاجان تأكيد هوية جديدًا:

```mermaid
sequenceDiagram
  actor O as المالك
  participant A as التطبيق
  participant DB as قاعدة البيانات
  participant E as home-reauth
  participant Auth as Supabase Auth
  O->>A: حذف المنزل
  A->>DB: begin_home_reauth(home, 'delete_home') ← challenge
  A->>E: POST {action:'request', challenge}
  E->>DB: note_reauth_step(...,'request') ← مسموح؟ (3 كحد أقصى)
  E->>Auth: إرسال رمز لبريد الحساب نفسه
  O->>A: يكتب الرمز
  A->>E: POST {action:'verify', challenge, code}
  E->>DB: note_reauth_step(...,'verify') ← مسموح؟ (5 كحد أقصى)
  E->>Auth: verifyOtp ثم إسقاط الجلسة المؤقتة
  E->>DB: attest_home_reauth(actor, session, challenge)
  A->>DB: delete_home(home, challenge, revision)
  DB-->>A: المنزل "deleting" ومهمة حذف
```

### 3.4 الأجهزة والضمانات

`create_room` ← `create_asset(home, room, category, name, key)` ← `update_asset` / `set_asset_metadata` (مفاتيح مسموحة حسب الفئة) / `add_asset_identifier` (رقم تسلسلي أو باركود، بلا تكرار) ← `save_warranty` مع `attach_warranty_evidence` لربط فاتورة كدليل. الجهاز يُستبدل (`replace_asset`) أو يُتقاعد (`retire_asset`) ويبقى تاريخه.

### 3.5 رفع مستند

```mermaid
sequenceDiagram
  participant A as التطبيق
  participant DB as قاعدة البيانات
  participant G as documents-gateway
  participant S as Storage
  participant W as عامل الملفات
  A->>A: فحص النوع والحجم وحذف بيانات الصورة على الجوال
  A->>DB: request_document_upload(home,title,kind,bytes,mime,consent,key) ← intent
  A->>G: PUT ?intent=… (الملف)
  G->>DB: begin_document_ingress
  G->>G: قراءة محدودة بالحجم المعلن + SHA-256 على الخادم
  G->>S: حفظ في bayti-private
  G->>DB: finish_document_ingress ← quarantined
  W->>DB: lease_document_job('scan')
  W->>S: قراءة الملف
  W->>W: فحص بيانات الصورة + الفحص
  W->>DB: complete_document_scan ← ready أو rejected
  A->>G: GET ?document=… (بعد ready فقط، مع إعادة التحقق من الصلاحية)
```

### 3.6 الصيانة وصحة المنزل والمصروفات

```mermaid
flowchart LR
  Plan["save_maintenance_plan<br/>(مرة/يومي/شهري)"] --> Gen["generate_maintenance_tasks<br/>(أفق 180 يومًا)"]
  Manual["create_manual_task"] --> Task
  Gen --> Task["مهمة open"]
  Task -->|complete_task| Done["completed + حدث صيانة"]
  Task -->|skip_task + سبب| Skip["skipped"]
  Done --> Expense["save_expense (اختياري)<br/>مرتبط بالحدث"]
  Done --> HS["compute_home_health"]
  Skip --> HS
  HS --> Read["get_home_health<br/>درجة + مكونات + أسباب"]
  Invoice["قراءة فاتورة على الجوال"] -.يملأ النموذج فقط.-> Expense
```

صحة المنزل (HHS-1): الأجهزة 25، الصيانة 25، الضمانات 15، السلامة 15، التنبيهات الحرجة 10، الوثائق 10. لا درجة إن كانت التغطية أقل من 60%. التفاصيل في `HEALTH_SCORE.md`.

### 3.7 التذكيرات

```mermaid
sequenceDiagram
  participant App as التطبيق
  participant ND as notification-device
  participant DB as قاعدة البيانات
  participant Sync as reminders:sync
  participant Send as reminders:send
  participant FCM as Firebase
  App->>App: المستخدم يفعّل التنبيهات ويوافق على الإذن
  App->>ND: POST رمز FCM
  ND->>ND: تشفير الرمز (مفتاح DEVICE_TOKEN_ENCRYPTION_KEY)
  ND->>DB: register_notification_device
  Sync->>DB: notification_home_page ثم sync_home_notifications
  Send->>DB: lease_notification ← begin_notification_send
  Send->>DB: resolve_notification_devices
  Send->>FCM: HTTP v1 (نص عام بلا تفاصيل)
  Send->>DB: finish_notification_send (sent / retry / failed)
  Send->>DB: retire_notification_device عند 404 من FCM
```

الساعات الهادئة والمنطقة الزمنية والعتبات من `save_notification_preferences`.

### 3.8 الطوارئ

`get_home_emergency` يعرض القاطع ومحبس الماء والطفايات وكواشف الدخان والتعليمات وجهات الاتصال. المستخدم يقدر يفعّل **نسخة بدون إنترنت** مشفرة على الجوال، صالحة 24 ساعة على ساعة الإقلاع، وتُقفل بعد إعادة التشغيل (`OfflineLeaseState`). تُمسح عند الخروج أو حذف المنزل.

### 3.9 المعاينة

`start_inspection(home, kind, compared_report, key)` (استلام، تسليم، دورية) ← `add_inspection_item` لكل غرفة أو جهاز ← `update_inspection_item` (حالة وملاحظات) ← `attach_inspection_media` (صورة مفحوصة) ← `finalize_inspection` (إقفال ذري، كل الصور جاهزة) ← تصحيح اختياري بـ`start_inspection_correction` ← `request_inspection_export` (JSON من الخادم، أو PDF يُنشأ على الجوال من نفس النسخة).

### 3.10 حذف الحساب

`account_deletion_plan()` يبين المنازل التي ستُحذف والمنازل التي تمنع الحذف (فيها أعضاء) ← تأكيد برمز (`begin_account_reauth` + `home-reauth`) ← `request_account_deletion(challenge)` ← الحساب `deleting` مع مهلة 30 يومًا، ويقدر المستخدم يلغي (`cancel_account_deletion`) ← بعد المهلة `npm run accounts:purge` يستدعي `due_account_deletions` و`prepare_account_purge` ثم يحذف مستخدم Auth.

### 3.11 العمّال والجدولة

| المهمة | الأمر | أين تعمل | كل كم |
| --- | --- | --- | --- |
| مزامنة التذكيرات وإرسالها | `reminders:sync` ثم `reminders:send` | GitHub Actions | كل 30 دقيقة |
| تنظيف التخزين: ملفات المستندات المحذوفة، المنازل المحذوفة (`due_home_deletions`)، التصديرات المنتهية، تقارير الأعطال الأقدم من 30 يومًا | `storage:purge` | GitHub Actions | كل 30 دقيقة |
| حذف الحسابات بعد المهلة | `accounts:purge` | GitHub Actions | يوميًا |
| فحص الملفات المرفوعة | `workers/media/scan_loop.mjs` مع ClamAV | حاوية معزولة (`workers/media/compose.yaml`) | كل 30 ثانية |

الفحص لا يعمل على GitHub عمدًا: يقرأ محتوى ملفات الناس، فمكانه حاوية يملكها صاحب المشروع.

### 3.12 سير عمل التطوير

```mermaid
flowchart LR
  Idea["فكرة/مشكلة"] --> Branch["فرع"]
  Branch --> Code["كود + اختبار أولًا للمنطق الحساس"]
  Code --> Local["VS Code task:<br/>app: analyze / app: tests / server: all tests"]
  Local --> Docs["تقرير الشريحة + SOURCES للإصدارات"]
  Docs --> Commit["commit"]
  Commit --> Push["push (بطلب صاحب المشروع)"]
  Push --> Deploy["نشر يدوي حسب DEPLOY_SUPABASE"]
```

---

## 4. هوية البراند

### 4.1 الجوهر

| العنصر | القيمة |
| --- | --- |
| الاسم | بيتي (Baity) |
| الوصف | الملف الصحي والرقمي لمنزلك |
| الوعد | كل ما يخص بيتك في مكان واحد، ويذكّرك قبل ما تنسى |
| الشخصية | هادئ، موثوق، عملي، يحترم الخصوصية |
| ما لا نكونه | لا تهويل، لا «بيتك آمن 100%»، لا وعود لم تُثبت |

### 4.2 النبرة

- عربي بسيط وواضح، والمصطلح الإنجليزي فقط عند الحاجة.
- الرسالة تقول ماذا حدث وماذا يفعل المستخدم بعدها.
- لا نَعِد بما لا تفعله الشاشة. مثال من الكود: «تعذر الاتصال بالخدمة. تحقق من الإنترنت ثم حاول مجددًا.» لا تقول إن البيانات حُفظت.
- الاقتراح الآلي يُكتب كاقتراح: «اقتراحات تحتاج تأكيدك»، «ترجمة آلية للاطلاع فقط».
- صحة المنزل «تقييم جزئي» عندما تنقص البيانات، ولا تُسمى «ثقة».

### 4.3 ألوان «دفتر البيت» (في `lib/app/app_theme.dart`، الصنف `BaytiColors`)

| الرمز | القيمة | الاستخدام |
| --- | --- | --- |
| `orange` | `#CF4519` | الأزرار والروابط والحالة المتأخرة. تباين 4.6:1 مع الأبيض |
| `orangeBright` | `#EA5B2A` | زخرفة فقط، لا نص عليه أبدًا |
| `orangeSoft` | `#FBE7DE` | خلفية وسم «متأخرة» وبطاقة الطوارئ |
| `ink` | `#141414` | النص، وبطاقة «صوّر فاتورة» الداكنة |
| `muted` | `#66665F` | النص الثانوي |
| `surface` | `#FFFFFF` | خلفية الشاشات |
| `surfaceSoft` | `#F5F5F3` | البطاقات والحقول |
| `line` | `#E8E8E3` | الفواصل |
| `teal` / `tealSoft` | `#1A7560` / `#E4F1EC` | الصيانة في السجل والرسم، حالة «جيد» |
| `blue` / `blueSoft` | `#2F6FDB` / `#E6EDFB` | المعاينات في السجل، بطاقات الأجهزة |

ألوان الحالة هادئة، ولا تكون **وحدها** حاملة المعنى: كل حالة لها نص أو أيقونة.

### 4.4 الخط والشكل

| العنصر | القيمة |
| --- | --- |
| خط التطبيق | **Almarai** بثلاثة أوزان (400 / 700 / 800)، مضمّن في التطبيق مع ترخيصه |
| خط PDF | Amiri (مع ترخيصه في `AmiriLicensePage`) |
| زوايا البطاقات | 18 (الحقول والأزرار 14، الأوراق السفلية 24) |
| الظل | لا ظل ولا حد: بطاقات بتعبئة رمادية فاتحة |
| أقصى عرض للمحتوى | 1008 (`pagePadding`) |
| الأيقونات | Material Icons |

### 4.5 الإتاحة

RTL من لغة التطبيق، ولكل شاشة اختبار بخط 200%، ولكل زر اسم مقروء، ولا لون وحده يحمل المعنى.

### 4.6 التصميم المعتمد: «دفتر البيت»

اختاره صاحب المشروع في 2026-09-14 من الجولة الثانية (`docs/design/designs-round-2-eight.html`). المطبّق: الشاشة الرئيسية «بيتي» (بطاقات ملخص، والقادم كأوراق تقويم، والأجهزة كبطاقات، وبطاقة «صوّر فاتورة»)، والشريط السفلي (الرئيسية، الأجهزة، السجل، المصروفات)، وشاشة السجل الزمني، وحلقة المصروفات. المكونات في `lib/app/widgets/ledger.dart`. الرموز المعتمدة:

| الرمز | المقترح |
| --- | --- |
| المسافات | 4، 8، 12، 16، 24، 32 |
| الزوايا | 8 (حقول)، 14 (بطاقات)، 24 (أوراق سفلية)، دائري (أزرار كبسولة) |
| تدرج الخط | 12 / 14 / 16 / 20 / 24 / 32 مع أرقام بعرض ثابت للمبالغ |
| ألوان الحالة | جيد، يحتاج انتباه، متأخر — بدرجات تمر اختبار التباين 4.5:1 |
| الوضع الداكن | يُصمَّم مع الوضع الفاتح لا بعده |

---

## 5. المكونات

### 5.1 مكونات الواجهة المشتركة (`lib/app/widgets`)

| المكون | الدور |
| --- | --- |
| `SectionIntro` | عنوان ووصف قصير أعلى كل شاشة (عدا الطوارئ عمدًا) |
| `AppBusy` | حالة التحميل |
| `AppEmptyState` | حالة «لا توجد بيانات» مع إجراء |
| `AppMessage` | رسالة خطأ أو معلومة مع زر إعادة المحاولة |
| `pagePadding(context)` | هوامش الصفحة بحد أقصى 1008 |
| `DateBlock` | ورقة تقويم: الشهر على شريط واليوم تحته، وتُقرأ لقارئ الشاشة كتاريخ كامل |
| `SummaryTile` | بطاقة رقم كبيرة (قوية برتقالية أو هادئة) |
| `LedgerSectionHeader` / `LedgerRow` | عنوان قسم مع رابط «الكل»، وصف دفتر |
| `StatusTag` | وسم حالة بالكلمات (متأخرة، بعد 22 يوم) |
| `AssetTile` | جهاز كبطاقة ملونة مع شارة الغرفة |
| `DarkActionCard` | الإجراء الداكن «صوّر فاتورة» |
| `CountUpText` / `DonutChart` / `TimelineEntry` | العداد، والحلقة، ومدخل السجل |

### 5.2 الشاشات (32)

| الشاشة | الغرض |
| --- | --- |
| `SignInPage` | الدخول بالبريد والرمز |
| `AccountPendingPage` | حساب مجدول للحذف: إلغاء أو خروج |
| `AccountDeletionPage` | خطة الحذف وتأكيده برمز |
| `HomesPage` | قائمة المنازل والإنشاء والقائمة الجانبية |
| `JoinHomePage` | الانضمام برمز دعوة |
| `AboutAppPage` / `AmiriLicensePage` / `FontLicensePage` | عن التطبيق وتراخيص الخطين |
| `HomeDetailPage` | سجل المنزل: الأعضاء، الدعوات، الحذف، النقل، والوصول لكل الميزات |
| `RoomsPage` | الغرف |
| `InventoryPage` | الأجهزة |
| `AssetDetailPage` | تفاصيل جهاز: الحقول، المعرّفات، الخصائص، الاستبدال |
| `WarrantyPage` / `WarrantyEvidencePage` | الضمانات وأدلتها |
| `AssetDocumentsPage` | وثائق جهاز |
| `AssetMaintenancePage` | خطط وتاريخ صيانة جهاز |
| `DocumentsPage` / `DocumentUploadPage` / `DocumentViewerPage` | الوثائق ورفعها وعرض الصور وPDF |
| `MaintenanceTasksPage` | المهام: إنجاز أو تخطٍ |
| `HealthPage` | صحة المنزل ومكوناتها |
| `ExpensesPage` | المصروفات والإجماليات |
| `InvoiceReadingPage` | قراءة فاتورة إنجليزية وترجمتها |
| `AttentionPage` | ما يحتاج انتباهك |
| `EmergencyPage` | معلومات الطوارئ وجهات الاتصال والنسخة بدون إنترنت |
| `InspectionsPage` / `InspectionReportPage` / `InspectionExportPage` | المعاينات والتقرير والتصدير |
| `NotificationSettingsPage` | تفضيلات التنبيهات والأجهزة |
| `HomeShellPage` | المنزل بالشريط السفلي؛ كل تبويب يُبنى أول مرة يُفتح |
| `HomeDashboardPage` | «بيتي»: الملخص، والطوارئ، والقادم، والأجهزة، وصوّر فاتورة |
| `TimelinePage` | سجل البيت مجمّعًا حسب الشهر مع تحميل الأقدم |

### 5.3 المنافذ (`HomePorts`)

13 منفذًا أساسيًا: `homes`، `assets`، `warranties`، `documents`، `evidence`، `maintenance`، `health`، `expenses`، `attention`، `notificationPreferences`، `emergency`، `inspections`، `documentPicker`. و9 اختيارية: `documentContent`، `emergencyOffline`، `inspectionExports`، `exportSaver`، `inspectionPdf`، `pushRegistration`، `account`، `invoiceReading`، `timeline`. الاختبارات والنسخة التجريبية (`apps/mobile/demo/main_demo.dart`) تستبدلها بمنافذ في الذاكرة.

### 5.4 مكونات الخادم

| المكون | المسار | الدور |
| --- | --- | --- |
| الترحيلات (32) | `supabase/migrations` | المصدر الوحيد للمخطط والصلاحيات |
| `home-reauth` | `supabase/functions/home-reauth` | إرسال رمز التأكيد والتحقق منه وتوثيق التحدي |
| `documents-gateway` | `supabase/functions/documents-gateway` | رفع وتنزيل الملفات الخاصة |
| `notification-device` | `supabase/functions/notification-device` | تسجيل جهاز للتنبيهات مع تشفير الرمز |
| عامل الملفات | `workers/media` | فحص الملفات وبيانات الصور |
| عامل التذكيرات | `workers/notifications` | `reminders:sync` و`reminders:send` |
| عامل الحسابات | `workers/accounts` | `accounts:purge` |
| الأدوات | `tools` | الاختبارات، والفاحص، و`api-catalogue`، و`fk-indexes.audit` |

---

## 6. الحالات

### 6.1 حالات كل شاشة

كل شاشة تمر بهذه الحالات، ولكل واحدة مكون ثابت:

| الحالة | ما يراه المستخدم | المكون |
| --- | --- | --- |
| تحميل | مؤشر | `AppBusy` |
| فارغ | شرح + إجراء أول | `AppEmptyState` |
| محتوى | البيانات | الشاشة |
| خطأ | رسالة + إعادة المحاولة | `AppMessage` |
| قديم | البيانات مع توضيح أنها قديمة (صحة المنزل، نسخة الطوارئ) | شارة داخل الشاشة |
| مشغول بأمر | الزر معطل ومؤشر خطي | `LinearProgressIndicator` |

### 6.2 المستند

```mermaid
stateDiagram-v2
  [*] --> reserved: request_document_upload
  reserved --> quarantined: finish_document_ingress
  quarantined --> scanning: lease_document_job
  scanning --> ready: complete_document_scan (clean)
  scanning --> rejected: complete_document_scan (rejected)
  ready --> deleting: delete_document
  rejected --> deleting
  deleting --> [*]: complete_document_purge
```

نية الرفع (`upload_intents`): `reserved → receiving → received` أو `cancelled`، وتنتهي بعد 5 دقائق.

### 6.3 مهمة الصيانة

```mermaid
stateDiagram-v2
  [*] --> open
  open --> completed: complete_task
  open --> skipped: skip_task (سبب إلزامي)
  open --> cancelled: إيقاف الخطة
```

`overdue` يحسبه الخادم بتاريخه لا بساعة الجوال. أحداث الصيانة: `completed`، `skipped`، `repair`، `replacement`، `note`.

### 6.4 المعاينة

```mermaid
stateDiagram-v2
  [*] --> draft: start_inspection
  draft --> finalized: finalize_inspection
  draft --> [*]: delete_inspection_draft
  finalized --> [*]
```

`start_inspection_correction` لا يعيد فتح التقرير المقفل: ينشئ تقرير `draft` جديدًا يشير له بـ`corrects_report_id`، ويبقى الأصل كما هو. الحالة `uploading` مسموحة في المخطط لكن لا يضعها أي أمر حاليًا (محجوزة لطابور الصور دون اتصال).

حالة عنصر المعاينة: `good`، `minor_damage`، `major_damage`، `not_inspected` (لا تُحسب «جيدة» أبدًا).

### 6.5 الحساب والمنزل

```mermaid
stateDiagram-v2
  state "حساب" as A {
    [*] --> active
    active --> deleting: request_account_deletion
    deleting --> active: cancel_account_deletion
    deleting --> [*]: accounts:purge بعد 30 يومًا
  }
  state "منزل" as H {
    [*] --> h_active: create_home
    h_active --> h_deleting: delete_home
    h_deleting --> [*]: finish_empty_home_deletion
  }
```

الجهاز: `active → replaced` أو `retired`. الدعوة: `pending → accepted` أو `expired` أو `revoked`. الأدوار: `OWNER`، `ADMIN`، `MEMBER`، `VIEWER`.

### 6.6 طابور التذكيرات والمهام الخلفية

`queued → leased → complete`، ومع كل محاولة `next_attempt_at` بتأخير متزايد. مهام الملفات: تأجير لدقيقة، ومحاولات معدودة، وإعادة للطابور عند انتهاء التأجير.

### 6.7 حالات أخرى في التطبيق

| النوع | القيم |
| --- | --- |
| `HealthStatus` | `scored`، `partial`، `insufficientData` |
| `OfflineLeaseState` | `valid`، `expired`، `restarted`، `unavailable` |
| `PushPermission` | `granted`، `denied`، `notDetermined` |
| `AttentionPriority` | `urgent`، `soon`، `later` |
| `WarrantyTerm` | `fixed`، `lifetime`، `unsupported` |
| كل enum | فيه `unknown` لقيمة جديدة من الخادم: تُعرض كغير معروفة وتمنع أي انتقال حساس |

---

## 7. الأخطاء

### 7.1 رحلة الخطأ

```mermaid
flowchart LR
  SQL["SQL: errcode + message"] --> PG["PostgrestException.code"]
  EF["Edge: HTTP status + {error}"] --> FX["FunctionException.status"]
  PG --> Map["طبقة data: switch"]
  FX --> Map
  Map --> F["AppFailure(FailureCode)"]
  F --> Msg["failureMessage() ← نص عربي"]
  F --> Log["AppLog.failure: نوع الخطأ فقط"]
```

النص الخام من SQL أو المزود **لا يصل أبدًا** للواجهة أو للسجلات.

### 7.2 أخطاء التطبيق ورسائلها (نصوص حرفية من `lib/core/failure.dart`)

| `FailureCode` | من أين | الرسالة |
| --- | --- | --- |
| `invalidInput` | SQL `22023` `23514` `23502` `23505`، HTTP 400/422 | راجع البيانات المدخلة وحاول مجددًا. |
| `denied` | SQL `42501`، HTTP 401/403 | لا تملك صلاحية لهذا الإجراء، أو انتهت جلستك. سجّل الدخول من جديد إن تكرر ذلك. |
| `conflict` | SQL `40001` | تغيرت البيانات. حدّث القائمة ثم أعد المحاولة. |
| `rateLimited` | HTTP 429 | طلبات كثيرة. انتظر قليلًا قبل المحاولة مجددًا. |
| `reauthRequired` | SQL `reauth_required`، عبر `failureCodeForPostgrest` في طبقتي المنازل والحساب | يلزم تأكيد هويتك برمز جديد. |
| `unavailable` | أي شيء آخر، ومهلة 15 ثانية | تعذر الاتصال بالخدمة. تحقق من الإنترنت ثم حاول مجددًا. |

### 7.3 أخطاء قاعدة البيانات (78 رمزًا، مولدة من الدوال)

| errcode | المعنى | الرسائل |
| --- | --- | --- |
| `22023` | مدخل غير صالح أو حد تجاوز | `amount_precision` `asset_limit` `asset_not_active` `compared_not_finalized` `contact_limit` `correction_needs_finalized` `device_limit` `document_in_inspection` `document_quota` `draft_limit` `evidence_limit` `evidence_required` `expense_limit` `export_quota` `export_requires_finalized` `home_limit` `idempotency_conflict` `identifier_limit` `inspection_empty` `inspection_finalized` `invalid_amount` `invalid_device` `invalid_input` `invalid_limit` `invalid_metadata_key` `invalid_operation` `invalid_page_size` `invalid_phone` `invalid_preferences` `invalid_reading` `invalid_replacement` `invalid_result` `invalid_scan` `invalid_selection` `invalid_step` `invite_limit` `item_exists` `item_limit` `media_count_mismatch` `media_exists` `media_limit` `media_not_usable` `media_pending` `media_rejected` `metadata_too_large` `not_scheduled` `occurred_in_future` `owned_homes_with_members` `performed_in_future` `plan_inactive` `plan_limit` `purchase_date_in_future` `reauth_limit` `report_limit` `room_limit` `skip_reason_required` `task_limit` `task_not_open` `unknown_category` `unknown_currency` `warranty_limit` |
| `23503` | مرتبط بشيء آخر | `asset_referenced` `room_not_empty` |
| `40001` | تعارض نسخة | `revision_conflict` |
| `42501` | لا صلاحية أو غير موجود (لا نكشف الوجود) | `acceptance_required` `access_denied` `device_conflict` `device_requires_new_session` `export_unavailable` `invalid_challenge` `invalid_invitation` `invalid_target` `media_unavailable` `not_found` `reauth_required` `stale_job` `unauthenticated` |
| `55000` | الخدمة مطفأة | `upload_unavailable` |

### 7.4 أخطاء دوال Edge

| الدالة | HTTP | `error` |
| --- | --- | --- |
| الكل | 405 | `method_not_allowed` |
| الكل | 401 | `unauthenticated` |
| `home-reauth` | 400 | `invalid_request` |
| `home-reauth` | 403 | `denied` |
| `home-reauth` | 429 | `rate_limited` |
| `home-reauth` | 503 | `unavailable` |
| `documents-gateway` | 400 | `invalid_request` `invalid_body` `size_mismatch` |
| `documents-gateway` | 404 | `not_found` |
| `documents-gateway` | 408 / 413 / 416 | `request_timeout` / `too_large` / `range_not_supported` |
| `documents-gateway` | 503 | `unavailable` `content_unavailable` |
| `notification-device` | 415 | `invalid_content_type` |
| `notification-device` | 400 / 401 / 403 / 413 / 503 | `device_request_failed` (الرمز نفسه دائمًا، والحالة تبين السبب) |

### 7.5 سياسة إعادة المحاولة

- إعادة تلقائية فقط للشبكة و5xx و429 وبحدود. لا إعادة لرفض صلاحية أو تأكيد هوية.
- كل أمر يُعاد بنفس مفتاح التكرار، فلا يُنفَّذ مرتين.
- التعارض (`40001`) لا يُحل بصمت: المستخدم يحدّث ويعيد.
- العامل: FCM 404 يحيل الجهاز للتقاعد، 400/403 فشل نهائي، 429/503/401 إعادة، 500 أو انقطاع نتيجة غير مؤكدة.

---

## 8. توثيق الـAPI

### 8.1 المبادئ

| الموضوع | القاعدة |
| --- | --- |
| النقل | `POST {SUPABASE_URL}/rest/v1/rpc/{name}` عبر `supabase_flutter` |
| المصادقة | JWT الجلسة. الفاعل دائمًا `auth.uid()` من الخادم، ولا يُقبل من الطلب |
| التكرار | الأوامر تأخذ `p_key uuid`، والإعادة بنفس المفتاح ونفس المحتوى تعيد نفس النتيجة، وبمحتوى مختلف `idempotency_conflict` |
| التعارض | الأوامر تأخذ `p_revision bigint` وترد `40001` عند اختلافه |
| المال | نص عشري (`"450.0000"`) + رمز عملة من 3 أحرف |
| التواريخ | `date` بصيغة `YYYY-MM-DD`، و`timestamptz` بتوقيت UTC |
| المهلة | 15 ثانية في التطبيق |
| الأسماء | كل المعاملات تبدأ بـ`p_` (أُسقطت من الجداول أدناه للاختصار) |
| مصدر هذا القسم | `npm run api:catalogue` |

مثال Dart:

```dart
final id = await client.rpc('create_home', params: {
  'p_name': 'فيلا الرياض',
  'p_tenure': 'owner',
  'p_key': operationId, // UUID ثابت لإعادة المحاولة
});
```

### 8.2 دوال Edge

| الدالة | الطلب | الرد الناجح |
| --- | --- | --- |
| `home-reauth` | `POST` مع `Authorization: Bearer <jwt>` وجسم `{"action":"request","challenge":"<uuid>"}` أو `{"action":"verify","challenge":"<uuid>","code":"123456"}` | `200 {"ok":true}` |
| `documents-gateway` رفع | `PUT ?intent=<uuid>` والجسم هو الملف، و`Content-Length` يطابق الحجم المحجوز (20 ميغابايت كحد أقصى) | `202 {"document":"<uuid>","state":"quarantined"}` |
| `documents-gateway` تنزيل | `GET ?document=<uuid>` بلا `Range` | `200` مع الملف، و`Cache-Control: no-store`، و`Content-Disposition: attachment` |
| `notification-device` | `POST` بـ`Content-Type: application/json` (12 ك.ب كحد أقصى) وجسم فيه هذه المفاتيح فقط: `{"installation":"<uuid>","platform":"android","token":"<FCM token>"}`. المنصة `android` أو `ios` | `200 {"id":"<uuid>"}` |

### 8.3 دوال التطبيق (93)

**الحساب والجلسة والتفضيلات (12)**

| الدالة | المدخلات | الناتج |
| --- | --- | --- |
| `my_account` | — | jsonb |
| `account_deletion_plan` | — | jsonb |
| `begin_account_reauth` | — | uuid |
| `request_account_deletion` | challenge uuid | jsonb |
| `cancel_account_deletion` | — | void |
| `revoke_current_session` | — | void |
| `get_notification_preferences` | — | jsonb |
| `save_notification_preferences` | timezone text, enabled boolean, quiet_start time, quiet_end time, thresholds integer[], revision bigint | jsonb |
| `list_my_notification_devices` | — | jsonb |
| `revoke_notification_device` | device uuid | boolean |
| `list_feature_flags` | — | table(key, enabled) |
| `report_client_errors` | reports jsonb | integer |

**المنازل والأعضاء والصلاحيات (17)**

| الدالة | المدخلات | الناتج |
| --- | --- | --- |
| `list_my_homes` | — | table(id, name, role, revision, tenure) |
| `create_home` | name text, tenure text, key uuid | uuid |
| `rename_home` | home uuid, name text, revision bigint | bigint |
| `list_home_members` | home uuid | table(user_id, display_name, role, joined_at) |
| `list_home_invitations` | home uuid | table(id, invited_email, role, state, expires_at, created_at) |
| `invite_home_member` | home uuid, email text, role text | jsonb |
| `accept_home_invitation` | token text | uuid |
| `revoke_home_invitation` | home uuid, invitation uuid | void |
| `revoke_home_member` | home uuid, user uuid | void |
| `begin_home_reauth` | home uuid, operation text, target uuid | uuid |
| `delete_home` | home uuid, challenge uuid, revision bigint | uuid |
| `transfer_home` | home uuid, target uuid, challenge uuid, revision bigint | void |
| `accept_ownership` | home uuid, revision bigint | void |
| `grant_asset_scope` | home uuid, member uuid, asset uuid | void |
| `revoke_asset_scope` | home uuid, member uuid, asset uuid | void |
| `grant_document_scope` | home uuid, member uuid, document uuid, allow boolean | void |
| `list_shared_assets` | home uuid | table(id, name, category_code, brand, model, condition) |

**الغرف والأجهزة (16)**

| الدالة | المدخلات | الناتج |
| --- | --- | --- |
| `list_rooms` | home uuid | table(id, name, floor_label, sort_order, revision, asset_count) |
| `create_room` | home uuid, name text, floor text, key uuid | uuid |
| `update_room` | home uuid, room uuid, name text, floor text, sort integer, revision bigint | bigint |
| `delete_room` | home uuid, room uuid | void |
| `list_asset_categories` | — | table(code, label_key, template_version, allowed_keys) |
| `list_assets` | home uuid, room uuid | table(id, name, category_code, brand, model, room_id, condition, lifecycle, purchased_on, revision, identifier_count) |
| `get_asset` | home uuid, asset uuid | jsonb |
| `create_asset` | home uuid, room uuid, category text, name text, key uuid | uuid |
| `update_asset` | home uuid, asset uuid, name text, brand text, model text, purchased_on date, condition text, room uuid, revision bigint | bigint |
| `replace_asset` | home uuid, asset uuid, replacement uuid, revision bigint | void |
| `retire_asset` | home uuid, asset uuid, revision bigint | void |
| `delete_asset` | home uuid, asset uuid | void |
| `add_asset_identifier` | home uuid, asset uuid, kind text, value text | jsonb |
| `remove_asset_identifier` | home uuid, identifier uuid | void |
| `set_asset_metadata` | home uuid, asset uuid, properties jsonb, revision bigint | bigint |
| `set_asset_warranty_status` | home uuid, asset uuid, status text, revision bigint | bigint |

**الضمانات والمستندات والأدلة (12)**

| الدالة | المدخلات | الناتج |
| --- | --- | --- |
| `list_asset_warranties` | home uuid, asset uuid | setof warranties |
| `save_warranty` | home uuid, asset uuid, warranty uuid, revision bigint, fields jsonb, key uuid | uuid |
| `delete_warranty` | home uuid, warranty uuid, revision bigint, key uuid | void |
| `list_warranty_evidence` | home uuid, warranty uuid | table(document_id, title, locator) |
| `attach_warranty_evidence` | home uuid, warranty uuid, document uuid, locator text, revision bigint, key uuid | uuid |
| `list_documents` | home uuid, after uuid | table(id, title, kind, state, byte_size, revision) |
| `list_asset_documents` | home uuid, asset uuid | table(id, title, kind, state, byte_size, revision) |
| `request_document_upload` | home uuid, title text, kind text, bytes bigint, mime text, consent text, key uuid | uuid |
| `link_document` | home uuid, document uuid, asset uuid, warranty uuid, link boolean | void |
| `delete_document` | home uuid, document uuid, revision bigint | void |
| `create_evidence_source` | home uuid, document uuid, locator text, key uuid | uuid |
| `list_home_evidence` | home uuid | table(id, document_id, title, locator) |

**الصيانة (9)**

| الدالة | المدخلات | الناتج |
| --- | --- | --- |
| `list_maintenance_plans` | home uuid, asset uuid | table(id, asset_id, title, recommendation_type, has_evidence, recurrence_kind, interval_count, anchor_date, schedule_version, safety_required, active, revision) |
| `save_maintenance_plan` | home uuid, asset uuid, title text, type text, evidence uuid, kind text, interval integer, anchor date, safety boolean, plan uuid, revision bigint, key uuid | uuid |
| `deactivate_maintenance_plan` | home uuid, plan uuid, revision bigint | integer |
| `generate_maintenance_tasks` | home uuid, plan uuid, horizon_days integer | integer |
| `list_maintenance_tasks` | home uuid, status text, until date | table(id, plan_id, asset_id, title, due_on, status, safety_required, revision, overdue) |
| `create_manual_task` | home uuid, asset uuid, title text, due_on date, safety boolean, key uuid | uuid |
| `complete_task` | home uuid, task uuid, performed_on date, notes text, performed_by_label text, revision bigint, key uuid | uuid |
| `skip_task` | home uuid, task uuid, reason text, revision bigint, key uuid | uuid |
| `list_maintenance_events` | home uuid, asset uuid | table(id, task_id, event_kind, performed_on, recorded_at, performed_by_label, notes, skipped_reason) |

**الصحة والمصروفات والتنبيهات والسجل (10)**

| الدالة | المدخلات | الناتج |
| --- | --- | --- |
| `compute_home_health` | home uuid | uuid |
| `get_home_health` | home uuid | jsonb |
| `list_expenses` | home uuid, asset uuid, from date, to date | table(id, asset_id, maintenance_event_id, amount, currency_code, occurred_on, expense_kind, notes, revision) |
| `save_expense` | home uuid, asset uuid, event uuid, amount text, currency char(3), occurred_on date, kind text, notes text, expense uuid, revision bigint, key uuid | uuid |
| `delete_expense` | home uuid, expense uuid, revision bigint | void |
| `expense_totals` | home uuid, from date, to date | table(currency_code, expense_kind, total, entries) |
| `list_home_attention` | home uuid | jsonb |
| `preview_home_notifications` | home uuid | jsonb |
| `get_notification_status` | home uuid | jsonb |
| `list_home_timeline` | home uuid, before date, before_key timestamptz, before_id uuid, limit integer | jsonb |

**الطوارئ (4)**

| الدالة | المدخلات | الناتج |
| --- | --- | --- |
| `get_home_emergency` | home uuid | jsonb |
| `save_emergency_information` | home uuid, main_breaker text, water_shutoff text, extinguishers text[], smoke_alarms text[], instructions text, insurance_document uuid, revision bigint | bigint |
| `save_emergency_contact` | home uuid, contact uuid, name text, phone text, kind text, sort_order integer, revision bigint, key uuid | uuid |
| `delete_emergency_contact` | home uuid, contact uuid, revision bigint | void |

**المعاينات (13)**

| الدالة | المدخلات | الناتج |
| --- | --- | --- |
| `list_inspection_reports` | home uuid | jsonb |
| `get_inspection_report` | home uuid, report uuid | jsonb |
| `start_inspection` | home uuid, kind text, compared_report uuid, key uuid | uuid |
| `update_inspection_report` | home uuid, report uuid, electricity text, water text, keys integer, remotes integer, notes text, revision bigint | bigint |
| `add_inspection_item` | home uuid, report uuid, room uuid, asset uuid, key uuid | uuid |
| `update_inspection_item` | home uuid, report uuid, item uuid, condition text, notes text, revision bigint | bigint |
| `attach_inspection_media` | home uuid, report uuid, item uuid, document uuid, client_media uuid | uuid |
| `remove_inspection_media` | home uuid, report uuid, media uuid | void |
| `finalize_inspection` | home uuid, report uuid, revision bigint | timestamptz |
| `start_inspection_correction` | home uuid, report uuid, key uuid | uuid |
| `delete_inspection_draft` | home uuid, report uuid, revision bigint | void |
| `request_inspection_export` | home uuid, report uuid, revision bigint, items uuid[], notes boolean, media boolean, key uuid | jsonb |
| `read_inspection_export` | home uuid, export uuid | jsonb |

### 8.4 دوال الخادم فقط (24)

لا ينفذها التطبيق. تستدعيها دوال Edge والعمّال بالمفتاح السري.

| الدالة | المدخلات | الناتج | المستدعي |
| --- | --- | --- | --- |
| `attest_home_reauth` | actor uuid, session uuid, challenge uuid | void | home-reauth |
| `note_reauth_step` | actor uuid, session uuid, challenge uuid, step text | boolean | home-reauth |
| `begin_document_ingress` | actor uuid, session uuid, intent uuid | jsonb | documents-gateway |
| `finish_document_ingress` | actor uuid, session uuid, intent uuid, bytes bigint, hash text | void | documents-gateway |
| `resolve_document_content` | actor uuid, session uuid, document uuid | jsonb | documents-gateway |
| `lease_document_job` | kind text | jsonb | عامل الملفات |
| `complete_document_scan` | job uuid, lease uuid, verdict text, mime text, hash text, bytes bigint, pages integer, width integer, height integer | void | عامل الملفات |
| `complete_document_purge` | job uuid, lease uuid | void | عامل الملفات |
| `sweep_document_jobs` | — | integer | عامل الملفات |
| `finish_empty_home_deletion` | job uuid | void | عامل حذف المنازل (غير مستضاف) |
| `register_notification_device` | actor uuid, session uuid, installation uuid, platform text, envelope jsonb, hash text | uuid | notification-device |
| `notification_home_page` | after uuid, limit integer | jsonb | reminders:sync |
| `sync_home_notifications` | home uuid | integer | reminders:sync |
| `lease_notification` | — | jsonb | reminders:send |
| `begin_notification_send` | id uuid, lease uuid | jsonb | reminders:send |
| `resolve_notification_devices` | id uuid, lease uuid | jsonb | reminders:send |
| `finish_notification_send` | id uuid, lease uuid, result text, provider_id text | boolean | reminders:send |
| `retire_notification_device` | id uuid, lease uuid, device uuid | boolean | reminders:send |
| `purge_expired_exports` | — | integer | مهمة دورية |
| `due_account_deletions` | limit integer | jsonb | accounts:purge |
| `prepare_account_purge` | user uuid | text | accounts:purge |
| `due_home_deletions` | limit integer | jsonb | storage:purge |
| `purge_client_error_reports` | — | integer | storage:purge |
| `client_error_summary` | days integer | jsonb | المشغّل من لوحة SQL |

### 8.5 الجداول

42 جدولًا، RLS مفعّل على كلها. 12 منها في مخطط `private` ولا يصلها أي دور عميل. جداول `public` التي بلا سياسة قراءة (مثل `documents` و`alerts` و`inspection_reports`) مقفلة على القراءة المباشرة، والوصول لها فقط عبر الدوال أعلاه. نموذج البيانات الكامل في `DATABASE.md`.

---

## 9. الأنميشن

### 9.1 الوضع الحالي

مطبّق مع «دفتر البيت»: رموز الحركة في `lib/app/motion.dart`، وعداد صحة المنزل وعدد المهام (`CountUpText`)، وامتلاء حلقة المصروفات (`DonutChart`)، وسحب للتحديث في الرئيسية والسجل. كلها تصير فورية عند إعداد «إزالة الحركة» في النظام، وعليه اختبار. باقي الكتالوج أدناه (إنجاز مهمة، إضافة جهاز، الورقة السفلية) للمرحلة التالية من التصميم.

### 9.2 المبادئ

1. **الحركة تشرح، لا تزيّن.** كل حركة تجيب: من أين جاء هذا؟ ماذا تغيّر؟ هل نجح؟
2. **سريعة:** لا حركة تعيق المستخدم. الانتقال العادي أقل من 300 مللي ثانية.
3. **تحترم إعداد تقليل الحركة:** عند `MediaQuery.disableAnimationsOf(context)` تصبح كل المدد صفرًا.
4. **الطوارئ والأخطاء بلا حركة زخرفية:** الوضوح أولًا.
5. **60 إطارًا في الثانية على جوال متوسط.** الرسوم المتكررة داخل `RepaintBoundary`.
6. **الاتجاه RTL:** الشاشة التالية تدخل من اليسار، والرجوع يخرجها لليسار.

### 9.3 رموز الحركة

| الرمز | المدة | المنحنى (Flutter) | الاستخدام |
| --- | --- | --- | --- |
| `motion.instant` | 100ms | `Curves.linear` | تغيّر لون زر، تحديد |
| `motion.fast` | 150ms | `Curves.easeOut` | ظهور رسالة، تبديل أيقونة |
| `motion.standard` | 250ms | `Curves.easeInOutCubic` | انتقال صفحة، توسيع بطاقة |
| `motion.emphasized` | 400ms | `Curves.easeOutCubic` | ورقة سفلية، احتفال إنجاز |
| `motion.count` | 700ms | `Curves.easeOutQuart` | عداد درجة صحة المنزل |

مُعرَّفة في `lib/app/motion.dart`، وكل مدة تمر عبر `Motion.of` التي تصفّرها عند تقليل الحركة.

### 9.4 كتالوج الحركات

| الموضع | الحركة | المدة | التنفيذ |
| --- | --- | --- | --- |
| فتح شاشة | انزلاق خفيف + ظهور تدريجي (shared axis أفقي) | standard | `PageTransitionsTheme` مع builder موحد |
| دائرة صحة المنزل | الحلقة تمتلئ والرقم يعد من 0 للقيمة | count | `TweenAnimationBuilder<double>` |
| إنجاز مهمة | علامة صح ترتسم، والبطاقة تنكمش وتخرج من القائمة، واهتزاز خفيف | fast ثم standard | `AnimatedList.removeItem` + `HapticFeedback.lightImpact` |
| إضافة جهاز أو غرفة | العنصر يدخل من الأعلى ويتوسع | standard | `AnimatedList.insertItem` + `SizeTransition` |
| سحب للتحديث | مؤشر النظام | — | `RefreshIndicator` (موجود) |
| تحميل أول | هيكل بطاقات ثابت بلا وميض | — | عناصر رمادية بنفس أبعاد المحتوى |
| رفع ملف | شريط تقدم حقيقي بالبايتات، ثم «قيد الفحص» بأيقونة ثابتة | — | `LinearProgressIndicator(value:)` |
| قراءة فاتورة | خط مسح يتحرك فوق الصورة أثناء القراءة فقط | 1200ms متكرر | `AnimationController.repeat` ويتوقف فور النتيجة |
| ورقة سفلية (تسجيل صيانة) | صعود مع نابض خفيف | emphasized | `showModalBottomSheet` مع `AnimationStyle` |
| رسالة نجاح | `SnackBar` يظهر ويختفي بعد 4 ثوانٍ | fast | الافتراضي |
| خطأ في حقل | اهتزاز أفقي قصير للحقل مرة واحدة + النص | 300ms | `TweenSequence` على الإزاحة |
| تعارض نسخة | لا حركة: رسالة ثابتة وزر تحديث | — | `AppMessage` |
| الطوارئ | **لا حركة**. زر الاتصال ثابت وكبير | — | — |
| تبديل المنزل | تلاشي متقاطع للمحتوى | fast | `AnimatedSwitcher` |

### 9.5 اختبار الحركة

- اختبار widget لكل حركة مهمة يتأكد أن الحالة النهائية صحيحة بعد `pumpAndSettle`.
- اختبار يفعّل `disableAnimations` ويتأكد أن الشاشة تعمل بلا انتظار.
- قياس الأداء في وضع profile على جوال حقيقي قبل الإطلاق.

---

## 10. خطة ما بعد 1000 مستخدم

### 10.1 الافتراضات

الأرقام أدناه **افتراضات للتخطيط** لا قياسات، وتُستبدل بأرقام حقيقية بعد أول شهر:

| الافتراض | القيمة |
| --- | --- |
| مستخدم نشط شهريًا | 1,000 |
| منزل لكل مستخدم | 1.3 |
| أجهزة لكل منزل | 20 |
| مستندات لكل منزل | 30 بمتوسط 1.5 ميغابايت |
| صور معاينة لكل منزل في السنة | 60 بمتوسط 0.8 ميغابايت |
| ذروة الاستخدام | 10% من المستخدمين في نفس الساعة |

**التقدير الناتج (من الافتراضات):** نحو 1,300 منزل، و26,000 جهاز، ونحو 58 غيغابايت مستندات، و62 غيغابايت صور معاينة في السنة. قاعدة البيانات نفسها صغيرة (مئات الميغابايتات). **التخزين هو البند الأكبر لا قاعدة البيانات.**

### 10.2 قبل الوصول لـ1000 (إلزامي)

| # | الإجراء | لماذا |
| --- | --- | --- |
| 1 | **بريد مخصص (SMTP)** مثل Amazon SES أو Postmark أو Resend في Supabase Auth | البريد الافتراضي في Supabase للاختبار فقط وحده منخفض جدًا، وكل دخول يحتاج بريدًا |
| 2 | **CAPTCHA** (Cloudflare Turnstile أو hCaptcha) على إرسال رمز الدخول | يمنع استنزاف البريد والرسائل المزعجة |
| 3 | خطة Supabase مدفوعة مع **النسخ الاحتياطي اليومي** وPITR عند الحاجة | لا يُطلق منتج بيانات بلا نسخ |
| 4 | ✅ جدولة جاهزة على GitHub Actions (القسم 3.11)؛ تنتقل إلى Supabase Cron أو خادم صغير عند تجاوز دقائق GitHub | التذكيرات والحذف لا يعملان بلا جدولة |
| 5 | الحاوية جاهزة (`workers/media/compose.yaml`: عامل + ClamAV، بلا صلاحيات، ملفات للقراءة فقط)؛ **يبقى تشغيلها على خادم** | الرفع مطفأ بدونه |
| 6 | ✅ تقارير أعطال بلا بيانات شخصية: رموز فقط، 60 تقريرًا/ساعة لكل شخص، حذف بعد 30 يومًا | معرفة ما يتعطل |
| 7 | ✅ CI على GitHub | منع الانكسار |
| 8 | ✅ فهارس المفاتيح الأجنبية | **منجز** في ترحيل 0032 |
| 9 | ✅ حد محاولات رمز التأكيد | **منجز** في ترحيل 0031 |

### 10.3 من 1,000 إلى 10,000

| المجال | الإجراء |
| --- | --- |
| قاعدة البيانات | تفعيل `pg_stat_statements` ومراجعة أبطأ 20 استعلامًا شهريًا. رفع حجم الحوسبة عند تجاوز 70% من المعالج أو الذاكرة لأسبوع. الاتصال عبر مجمّع Supavisor للعمّال |
| الجداول سريعة النمو | `notifications`، `audit_events`، `outbox_jobs`: سياسة حذف أو أرشفة لما تجاوز 90 يومًا |
| التخزين | صور مصغرة للعرض، والأصل عند الطلب فقط، وقواعد حذف للملفات اليتيمة |
| العمّال | تشغيل أكثر من نسخة: التأجير (`lease`) يمنع معالجة نفس المهمة مرتين، فالتوسع أفقي بلا تعديل |
| الإشعارات | دفعات أكبر لكل تشغيل (حاليًا 20)، ومراقبة نسبة الفشل |
| الأمن | تنبيه عند ارتفاع أخطاء 401/403/429، ومراجعة صلاحيات كل ترحيل جديد (الاختبار موجود) |
| الدعم | صفحة أسئلة شائعة، وبريد دعم، وأداة إدارية تعرض أرقامًا مجمعة فقط |
| المنتج | iOS، والبحث، والوضع الداكن |

### 10.4 من 10,000 إلى 100,000

| المجال | الإجراء |
| --- | --- |
| قاعدة البيانات | نسخة قراءة لتقارير الإدارة والتحليلات. تقسيم `notifications` و`audit_events` حسب الشهر |
| صحة المنزل | الحساب في مهمة خلفية بدل الطلب المباشر عند كل تغيير |
| الملفات | CDN خاص مع روابط موقعة قصيرة العمر عبر البوابة |
| التكلفة | لوحة تكلفة لكل ميزة (التخزين، البريد، الحوسبة) بتنبيهات عند 50/80/100% من الميزانية |
| الموثوقية | بيئة staging منفصلة، ونشر تدريجي للتطبيق (10% ثم 50% ثم 100%)، وأهداف مستوى خدمة: 99.5% نجاح للطلبات، وزمن استجابة p95 أقل من 800ms |
| الفريق | مناوبة للحوادث، و`RUNBOOK.md` لكل تنبيه |

### 10.5 مؤشرات المتابعة

| المؤشر | الحد الذي يستدعي إجراء |
| --- | --- |
| نجاح وصول رمز الدخول | أقل من 98% |
| زمن استجابة RPC (p95) | أكثر من 800ms |
| معالج قاعدة البيانات | أكثر من 70% لأسبوع |
| طابور التذكيرات المتأخر | أكثر من 15 دقيقة |
| مستندات عالقة في الفحص | أكثر من 30 دقيقة |
| معدل الأعطال في التطبيق | أكثر من 1% من الجلسات |
| مساحة التخزين | 80% من الحصة |

### 10.6 التكلفة

لا أسعار في هذا الملف، لأن الأسعار تتغير حسب الخطة والمنطقة. قبل الإطلاق احسب ثلاثة سيناريوهات (منخفض، متوقع، مرتفع) من صفحات الأسعار الرسمية، بالافتراضات في 10.1. البنود: خطة Supabase والحوسبة، والتخزين والنقل، والبريد، واستضافة العمّال، ومراقبة الأعطال. Firebase Cloud Messaging نفسه بلا رسوم.

---

## 11. اقتراحات لتحسين الإنتاجية والتطبيق

### 11.1 إنتاجية التطوير

| # | الاقتراح | الفائدة | الجهد |
| --- | --- | --- | --- |
| P1 | **GitHub Actions**: `npm test` و`flutter analyze` و`flutter test` والفاحص على كل push | لا يدخل كود مكسور، وتوفير ساعة يوميًا من التشغيل اليدوي | منجز |
| P2 | أمر واحد `npm run check` يشغّل كل الفحوص بالترتيب | تقليل الأخطاء البشرية | ساعة |
| P3 | **توليد أنواع Dart من كتالوج الـAPI** (`tools/api-catalogue.mjs`) | لا اختلاف أسماء معاملات بين التطبيق والخادم | 2–3 أيام |
| P4 | بيئة **staging** على Supabase منفصلة عن الإنتاج | تجربة الترحيلات بلا خطر | نصف يوم |
| P5 | **Dependabot أو OSV-Scanner** للحزم | معرفة الثغرات مبكرًا | ساعة |
| P6 | قالب Pull Request فيه: ماذا تغير، الاختبارات، NOT_RUN | مراجعة أسرع | ساعة |
| P7 | **حزمة تصميم** داخلية (ألوان، مسافات، مكونات) بعد اختيار التصميم | شاشات جديدة أسرع وبشكل موحد | 3–5 أيام |
| P8 | **golden tests** للشاشات الرئيسية بخط 100% و200% | اكتشاف كسر التصميم تلقائيًا | يومان |
| P9 | النسخة التجريبية بلا خادم (موجودة الآن) لعرض التطبيق على المستثمرين والمختبرين | عرض فوري بلا حساب | منجز |
| P10 | تثبيت Deno محليًا لفحص دوال Edge | اكتشاف أخطاء الأنواع قبل النشر | ساعة |
| P11 | ربط رسالة `reauth_required` من الخادم بـ`FailureCode.reauthRequired` في طبقة data، ليطلب التطبيق رمزًا جديدًا بدل رسالة «لا تملك صلاحية» | رسالة أوضح عند انتهاء التحدي | منجز |
| P12 | `npm run check:docs` = `node tools/blueprint-check.mjs` داخل CI | هذا الملف لا ينحرف عن الكود | منجز محليًا، يُضاف لـCI |

### 11.2 التطبيق

| # | الاقتراح | لماذا |
| --- | --- | --- |
| A1 | **شاشة «اليوم» كرئيسية** بعد اختيار المنزل: أهم مهمة، ودرجة الصحة، والقادم | المستخدم يعرف وش يسوي خلال ثانيتين |
| A2 | **رحلة بداية موجهة**: منزل ← 3 غرف ← أول جهاز ← أول تذكير | التطبيق الفارغ يُهجر |
| A3 | **مسح الباركود والرقم التسلسلي** بالكاميرا (ML Kit Barcode على الجوال) | إضافة جهاز في ثوانٍ |
| A4 | قالب صيانة جاهز لكل فئة (مكيف: فلتر كل 3 أشهر) مع مصدر واضح | قيمة من اليوم الأول |
| A5 | **قراءة الفواتير العربية** بخدمة سحابية باختيار المستخدم الصريح | أغلب الفواتير المحلية عربية |
| A6 | **تصدير كل بيانات الحساب** (JSON + ملفات) | حق المستخدم في نظام حماية البيانات الشخصية السعودي |
| A7 | **صفحة حذف حساب على الويب** | متطلب Google Play للتطبيقات التي فيها حسابات |
| A8 | الوضع الداكن، وخيار الأرقام العربية (١٢٣) | راحة وتفضيل محلي |
| A9 | **ودجت للشاشة الرئيسية**: المهمة القادمة ورقم الطوارئ | تذكير بلا فتح التطبيق |
| A10 | مشاركة المعاينة كرابط مؤقت مع المالك أو المستأجر | نزاعات التسليم أقل |
| A11 | iOS | نصف السوق تقريبًا |
| A12 | تنبيهات الاستدعاء من مصادر رسمية | ميزة سلامة مميزة (مؤجلة بقرارك) |

---

## 12. العمل في VS Code

**VS Code غير مثبت على هذا الجهاز** (يوجد Visual Studio فقط، وهو لا يدعم Flutter). التثبيت تنزيل يحتاج موافقتك. بعد تثبيته من الموقع الرسمي، أو بهذا الأمر من PowerShell:

```powershell
winget install --id Microsoft.VisualStudioCode -e
```

ثم افتح المشروع:

```powershell
code C:\dev\baity
```

**الموجود في المستودع (`.vscode/`):**

| الملف | المحتوى |
| --- | --- |
| `extensions.json` | يقترح إضافات Flutter وDart وDeno عند فتح المجلد |
| `launch.json` | ثلاث طرق تشغيل: «بيتي — التطبيق» (مع `.env.mobile.json`)، و«بيتي — نسخة تجريبية» (بلا دخول ولا خادم)، و«اختبارات Flutter» |
| `tasks.json` | `server: all tests`، `server: foundation validator`، `server: API catalogue`، `app: analyze`، `app: tests`، `app: format check` |
| `settings.json` | محلي وغير مرفوع: مسار Flutter والتنسيق عند الحفظ |

التشغيل: **Run and Debug** (Ctrl+Shift+D) ← اختر الإعداد ← F5. المهام: Ctrl+Shift+P ← **Tasks: Run Task**.

---

## 13. التحقق

طُلب التأكد من كل شيء بثلاث دورات قبل تسليم الملف. في كل دورة: كل اختبارات التطبيق والخادم، والتحليل، والفاحص، ومطابقة هذا الملف مع الكود آليًا (`tools/blueprint-check.mjs`): كل دالة مذكورة موجودة بنفس معاملاتها وصلاحيتها، وكل رمز خطأ موجود، وكل شاشة ومكون وحالة موجودة، ونصوص رسائل الأخطاء مطابقة حرفيًا، وكل رابط داخلي يعمل.

| الدورة | Flutter | الخادم (Node) | التحليل والتنسيق | الفاحص | مطابقة الملف | ما أُصلح |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 455/455 | 298/298 | نظيف | PASS | 3 مشاكل ثم PASS | في الملف: `reauthRequired` لا تنتجه أي طبقة، الحالة `uploading` غير مستخدمة، أخطاء ورد `notification-device`، فاصلة عربية داخل JSON، مسار ملف غير موجود. في أداة الفحص: خطأان في القراءة |
| 2 | — | — | — | PASS | فحص عكسي: 5 أخطاء مزروعة عمدًا اكتُشفت كلها | **بناء Android فشل**: سكربت التوقيع الجديد لم يُترجم (`java.util` داخل `android {}`). صُحّح وبُني APK بنجاح. مراجعة سطرية لكل تغييرات الكود، والتأكد يدويًا من ادعاءات غير آلية (طول الرمز، مهلة 15 ثانية، دفعة 20) |
| 3 | 455/455 | 298/298 | نظيف | PASS | PASS | لا شيء جديد. `signingReport` يثبت التوقيع بالملف فقط، مسح أسرار لكل ملف متغير بلا نتائج، والملفات السرية المحلية غير مضافة لـGit. تحويل مسار المثال إلى `/` |

**لم يُشغَّل (NOT_RUN):** بناء نسخة release، وDeno check، وفحص ثغرات الحزم، وأي اختبار على Supabase المستضاف أو جوال حقيقي. هذا الملف لا يعني شهادة أمنية.
