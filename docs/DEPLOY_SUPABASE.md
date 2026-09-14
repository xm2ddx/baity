# رفع قاعدة البيانات وخدمات الخادم إلى Supabase

هذه خطوات يشغّلها صاحب المشروع بنفسه من جهازه، لأنها تحتاج تسجيل دخول وكلمة مرور قاعدة البيانات. لا تُرسل كلمة المرور أو أي مفتاح سري لأحد، ولا تُكتب في المستودع.

المشروع: `nmrlhmpfnxxumyjebngc`. الأداة: Supabase CLI بالإصدار **2.117.0** (تحقق منه في [GitHub](https://github.com/supabase/cli/releases) و[npm](https://www.npmjs.com/package/supabase) بتاريخ 2026-09-13)، وتُشغَّل عبر `npx` دون تثبيت عام.

## قبل البدء: تحقق واحد

1. افتح لوحة Supabase ← **Project Settings** ← **Infrastructure**.
2. انظر إلى **Postgres version**.

الملف `supabase/config.toml` مضبوط على الإصدار **17**. إن كان مشروعك إصدارًا آخر، **توقف** وأخبر المطور قبل أي خطوة، لأن الترحيلات اختُبرت على PostgreSQL 18 محليًا وتفترض 17 على الخادم.

## 1. تسجيل الدخول والربط

افتح **PowerShell** وشغّل:

```powershell
Set-Location C:\dev\baity
npx supabase@2.117.0 login
```

يفتح المتصفح لتسجيل الدخول. بعدها:

```powershell
npx supabase@2.117.0 link --project-ref nmrlhmpfnxxumyjebngc
```

يطلب **كلمة مرور قاعدة البيانات** التي اخترتها عند إنشاء المشروع. تُكتب هنا فقط، ولا تظهر على الشاشة.

## 2. معاينة ثم رفع قاعدة البيانات

معاينة دون تغيير أي شيء:

```powershell
npx supabase@2.117.0 db push --dry-run
```

يجب أن تظهر قائمة الترحيلات من `202609120001_identity_homes.sql` إلى آخرها، دون أخطاء. إن ظهر خطأ، أرسله للمطور ولا تكمل.

ثم الرفع الفعلي:

```powershell
npx supabase@2.117.0 db push
```

## 3. رفع خدمات الخادم الثلاث

```powershell
npx supabase@2.117.0 functions deploy home-reauth --use-api
npx supabase@2.117.0 functions deploy documents-gateway --use-api
npx supabase@2.117.0 functions deploy notification-device --use-api
```

`SUPABASE_URL` ومفاتيح المشروع تُعطى لهذه الخدمات تلقائيًا على Supabase، ولا تُضاف يدويًا. الخدمات تقرأ المفتاح السري بهذا الترتيب: `SUPABASE_SECRET_KEY` إن ضبطته بنفسك، ثم `SB_SECRET_KEY`، ثم المفتاح المحقون تلقائيًا `SUPABASE_SERVICE_ROLE_KEY`. المفتاح الجديد (`sb_secret_…`) يُرسل في ترويسة `apikey` فقط.

**حد رموز التأكيد (ترحيل `202609140031`):** لكل طلب حذف منزل أو نقل ملكية أو حذف حساب 3 إرسالات و5 محاولات رمز كحد أقصى. بعدها يبدأ المستخدم طلبًا جديدًا (10 طلبات في الساعة كحد أقصى). **فهارس المفاتيح الأجنبية (ترحيل `202609140032`)** تُبنى داخل الرفع نفسه، وهذا مناسب ما دامت الجداول صغيرة.

## 4. سر تشفير رموز الأجهزة

خدمة تسجيل الأجهزة تحتاج مفتاح تشفير عشوائيًا. هذه الأوامر تولّده على جهازك وتضعه في Supabase مباشرة، **دون أن يُطبع أو يُحفظ في ملف**:

```powershell
$bytes = New-Object byte[] 32
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
npx supabase@2.117.0 secrets set "DEVICE_TOKEN_ENCRYPTION_KEY=$([Convert]::ToBase64String($bytes))" "DEVICE_TOKEN_KEY_ID=v1"
Remove-Variable bytes
```

فقدان هذا المفتاح لا يسرّب شيئًا: الأجهزة المسجلة تحتاج فقط تسجيلًا جديدًا.

## 5. رسالة رمز الدخول بالبريد

التطبيق يدخل **برمز من 6 أرقام** يُكتب داخل التطبيق، لا برابط. في لوحة Supabase:

1. **Authentication** ← **Sign In / Providers** ← تأكد أن **Email** مفعّل.
2. **Authentication** ← **Email Templates**.
3. في قالبي **Magic Link** و**Confirm signup**، تأكد أن النص يحتوي `{{ .Token }}` (الرمز). يمكن حذف الرابط `{{ .ConfirmationURL }}` من القالبين.

## ما يبقى مطفأً عن قصد

- **رفع المستندات والصور** يبقى مطفأً على الخادم (`private_document_upload = false`) حتى يُشغَّل عامل فحص الملفات. تفعيله قبل ذلك يترك كل ملف «قيد الفحص» للأبد.
- **الإشعارات الفعلية** تحتاج ربط Firebase لاحقًا.

## بعد الانتهاء

أخبر المطور بنتيجة كل خطوة، أو أرسل صورة لأي خطأ، ليشغّل التطبيق على الخادم الحقيقي ويتحقق من الدخول وإنشاء منزل.

## إرسال التذكيرات عبر Firebase

بعد رفع الترحيلات (حتى `202609130029`) وضبط `DEVICE_TOKEN_KEY_ID` و`DEVICE_TOKEN_ENCRYPTION_KEY` للبوابة كما أعلاه:

1. في Firebase console ← ⚙️ Project settings ← **Service accounts** ← **Generate new private key**. يُنزَّل ملف JSON. **هذا سر**: لا تضعه داخل مجلد المستودع، ولا ترسله في المحادثة.
2. على الجهاز الذي يشغّل العامل (PowerShell)، اضبط المتغيرات في الجلسة فقط:

```powershell
$env:SUPABASE_URL = 'https://nmrlhmpfnxxumyjebngc.supabase.co'
$env:SUPABASE_SECRET_KEY = Read-Host 'Supabase secret key'
$env:DEVICE_TOKEN_KEY_ID = 'v1'
$env:DEVICE_TOKEN_ENCRYPTION_KEY = Read-Host 'Device token encryption key (same as the gateway)'
$env:FCM_SERVICE_ACCOUNT_FILE = 'C:\secrets\bayti-fcm.json'
Set-Location 'C:\dev\baity'
npm run reminders:sync
npm run reminders:send
```

`reminders:sync` يجهّز التذكيرات المستحقة، و`reminders:send` يرسل حتى 20 منها ثم يخرج ويطبع أعداد النتائج فقط. لا توجد جدولة تلقائية بعد.

## حذف الحسابات بعد المهلة

بعد رفع الترحيلات حتى `202609130030` يستطيع المستخدم طلب حذف حسابه من التطبيق. الحذف النهائي بعد 30 يومًا ينفذه أمر على الخادم، ويُشغَّل دوريًا (مرة يوميًا تكفي):

```powershell
$env:SUPABASE_URL = 'https://nmrlhmpfnxxumyjebngc.supabase.co'
$env:SUPABASE_SECRET_KEY = Read-Host 'Supabase secret key'
Set-Location 'C:\dev\baity'
npm run accounts:purge
```

يطبع أعدادًا فقط: `deleted` حُذف نهائيًا، `waiting_for_homes` منازل الحساب قيد الحذف (أعد التشغيل لاحقًا)، `blocked` منزل اكتسب أعضاء خلال المهلة ويحتاج نقل ملكية، `failed` تعذر. **حذف المنزل نفسه يحتاج إكمال مهام حذف المنازل** (`finish_empty_home_deletion` بعد إزالة ملفاته من التخزين)؛ لا يوجد عامل مستضاف لذلك بعد.

## تشغيل العمّال تلقائيًا (2026-09-14)

بعد رفع الترحيلات حتى `202609140035`:

**1. المهام الدورية على GitHub** (التذكيرات، تنظيف التخزين وإكمال حذف المنازل، حذف الحسابات). في المستودع على GitHub: **Settings ← Secrets and variables ← Actions ← New repository secret**، وأضف:

| الاسم | القيمة |
| --- | --- |
| `SUPABASE_URL` | `https://nmrlhmpfnxxumyjebngc.supabase.co` |
| `SUPABASE_SECRET_KEY` | المفتاح السري من لوحة Supabase |
| `DEVICE_TOKEN_KEY_ID` | `v1` |
| `DEVICE_TOKEN_ENCRYPTION_KEY` | نفس مفتاح الخطوة 4 |
| `FCM_SERVICE_ACCOUNT_JSON` | محتوى ملف حساب خدمة Firebase كاملًا |

الملف `.github/workflows/scheduled-jobs.yml` يعمل كل 30 دقيقة، ولا يفعل شيئًا قبل ضبط أول سرّين. تقدر تشغّله يدويًا من **Actions ← scheduled jobs ← Run workflow**. يطبع أعدادًا فقط.

**2. فحص الملفات المرفوعة** يحتاج خادمًا صغيرًا عليه Docker (لا يعمل على GitHub لأنه يقرأ ملفات الناس). على الخادم:

```bash
git clone https://github.com/xm2ddx/baity.git && cd baity
printf 'SUPABASE_URL=https://nmrlhmpfnxxumyjebngc.supabase.co\nSUPABASE_SECRET_KEY=%s\n' "<المفتاح السري>" > workers/media/scanner.env
chmod 600 workers/media/scanner.env
docker compose -f workers/media/compose.yaml up -d --build
```

بعد أن تطبع الحاوية أعدادًا (`docker compose -f workers/media/compose.yaml logs scanner`)، فعّل الرفع:

```sql
update public.feature_flags set enabled = true where key = 'private_document_upload';
```

**3. قراءة تقارير الأعطال** (أعداد فقط، بلا هوية أحد) من **SQL Editor**:

```sql
select public.client_error_summary(7);
```
