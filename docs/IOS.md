# بيتي على iPhone

آخر تحديث: 2026-09-14. الحالة: **مشروع iOS جاهز في `apps/mobile/ios`، ولم يُبنَ بعد.** بناء تطبيقات Apple يحتاج جهاز Mac أو خادم Mac، والتطوير الحالي على Windows.

## ما المطلوب منك

| الشيء | لماذا | التكلفة |
| --- | --- | --- |
| جهاز Mac (أو Mac سحابي) عليه **Xcode 15.3 أو أحدث** | Apple لا تسمح ببناء تطبيقات iPhone إلا عبر Xcode، وML Kit يشترط 15.3 | — |
| **Apple ID** | للتشغيل على جوالك للتجربة (التوقيع المجاني صالح 7 أيام) | مجاني |
| **Apple Developer Program** | TestFlight والنشر في App Store، وإشعارات Push | 99 دولارًا سنويًا |
| iPhone بنظام **iOS 15.5 أو أحدث** | أقل إصدار يدعمه ML Kit (قراءة الفواتير) | — |

## الطريقة 1: تشغيله على جوالك من Mac

```bash
git clone https://github.com/xm2ddx/baity.git
cd baity/apps/mobile
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace
```

في Xcode:
1. اختر **Runner** ← **Signing & Capabilities** ← **Team**: حسابك (Apple ID).
2. إن ظهر أن المعرّف `com.bayti.dev.bayti` مستخدم، غيّره لمعرّف يخصك.
3. وصّل الجوال، وفعّل **Developer Mode** من الإعدادات ← الخصوصية والأمان.
4. من الطرفية:

```bash
flutter run --dart-define-from-file=../../.env.mobile.json
```

أو النسخة التجريبية بلا دخول ولا خادم:

```bash
flutter run -t demo/main_demo.dart
```

## الطريقة 2: بلا Mac

1. **بناء تجريبي على GitHub:** من **Actions ← ios build ← Run workflow**. يثبت أن التطبيق يُبنى لـiPhone وللمحاكي، لكنه **لا يُثبَّت على جوال** لأنه غير موقّع.
2. **TestFlight:** يحتاج Apple Developer Program، ثم خدمة بناء Mac سحابية (مثل Codemagic أو Bitrise أو GitHub Actions) مع شهادة التوقيع ومفتاح App Store Connect API مخزنة كأسرار. هذا إعداد لاحق.

## ما يعمل وما لا يعمل على iPhone

| الميزة | الحالة على iPhone |
| --- | --- |
| الدخول، المنازل، الأجهزة، الصيانة، الصحة، المصروفات، السجل، المعاينات، الطوارئ | نفس الكود، مفترض أن يعمل |
| قراءة الفواتير وترجمتها (ML Kit) | مفعّلة. تحتاج iOS 15.5، وأذونات الكاميرا والصور مضافة |
| نسخة الطوارئ بدون إنترنت | مفعّلة بساعة iOS (`MonotonicClock` في `AppDelegate.swift`). تُقفل عند إعادة التشغيل أو تغيير ساعة الجوال، والإقفال هو السلوك الآمن |
| إشعارات التذكير (Push) | **غير مفعّلة بعد.** تحتاج مفتاح APNs (ملف .p8) يُرفع في Firebase ← Cloud Messaging، وملف `GoogleService-Info.plist`، وتفعيل Push Notifications وRemote notifications في Xcode (حسب [وثائق Firebase](https://firebase.google.com/docs/cloud-messaging/flutter/client)) |
| حفظ ملف تصدير المعاينة (JSON أو PDF) | **مخفي على iPhone.** قناة الحفظ مكتوبة لأندرويد فقط؛ البديل لاحقًا زر مشاركة |

## الإعدادات المضافة للمشروع

- الحد الأدنى iOS 15.5 في `project.pbxproj` و`Podfile` (مع استبعاد armv7 كما يطلب ML Kit).
- اسم التطبيق «بيتي»، والعربية لغة التطبيق.
- نصوص أذونات الكاميرا ومكتبة الصور بالعربي.
- قناة `com.bayti/monotonic` في `AppDelegate.swift`: `CLOCK_MONOTONIC` (يستمر أثناء النوم) ووقت إقلاع النظام `kern.boottime`.

## لم يُشغَّل (NOT_RUN)

أي بناء iOS، أو تشغيل على محاكي أو جوال، أو اختبار ML Kit على iPhone، أو قناة الساعة في Swift. أول تشغيل لـ`ios build` على GitHub هو أول تحقق.
