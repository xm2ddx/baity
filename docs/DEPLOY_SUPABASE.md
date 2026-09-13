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

`SUPABASE_URL` ومفاتيح المشروع تُعطى لهذه الخدمات تلقائيًا على Supabase، ولا تُضاف يدويًا.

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
