# ربط Firebase بالتطبيق (Android)

يشغّله صاحب المشروع مرة واحدة. لا شيء هنا سري بالمعنى الأمني: القيم الأربع معرّفات عميل، لكنها تبقى محلية ولا تُرفع إلى GitHub.

## 1. تسجيل التطبيق في Firebase

1. افتح مشروعك في [Firebase console](https://console.firebase.google.com/) ← **Add app** ← **Android**.
2. **Android package name:** `com.bayti.dev.bayti` (مطابق حرفيًا).
3. الاسم المستعار: بيتي. حقل SHA-1 غير مطلوب للإشعارات.
4. **Register app** ← **Download google-services.json**.
5. ضع الملف في: `apps/mobile/android/app/google-services.json`
   الملف متجاهل من Git (`apps/mobile/android/.gitignore`).

## 2. نقل القيم إلى إعداد التطبيق المحلي

```bash
node tools/firebase-env.mjs
```

يقرأ الملف ويكتب أربع قيم في `.env.mobile.json` (متجاهل من Git) ويطبع أسماءها وأطوالها فقط:
`FIREBASE_API_KEY`، `FIREBASE_ANDROID_APP_ID`، `FIREBASE_MESSAGING_SENDER_ID`، `FIREBASE_PROJECT_ID`.

`tools/run-mobile.ps1` يمرر الملف كله إلى Flutter، فلا خطوة إضافية.

## لماذا ليس Google Services Gradle plugin

[دليل الإضافة](https://developers.google.com/android/guides/google-services-plugin) يذكر أن البناء يفشل إذا غاب `google-services.json`. التطبيق يبدأ Firebase من القيم الأربع مباشرة (`lib/app/push_bootstrap.dart`)، فالبناء بدون الملف ينجح ويعرض «تنبيهات الهاتف غير مهيأة» بدل أن يتعطل.

## ما يحدث بعد الربط

- لا يُنشأ رمز إشعارات ولا تُجمع Analytics حتى يضغط المستخدم «تفعيل التنبيهات على هذا الجهاز» في إعدادات التذكير ([6h](PHASE_6H_REVIEW.md)).
- **الإرسال من الخادم غير مربوط بعد:** يحتاج حساب خدمة Firebase على الخادم، وهو سر يضبطه صاحب المشروع ضمن أسرار Supabase، في خطوة لاحقة.
