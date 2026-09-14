# HANDOFF — بيتي (Baity)

آخر تحديث: 2026-09-13. هذا الملف نقطة البداية لأي جلسة أو مطوّر جديد. التفاصيل الكاملة لكل شريحة في `docs/PHASE_*_REVIEW.md`.

**أحدث حالة (2026-09-14، مساءً):** تصميم «دفتر البيت» مطبّق (خط Almarai، ألوان `BaytiColors`، شاشة «بيتي» الرئيسية، شريط سفلي، سجل زمني `list_home_timeline`، حلقة المصروفات، رموز الحركة). المرحلة 3 من `docs/REMAINING.md` منجزة: عامل حذف ملفات المنازل (`storage:purge` + `due_home_deletions`)، عامل فحص الملفات مع ClamAV في حاوية (`workers/media/compose.yaml`)، CI وجدولة على GitHub Actions، تقارير أعطال بلا بيانات شخصية (0035)، وربط `reauth_required`. **479/479 Flutter، 326/326 Node.** الترحيلات حتى 0035.

**قبلها (2026-09-14):** مراجعة أمن وبيانات كاملة — [التقرير](docs/SECURITY_REVIEW_2026-09-14.md). أُصلحت 4 مشاكل: ترويسة المفتاح السري في `documents-gateway`، وحد محاولات رمز التأكيد (ترحيل 0031)، وتوقيع نسخة الإصدار بمفتاح عام، و61 مفتاحًا أجنبيًا بلا فهرس (ترحيل 0032 مع اختبار دائم). المخطط الكامل للمشروع في [docs/BLUEPRINT.md](docs/BLUEPRINT.md)، وجولات التصميم في `docs/design/`، وإعداد VS Code في `.vscode/`، والنسخة التجريبية بلا دخول في `apps/mobile/demo/main_demo.dart`.

**قبلها:** 8a — قراءة فاتورة إنجليزية على الجوال (ML Kit) مع ترجمة عربية على الجوال، واقتراح المبلغ والتاريخ يملأ نموذج المصروف بعد تأكيد المستخدم. **455/455 Flutter.** قبلها 11e — حذف الحساب بعد مهلة 30 يومًا (ترحيل 0030، عامل `npm run accounts:purge`، شاشة الحذف وشاشة «حسابك مجدول للحذف»). **433/433 Flutter، 292/292 Node، التحليل نظيف.** قبلها 6j — التذكير يظهر حتى والتطبيق مفتوح (flutter_local_notifications 22.3.1 بإذن المالك). قراءة الفواتير على الجوال: ML Kit لا يدعم العربي — القرار عند المالك. قبلها 11d — حذف المنزل يمسح نسخة طوارئه من الجوال، رسالة الخطأ العامة لم تعد تعد بحفظ بيانات النموذج، واكتمل تصميم كل الشاشات (الطوارئ بلا مقدمة عمدًا). **422/422 Flutter، 281/281 Node، التحليل نظيف.** قبلها 11c (سجلات allowlist)، والتصميم الرئيسي و11b. التفاصيل: `docs/PHASE_11D_REVIEW.md`، `docs/PHASE_11C_REVIEW.md`، `docs/DESIGN_HOMES_REVIEW.md`.

**أكبر فجوة معروفة:** لا عامل مستضاف يحذف ملفات المنازل من التخزين (يلزم لحذف المنزل نهائيًا ولإكمال حذف الحساب)، ولم يُجرَّب أي شيء على Supabase المستضاف أو على جوال بعد.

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
7. التقارير بصيغة §63، وبلغة بسيطة للمستخدم (عربي، بلا مصطلحات إنجليزية قدر الإمكان).
8. **لا تقل** «التطبيق خالٍ من الأخطاء». قل فقط: «لا توجد مشاكل معروفة ضمن نطاق الاختبارات المنفذة» حين يكون صحيحًا، واذكر NOT_RUN صراحة.
9. قرار صاحب المشروع: **لقطات الشاشة مسموحة** (لا `FLAG_SECURE`).
10. **السجلات:** استخدم `AppLog` بحقول الـallowlist فقط؛ لا تمرر نص خطأ أو مدخلات مستخدم أو معرّفات. لا `print`/`debugPrint` في `lib`.
11. **الشاشات:** `SectionIntro` + `pagePadding`؛ شاشة الطوارئ بلا مقدمة.

## 4. الحالة الحالية

### Git
- آخر رفع إلى GitHub: انظر `git status -sb`. الـcommits بعد `de09c09`: 6h، 6i، التصميم و11b، 11c، 11d.

### آخر تحقق كامل (2026-09-13)
| الفحص | النتيجة |
| --- | --- |
| `flutter test` | 422/422 |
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
| 11 تقوية الإنتاج | 11a النسخ الاحتياطي؛ 11b التراخيص؛ 11c السجلات؛ 11d مسح نسخ الجهاز ورسائل الخطأ | `PHASE_11A`–`PHASE_11D_REVIEW.md` |
| التصميم | كل الشاشات، **لم يُراجع على جهاز** | `DESIGN_HOMES_REVIEW.md` |
| حذف الحساب | **غير موجود** | `PHASE_11D_REVIEW.md` |

## 5. ما ينتظر صاحب المشروع (مانع)

1. **`google-services.json`** من Firebase console (تطبيق Android بالمعرّف `com.bayti.dev.bayti`) إلى `apps/mobile/android/app/`، ثم: `node tools/firebase-env.mjs`.
2. **مفتاح حساب خدمة Firebase** (سري) — خارج مجلد المستودع، ويُمرَّر بـ`FCM_SERVICE_ACCOUNT_FILE`. الخطوات آخر `docs/DEPLOY_SUPABASE.md`.
3. **رفع Supabase** وفق `docs/DEPLOY_SUPABASE.md`.
4. **قرارات:** حذف الحساب (مصير المنازل والوثائق ومدة الاحتفاظ)، مزود قراءة الفواتير، التشخيص، مصدر الاستدعاءات، نسخة iPhone.
5. **إذن تنزيل** حزمة عرض الإشعار والتطبيق مفتوح (بعد التحقق من إصدارها).

## 6. الخطوات التالية المقترحة

بعد وصول ما سبق:
1. `node tools/firebase-env.mjs`، ثم بناء Android (`flutter build apk --debug`) **بدون محاكي**.
2. تجربة على جوال حقيقي: الدخول، التصميم، التنبيهات، `reminders:sync` ثم `reminders:send`، وقراءة `adb logcat`.
3. استضافة عامل فحص الملفات، ثم تفعيل رفع الوثائق.
4. جدولة دورية للمزامنة والإرسال.
5. حذف الحساب بعد القرارات: ترحيل خادم + اختبارات RLS + شاشة.

## 7. حدود معروفة مفتوحة

- **NOT_RUN عام:** بناء Android كامل، جوال حقيقي، مراجعة بصرية للتصميم، logcat لنسخة release، iOS، أي خدمة مستضافة.
- PDF: همزة يليها تشكيل تُرسم منفصلة؛ ملاحظة تخلط اللغتين قد يختلف ترتيبها؛ الأوقات UTC؛ لا صور داخل PDF.
- التنبيهات: Android فقط؛ لا عرض والتطبيق مفتوح؛ الإرسال متتابع داخل 20 ثانية.
- `purge_expired_exports()` يحتاج تشغيلًا دوريًا على المضيف.
- `cross-platform-transfer` (Android 16 QPR2) غير مضبوط.
- CMake غير مثبت (قد يلزم لبناء pdfrx).
- سجلات حزم الطرف الثالث في release لم تُراجع كلها.

## 8. دروس مثبتة بالتجربة (تجنّب تكرارها)

- **bidi 2.0.13** (داخل pdf 3.13.0) يرمي RangeError عندما تبدأ فقرة بهمزة+تشكيل. الحل `bidiSafe` (U+200F).
- **في PDF لا تضع أرقامًا أو تواريخ داخل نص عربي** — تنقلب. استخدم `_data`/`_time`.
- خط Amiri يأكل المسافة بعد «ر/و» — `wordSpacing: 1.6`.
- pdfium يستخرج اللاتيني المتصل بشرطة داخل سطر عربي بترتيب مختلف؛ علامات الاختبار كلمة واحدة.
- **Google Services Gradle plugin** يُفشل البناء عند غياب `google-services.json`؛ Firebase يبدأ بـ`FirebaseOptions`.
- `allowBackup="false"` وحده لا يمنع النقل من جوال لجوال على Android 12+.
- **`FlutterError.presentError` في release يطبع نص الاستثناء الخام**؛ استدعِه في debug فقط.
- **redactor بأنماط regex لا يكفي** للسجلات؛ استخدم allowlist.
- ماسح `validate-foundation` يرفض أي نص بصيغة رأس PEM حتى في الاختبارات.
- **«حزم ناقصة» ليست بالضرورة ناقصة:** جرّب `flutter pub get --offline --enforce-lockfile`.
- **كل مقدمة تُضاف فوق قائمة تكسر اختبارات تبحث عن عناصر لم تُبنَ بعد:** مرّر (`scrollUntilVisible`) قبل البحث، و`ensureVisible` مرتين عند الحاجة. تحقق من تحذير «would not hit test».
- `scrollUntilVisible(…, 200)` ينزل فقط. `find.byType(X).last` قد يلتقط عنصرًا غير المقصود — استخدم مفاتيح.
- CRLF في `.env.mobile.json` أفشل التحقق سابقًا؛ اكتبه LF.
- Heredoc طويل مع علامات اقتباس في Bash يفشل؛ استخدم أداة Write. سكربت node مضمّن بنص عربي فشل أيضًا.
- Gradle: `-Xmx2G` وKotlin in-process.
- `flutter_secure_storage`: اجمع المفاتيح قبل الحذف.

## 9. خريطة الملفات المهمة الحديثة

| الغرض | الملف |
| --- | --- |
| مسح نسخ الجهاز | `lib/app/device_copies.dart`، `lib/app/sign_out.dart` |
| رسائل الخطأ | `lib/core/failure.dart` |
| السجلات | `lib/core/logging/app_log.dart`، `docs/OBSERVABILITY.md` |
| تصميم الشاشات | `lib/app/widgets/section_intro.dart`، `lib/app/widgets/page_padding.dart`، `homes_overview.dart`، `home_dashboard_layout.dart`، `inventory_overview.dart`، `asset_summary_card.dart`، `maintenance_task_card.dart` |
| عن التطبيق والتراخيص | `lib/app/about_app_page.dart` |
| تسجيل الجوال للتنبيهات | `features/alerts/domain/push_registration.dart`، `data/firebase_push_token_source.dart`، `data/secure_push_device_store.dart`، `lib/app/push_bootstrap.dart` |
| مرسل FCM | `workers/notifications/fcm_sender.mjs`، `send_once.mjs` |
| تعطيل رمز ميت | `supabase/migrations/202609130029_retire_notification_device.sql` |
| تقرير PDF | `features/inspections/data/inspection_pdf.dart`، `assets/fonts/amiri/` |
| نسخة الطوارئ بدون إنترنت | `features/emergency/domain/emergency_offline.dart`، `MonotonicClockChannel.kt` |
| منع النسخ الاحتياطي | `android/app/src/main/res/xml/data_extraction_rules.xml`، `backup_rules.xml` |
| دليل النشر | `docs/DEPLOY_SUPABASE.md`، `docs/FIREBASE_SETUP.md` |
| سجل مختصر زمني | `HANDOFF_PROMPT.txt` (الأحدث في الأعلى) |
