# Developer setup

بيئة مثبتة ومشغّلة فعليًا بتاريخ **2026-09-12**. الإصدارات وأدلتها في [SOURCES](SOURCES.md).

## المسار — قيد إلزامي

جذر المستودع: **`C:\dev\baity`** (ASCII، قصير).

السبب ليس تفضيلًا: عندما كان المستودع في `Documents\ChatGPT\بيتي` كان `flutter analyze` ينهار بـ `analysis server exited with code 255`، ونفس الشجرة بعد نسخها إلى مسار ASCII حلّلت بنجاح في 12.2 ثانية. Gradle وسلاسل أدوات Android تتأثر بالمثل. اسم التطبيق «بيتي» يبقى في الواجهة والوثائق؛ المسار فقط لاتيني.

## المثبت حاليًا

| الأداة | الإصدار | الموقع |
| --- | --- | --- |
| Flutter | 3.47.4 (stable، revision 9584c6713b) | `C:\Users\<user>\develop\flutter-bayti` |
| Dart | 3.13.3 (bundled) | مع Flutter |
| Node.js | v24.19.0 + npm 11.17.0 | `C:\Program Files\nodejs` |
| Git | 2.55.0.windows.5 | نظام |

أضف Flutter وNode إلى `PATH` في الجلسة:

```powershell
$env:Path = "C:\Program Files\nodejs;$env:HOMEPATH\develop\flutter-bayti\bin;$env:Path"
```

## غير مثبت — وما يعنيه

| ناقص | الأثر المباشر | البديل المستخدم الآن |
| --- | --- | --- |
| JDK + Android platform/build-tools | `flutter build apk` لا يعمل محليًا | خطوة `flutter build apk --release` في [app workflow](../.github/workflows/app.yml) |
| Xcode / macOS | لا بناء iOS | مؤجل؛ يحتاج جهاز macOS وهويات توقيع |
| Docker + Supabase CLI | لا `supabase start`، ولا تشغيل Edge Functions محليًا | اختبارات القاعدة تعمل على PostgreSQL حقيقي داخل العملية عبر PGlite؛ Edge Function يُفحص نوعيًا في CI |

## الأوامر

```bash
# 1) قاعدة البيانات والتفويض — PostgreSQL 18.3 داخل العملية، بلا Docker
npm ci
node --test tools/database.test.mjs

# 2) اتساق التصميم مع المنفَّذ (يمنع نشر جداول مراحل قادمة)
node tools/validate-foundation.mjs
node --test tools/validate-foundation.test.mjs

# 3) التطبيق
cd apps/mobile
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

تنسيق ملفات النصوص (LF، بلا مسافات لاحقة) يُصلح آليًا:

```bash
node tools/normalize-text.mjs
```

## تشغيل التطبيق على جهاز

لا قيم افتراضية للاتصال: البناء بلا `--dart-define` يعرض شاشة «الإعداد غير مكتمل» بدل التحدث إلى بيئة خاطئة.

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable-key>
```

المفتاح المنشور ليس سرًا (التفويض من RLS لا من حيازة المفتاح)، ومع ذلك لا يُكتب في المستودع. `SUPABASE_SERVICE_ROLE_KEY` لا يوجد في التطبيق إطلاقًا؛ مكانه الوحيد أسرار Edge Functions على الخادم.

## قبل أول migration على مشروع مستضاف

1. أثبت إصدار PostgreSQL للمشروع الفعلي، وسوِّ `supabase/config.toml` (`major_version`) معه. الاختبارات المحلية تعمل على 18.3 وهو **أحدث** من افتراض الملف (17) — هذا فارق يجب إغلاقه لا تجاهله.
2. طبّق migrations على staging أولًا (`supabase db reset` ثم `supabase test db` عند توفر CLI).
3. انشر `home-reauth` واحقن أسراره، ثم أعد اختبارات إعادة التحقق فعليًا قبل عرض الحذف/النقل لأي مستخدم.
