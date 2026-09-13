# HANDOFF — بيتي (Baity)

آخر تحديث: 2026-09-13. هذا الملف نقطة البداية لأي جلسة أو مطوّر جديد. التفاصيل الكاملة لكل شريحة في `docs/PHASE_*_REVIEW.md`.

**أحدث حالة:** 11c — سجلات التطبيق صارت allowlist حرفيًا: `AppLog.failure` لم يعد يكتب نص الخطأ، وتفاصيل أخطاء Flutter تُطبع في debug فقط (release كان يطبع نص الاستثناء الخام). **420/420 Flutter، التحليل نظيف.** قبلها: اكتمل تصميم الشاشات الرئيسية وصفحة التراخيص (11b) وحُلّت مشكلة «الحزم الناقصة» بـ`flutter pub get --offline --enforce-lockfile` دون تنزيل. التفاصيل: `docs/PHASE_11C_REVIEW.md`، `docs/DESIGN_HOMES_REVIEW.md`، `docs/PHASE_11B_REVIEW.md`.

---

## 1. ما هو المشروع

«بيتي» — الملف الصحي والرقمي للمنزل: المنزل والغرف والأجهزة، الوثائق والضمانات، الصيانة وصحة المنزل والمصروفات، التنبيهات والطوارئ، ومعاينات الاستلام والتسليم. عربي أولًا (RTL)، B2C، وفق brief من 63 قسمًا (`docs/REQUIREMENTS.csv`).

- **التطبيق:** Flutter — `apps/mobile` (feature-first، منافذ `HomePorts`/`HomeScope`، controllers بـ`ChangeNotifier`).
- **الخادم:** Supabase — `supabase/migrations` مصدر المخطط الوحيد (29 ترحيلًا)، دوال Edge في `supabase/functions` (`home-reauth`، `documents-gateway`، `notification-device`).
- **العمّال:** `workers/media` (فحص الملفات والصور)، `workers/notifications` (مزامنة التذكيرات وإرسالها).
- **الاختبارات المحلية:** `tools/*.test.mjs` على PostgreSQL حقيقي عبر PGlite، و`apps/mobile/test`.

## 2. المسارات والأدوات

| الشيء | القيمة |
| --- | --- |
| المستودع | `C:\dev\baity` — **مسار ASCII إجباري**؛ الاسم العربي في المسار يُسقط `flutter analyze` على Windows |
| GitHub | `https://github.com/xm2ddx/baity` (خاص)، الفرع `master` |
| Flutter / Dart | 3.47.4 / 3.13.3 في `C:\Users\xm2d\develop\flutter-bayti\bin` — **ليس على PATH** |
| Node | v24 في `C:\Program Files\nodejs` |
| Android SDK | `C:\Users\xm2d\AppData\Local\Android\Sdk` (build-tools 36.0.0، platforms 35/36/37، NDK مثبت) |
| Supabase CLI | 2.117.0 عبر `npx supabase@2.117.0` (غير مثبت عالميًا) |
| مشروع Supabase | ref `nmrlhmpfnxxumyjebngc` |
| معرّف تطبيق Android | `com.bayti.dev.bayti` |
| إعداد العميل المحلي | `C:\dev\baity\.env.mobile.json` (متجاهل من Git، نهايات LF) |

أوامر الفحص:

```bash
cd /c/dev/baity && npm test
```

```bash
cd /c/dev/baity/apps/mobile && flutter pub get --offline --enforce-lockfile && dart format --output=none --set-exit-if-changed lib test && flutter analyze && flutter test
```

```bash
cd /c/dev/baity && node tools/validate-foundation.mjs
```

إن فشل `pub get` فابدأ بـ`--offline --enforce-lockfile`؛ لا تغيّر الإصدارات ولا تنزّل دون إذن.

تشغيل التطبيق (عند الحاجة فقط): `tools/run-mobile.ps1` يمرر `.env.mobile.json` بـ`--dart-define-from-file`.

## 3. قواعد العمل الثابتة (من صاحب المشروع)

1. **لا تخمين للإصدارات.** تحقق من pub.dev/npm/الوثائق الرسمية قبل أي حزمة، وسجّل الدليل في `docs/SOURCES.md`. ثبّت الإصدار الدقيق.
2. **لا أسرار في المستودع أو المحادثة.** لا service_role، لا secret key، لا كلمة مرور قاعدة، لا مفتاح حساب خدمة Firebase. صاحب المشروع يضبطها بنفسه.
3. **الرفع إلى GitHub فقط بطلب صريح** لكل مرة.
4. **التنزيلات تحتاج إذنًا صريحًا.**
5. **لا تشغيل على المحاكي** — طلب المستخدم إيقافه (الذاكرة 16 GB؛ انهار البناء).
6. RLS مع اختبارات سلبية؛ لا بيانات مخترعة؛ المال Decimal؛ الوثائق خاصة.
7. التقارير بصيغة §63، وبلغة بسيطة للمستخدم (عربي).
8. **لا تقل** «التطبيق خالٍ من الأخطاء». قل فقط: «لا توجد مشاكل معروفة ضمن نطاق الاختبارات المنفذة» حين يكون صحيحًا، واذكر NOT_RUN صراحة.
9. قرار صاحب المشروع: **لقطات الشاشة مسموحة** (لا `FLAG_SECURE`).
10. **السجلات:** استخدم `AppLog` بحقول الـallowlist فقط؛ لا تمرر نص خطأ أو مدخلات مستخدم أو معرّفات. لا `print`/`debugPrint` في `lib`.

## 4. الحالة الحالية

### Git
- **آخر رفع إلى GitHub: `de09c09`.** الـcommits المحلية غير المرفوعة: `8fc11f4` (6h)، `d30f2ab` (6i)، `578d0a4` (التصميم و11b)، وcommit 11c. بانتظار موافقة الرفع.

### آخر تحقق كامل (2026-09-13)
| الفحص | النتيجة |
| --- | --- |
| `flutter test` | 420/420 |
| `flutter analyze` / `dart format` | نظيفان |
| `npm test` | 281/281 (لم يتغير الخادم منذ 6i) |
| `validate-foundation` | PASS + 25/25 |
| `aapt2 link` للـmanifest على android-36 | ناجح (6h) |

### المراحل
| المرحلة | الحالة | المرجع |
| --- | --- | --- |
| 0–1 اكتشاف ومعمارية | منجزة | `docs/PHASE_0_1_REVIEW.md` |
| 2 المصادقة والمنازل والصلاحيات | منجزة محليًا | `PHASE_2_REVIEW.md` |
| 3 الغرف والأصول | منجزة محليًا | `PHASE_3_REVIEW.md` |
| 4 الوثائق والضمانات، الرفع، معاينة الصور، عارض PDF | منجزة محليًا | 4a، 4c، 4e، 4f، 4g |
| 5 الصيانة والصحة والمصروفات | منجزة محليًا | 5a، 5b، 5c |
| 6a–6f التنبيهات، التفضيلات، الطابور، المزامنة، تسجيل الأجهزة المشفّر، الطوارئ | منجزة محليًا | 6a–6f |
| 6g نسخة الطوارئ بدون إنترنت (Android) | منجزة | `PHASE_6G_REVIEW.md` |
| 6h تسجيل الجوال لـFirebase | منجزة، **غير مربوطة بمشروع Firebase** | `PHASE_6H_REVIEW.md`، `FIREBASE_SETUP.md` |
| 6i الإرسال من الخادم عبر FCM HTTP v1 | منجزة، **لم تُرسل رسالة حقيقية** | `PHASE_6I_REVIEW.md` |
| 7a–7b المعاينات وصورها | منجزة محليًا | 7a، 7b |
| 7c1 تصدير JSON / 7c2 تقرير PDF عربي (Amiri) | منجزة | 7c1، 7c2 |
| 8–10 OCR، التشخيص، الاستدعاءات | **لم تبدأ** — تحتاج اختيار مزودين وقرارات منتج | `docs/DISCOVERY.md` |
| 11 تقوية الإنتاج | 11a منع النسخ الاحتياطي؛ 11b صفحة التراخيص؛ 11c سجلات بلا بيانات شخصية | `PHASE_11A_REVIEW.md`، `PHASE_11B_REVIEW.md`، `PHASE_11C_REVIEW.md` |
| تصميم الشاشات الرئيسية | منجز ومختبر (widget tests)، **لم يُراجع على جهاز** | `DESIGN_HOMES_REVIEW.md` |

## 5. ما ينتظر صاحب المشروع (مانع)

1. **`google-services.json`** من Firebase console (تطبيق Android بالمعرّف `com.bayti.dev.bayti`) إلى `apps/mobile/android/app/`، ثم: `node tools/firebase-env.mjs` (ينقل القيم إلى `.env.mobile.json` دون طباعتها).
2. **مفتاح حساب خدمة Firebase** (سري) — خارج مجلد المستودع، ويُمرَّر بـ`FCM_SERVICE_ACCOUNT_FILE`. الخطوات آخر `docs/DEPLOY_SUPABASE.md`.
3. **رفع Supabase** وفق `docs/DEPLOY_SUPABASE.md`: تحقق إصدار Postgres (الاختبارات على 18.3، `config.toml` يفترض 17)، `link`، `db push --dry-run` ثم `db push`، رفع الدوال الثلاث، ضبط `DEVICE_TOKEN_ENCRYPTION_KEY` و`DEVICE_TOKEN_KEY_ID=v1`، قالب البريد بـ`{{ .Token }}`.
4. **موافقة رفع** الـcommits المحلية.

## 6. الخطوات التالية المقترحة

بعد وصول ما سبق:
1. تشغيل `node tools/firebase-env.mjs`، ثم بناء Android (`flutter build apk --debug`) **بدون محاكي** والتحقق من توافق إضافات Firebase مع AGP 9.1.
2. تجربة على جوال حقيقي: تسجيل الدخول، التصميم الجديد، تفعيل التنبيهات، `reminders:sync` ثم `reminders:send`، وقراءة `adb logcat` للتأكد من خلوه من البيانات الشخصية.
3. استضافة عامل فحص الملفات، ثم تفعيل علم رفع الوثائق (مطفأ عمدًا).
4. جدولة دورية للمزامنة والإرسال على المضيف (لا يوجد cron).

ممكن بدون حسابات:
- استكمال التصميم لبقية الشاشات (الضمانات، الصحة، المصروفات، الطوارئ، المعاينات، إعدادات التذكير) بنفس `SectionIntro` وعرض أقصى 1008.
- المرحلة 11: حذف النسخ المحلية عند حذف الحساب/المنزل، مراجعة رسائل الخطأ المعروضة للمستخدم، أداء الشاشات.
- عرض الإشعار والتطبيق مفتوح (يحتاج حزمة إضافية بعد التحقق وإذن التنزيل).
- iOS: ساعة موثوقة لنسخة الطوارئ، APNs، حفظ التصدير.

## 7. حدود معروفة مفتوحة

- **NOT_RUN عام:** بناء Android كامل حتى النهاية، جوال حقيقي، مراجعة بصرية للتصميم على جهاز، قراءة logcat لنسخة release، iOS، أي خدمة مستضافة.
- PDF: حرف همزة يليه تشكيل تُرسم همزته منفصلة؛ ملاحظة تخلط اللغتين قد يختلف ترتيبها؛ الأوقات UTC؛ لا صور داخل PDF.
- التنبيهات: Android فقط؛ لا عرض والتطبيق مفتوح؛ الإرسال متتابع داخل 20 ثانية.
- `purge_expired_exports()` يحتاج تشغيلًا دوريًا على المضيف.
- `cross-platform-transfer` (Android 16 QPR2) غير مضبوط؛ يُراجع مع iOS.
- CMake غير مثبت (قد يلزم لبناء pdfrx الأصلي).
- سجلات حزم الطرف الثالث في release لم تُراجع كلها.

## 8. دروس مثبتة بالتجربة (تجنّب تكرارها)

- **bidi 2.0.13** (داخل pdf 3.13.0) يرمي RangeError عندما تبدأ فقرة بهمزة+تشكيل («أُغلق»). الحل `bidiSafe` (U+200F أول كل فقرة). لا يوجد إصدار أحدث.
- **في PDF لا تضع أرقامًا أو تواريخ داخل نص عربي** — تنقلب («2026-09-10» ← «10-09-2026»). استخدم `_data`/`_time` (نص LTR منفصل بجانب العنوان).
- خط Amiri بلا تشكيل كامل يأكل المسافة بعد «ر/و» — `wordSpacing: 1.6`.
- pdfium يستخرج اللاتيني المتصل بشرطة داخل سطر عربي بترتيب مختلف؛ علامات الاختبار كلمة واحدة (`NOTEITEM`).
- **Google Services Gradle plugin** يُفشل البناء عند غياب `google-services.json`؛ لذلك Firebase يبدأ بـ`FirebaseOptions` من `.env.mobile.json`.
- `allowBackup="false"` وحده لا يمنع النقل من جوال لجوال على Android 12+؛ يلزم `dataExtractionRules` و`fullBackupContent`.
- **`FlutterError.presentError` في release يطبع نص الاستثناء الخام** في سجل الجهاز؛ استدعِه في debug فقط.
- **redactor بأنماط regex لا يكفي** للسجلات: لا يلتقط رموز FCM ومفاتيح `sb_…` والهواتف بمسافات والنص العربي. استخدم allowlist.
- ماسح `validate-foundation` يرفض أي نص بصيغة رأس PEM حتى في الاختبارات.
- **«حزم ناقصة» ليست بالضرورة ناقصة:** جرّب `flutter pub get --offline --enforce-lockfile` قبل افتراض الحاجة لتنزيل.
- `scrollUntilVisible(…, 200)` ينزل فقط؛ عنصر فوق الشاشة لا يُبنى ولا يُوجد. `find.byType(X).last` قد يلتقط عنصرًا غير المقصود قبل بناء الهدف — استخدم مفاتيح.
- **`ensureVisible` مرة واحدة قد تتوقف قبل الهدف** في ListView طويل (امتداده مُقدَّر قبل بناء بقية العناصر). مرتان مع `pumpAndSettle` بينهما، وتحقق من تحذير «would not hit test» في السجل.
- CRLF في `.env.mobile.json` أفشل التحقق سابقًا؛ اكتبه LF.
- Heredoc طويل مع علامات اقتباس في Bash يفشل؛ استخدم أداة Write أو سكربتًا في scratchpad. سكربت node مضمّن بنص عربي و`\u0027` فشل أيضًا.
- Gradle: `-Xmx2G` وKotlin in-process بعد انهيار الذاكرة مع المحاكي.
- `flutter_secure_storage` على منصات تعيد خريطتها الحية: اجمع المفاتيح قبل الحذف.

## 9. خريطة الملفات المهمة الحديثة

| الغرض | الملف |
| --- | --- |
| السجلات | `lib/core/logging/app_log.dart`، `test/core/app_log_test.dart`، `docs/OBSERVABILITY.md` |
| تصميم الشاشات | `lib/app/widgets/section_intro.dart`، `homes/presentation/homes_overview.dart`، `home_dashboard_layout.dart`، `assets/presentation/inventory_overview.dart`، `asset_summary_card.dart`، `maintenance/presentation/maintenance_task_card.dart` |
| عن التطبيق والتراخيص | `lib/app/about_app_page.dart` |
| تسجيل الجوال للتنبيهات | `apps/mobile/lib/features/alerts/domain/push_registration.dart`، `data/firebase_push_token_source.dart`، `data/secure_push_device_store.dart`، `lib/app/push_bootstrap.dart` |
| مرسل FCM | `workers/notifications/fcm_sender.mjs`، `send_once.mjs` |
| تعطيل رمز ميت | `supabase/migrations/202609130029_retire_notification_device.sql` |
| تقرير PDF | `apps/mobile/lib/features/inspections/data/inspection_pdf.dart`، `assets/fonts/amiri/` |
| قناة الحفظ Android | `android/app/src/main/kotlin/com/bayti/dev/bayti/InspectionExportChannel.kt` |
| نسخة الطوارئ بدون إنترنت | `lib/features/emergency/domain/emergency_offline.dart`، `MonotonicClockChannel.kt` |
| منع النسخ الاحتياطي | `android/app/src/main/res/xml/data_extraction_rules.xml`، `backup_rules.xml` |
| دليل النشر | `docs/DEPLOY_SUPABASE.md`، `docs/FIREBASE_SETUP.md` |
| سجل مختصر زمني | `HANDOFF_PROMPT.txt` (الأحدث في الأعلى) |
