# تقرير PHASE 2 — Auth + Homes + RLS

التاريخ: 2026-09-12، Asia/Riyadh. الدفعة السابقة أنهت [PHASE 0/1](PHASE_0_1_REVIEW.md) تصميمًا، وبدأت PHASE 2 جزئيًا. هذه الدفعة **أكملت الشريحة الرأسية وأثبتتها بتشغيل فعلي**: قاعدة البيانات والتفويض والتطبيق. ما لم يُشغَّل مذكور صريحًا بـ NOT_RUN، ولا يُحسب ضمن الإنجاز.

الحالة: **PHASE 2 منفذة ومختبرة محليًا، وغير منشورة.** لا مشروع Supabase مستضاف، ولا بناء إصدار، ولا مستخدمون.

## ما كان موجودًا قبل هذه الدفعة

| العنصر | الحالة عند الفحص |
| --- | --- |
| 3 migrations (identity/homes، commands، sensitive commands) | مكتوبة وجيدة البنية، **غير مُشغَّلة** (لا Node ولا Docker على الجهاز) |
| اختبارات قاعدة على PGlite | مكتوبة، **NOT_RUN** |
| تطبيق Flutter | لا يُحلَّل ولا يُبنى: `lib/main.dart` غير موجود، و`widget_test.dart` قالب العدّاد الافتراضي |
| عقد العميل↔الخادم | مكسور: العميل ينادي `list_home_members` وEdge Function `home-reauth` وكلاهما غير موجود |
| المسار | `Documents\ChatGPT\بيتي` — يُسقط `flutter analyze` (analysis server exit 255) |

## ما تغيّر

### 1. البيئة (شرط سابق لأي تحقق)

نُقل المستودع إلى `C:\dev\baity`، وثُبّت Node v24.19.0 (winget/OpenJS) بموافقة صريحة. الدليل على أن المسار كان السبب: نفس الشجرة بعد نسخها إلى مسار ASCII حُلّلت في 12.2s بينما تنهار في المسار العربي. التفاصيل في [DEV_SETUP](DEV_SETUP.md).

### 2. قاعدة البيانات

`supabase/migrations/202609120004_home_directory_queries.sql` — استعلامان للقراءة فقط يسدّان العقد المكسور:

- `list_home_members(home)`: يعيد المالك + الأعضاء. **OWNER/ADMIN** يرون القائمة كاملة، **MEMBER/VIEWER** يرون صفهم فقط (الأسماء بيانات شخصية، §40 تقليل الجمع)، وغير العضو يحصل على مجموعة فارغة لا خطأ — فلا يتسرب وجود المنزل.
- `list_home_invitations(home)`: **OWNER فقط**، ويعيد `state` محسوبة (pending/accepted/expired/revoked) ولا يعيد `token_digest` ولا أي مشتق منه.

كلتاهما `security definer` مع `set search_path=''`، مسحوبتان من `public/anon`، ومحدودتان بـ 100 صف.

أُضيف `supabase/config.toml`: `schemas = ["public"]` فقط — مخطط `private` (التدقيق، الدعوات، تحديات إعادة التحقق، إيصالات العمليات) غير قابل للوصول عبر API، و`verify_jwt = true` لدالة الحافة.

### 3. Edge Function — verifier إعادة التحقق

`supabase/functions/home-reauth/index.ts`: الدالة الوحيدة التي تملك `attest_home_reauth`. تقرأ الهوية من خادم Auth لا من جسم الطلب، ترسل الرمز إلى بريد الحساب نفسه، وتتحقق منه على عميل لا يحتفظ بجلسة ثم تُسقط الجلسة العابرة بـ `scope: 'local'` تحديدًا (النطاق الافتراضي كان سيُخرج المستخدم من كل أجهزته). القرار وبدائله المرفوضة في [ADR-0005](../ADR/0005-reauthentication-verifier.md).

### 4. التطبيق

طبقة التطبيق كاملة لأول مرة: `main.dart` (تهيئة، تخزين آمن للجلسة وللـ PKCE verifier، `publishableKey` بدل `anonKey` المهجور، `detectSessionInUri: false`)، ثم `app/` (تهيئة، ثيم، تبعيات، بوابة جلسة)، `l10n/app_text.dart` (نص عربي في مكان واحد)، `core/logging/app_log.dart` (تسجيل مُنقّى)، وشاشات المنازل: القائمة، الإنشاء/التعديل، تفاصيل المنزل (الأفراد، الدعوات، نقل الملكية، الحذف)، والانضمام برمز دعوة.

العرض بلا منطق: كل تحقق (البريد، الدور، شكل الرمز، الاسم، مفتاح التكرار) في المتحكمات، وكل أمر عبر منفذ مجرد.

### 5. البوابات

ثلاثة workflows جديدة مثبتة بـ SHA: [app](../.github/workflows/app.yml) (format + analyze + tests + بناء إصدار)، [database](../.github/workflows/database.yml) (تطبيق migrations من الصفر + تفويض)، [edge](../.github/workflows/edge.yml) (فحص نوعي + lint).

وأُضيفت بوابة اتساق جديدة في الفاحص: **كل جدول تنشئه migrations يجب أن يكون مصنفًا في العقد وضمن المرحلة المنجزة، وكل جدول مصنف كمنجز يجب أن يوجد فعلًا** — في الاتجاهين. هذه البوابة كشفت انحرافًا قائمًا (أدناه).

## الملفات

| المجموعة | الملفات |
| --- | --- |
| قاعدة البيانات | `supabase/migrations/202609120004_home_directory_queries.sql`، `supabase/config.toml` (جديدان) |
| Edge | `supabase/functions/home-reauth/index.ts` (جديد) |
| التطبيق — جديد | `lib/main.dart`، `lib/app/{app_config,app_theme,app_dependencies,bayti_app}.dart`، `lib/app/widgets/app_states.dart`، `lib/l10n/app_text.dart`، `lib/core/logging/app_log.dart`، `lib/features/auth/data/secure_pkce_storage.dart`، `lib/features/homes/presentation/{homes_page,home_detail_page,home_detail_controller,home_labels,join_home_page}.dart` |
| التطبيق — معدل | `lib/features/homes/domain/{home,home_repository}.dart`، `lib/features/homes/data/supabase_home_repository.dart`، `lib/features/homes/presentation/homes_controller.dart`، `lib/features/auth/presentation/sign_in_page.dart` |
| اختبارات — جديد | `test/support/{fakes,pump}.dart`، `test/core/{app_log_test,operation_id_test}.dart`، `test/features/auth/{auth_controller_test,sign_in_page_test}.dart`، `test/features/homes/{homes_controller_test,home_detail_controller_test,homes_page_test}.dart` |
| اختبارات — محذوف | `test/widget_test.dart` (قالب العدّاد الافتراضي، كان يكسر التحليل) |
| الأدوات والعقود | `tools/normalize-text.mjs` (جديد)، `tools/database.test.mjs`، `tools/validate-foundation.mjs`، `tools/validate-foundation.test.mjs`، `contracts/foundation.json` |
| الوثائق | `docs/DEV_SETUP.md`، `docs/PHASE_2_REVIEW.md`، `ADR/0005-reauthentication-verifier.md` (جديدة)؛ `README.md`، `DATABASE.md`، `docs/SOURCES.md`، `ADR/README.md` |
| CI | `.github/workflows/{app,database,edge}.yml` (جديدة)، `.gitattributes` |

## الاختبارات المنفذة والنتائج

البيئة: Windows 11، Flutter 3.47.4 / Dart 3.13.3، Node v24.19.0.

| الفحص | النتيجة | ما يثبته وحدوده |
| --- | --- | --- |
| `node --test tools/database.test.mjs` | **PASS — 17/17** | PostgreSQL 18.3 حقيقي (PGlite): migrations تُطبَّق من الصفر، وسياسات RLS إيجابية وسلبية معًا. مخطط `auth` **تجهيز** لا GoTrue |
| `dart analyze` (apps/mobile) | **PASS — No issues found** | صفر أخطاء/تحذيرات/معلومات على 34 ملفًا |
| `dart format --set-exit-if-changed` | **PASS** | |
| `flutter test` | **PASS — 42/42** | وحدة + widget: تحقق المدخلات، idempotency، تنظيف الحالة، RTL، live region، تكبير الخط ×2 |
| `node tools/validate-foundation.mjs` | **PASS** | 63 متطلبًا، 48 تصنيف جدول، **11 جدولًا أنشأتها migrations**، 10 متجهات حسابية، 92 رابطًا، 173 ملفًا |
| `node --test tools/validate-foundation.test.mjs` | **PASS — 21/21** | يرفض توسيع النطاق، ادعاء جاهزية الإنتاج، ونشر جدول مرحلة قادمة |
| `flutter build apk --release` | **NOT_RUN** | لا JDK ولا Android platform/build-tools على الجهاز. الخطوة موجودة في CI ولم تُشغَّل بعد |
| بناء iOS | **NOT_RUN** | يحتاج macOS وهويات توقيع |
| تشغيل `home-reauth` فعليًا | **NOT_RUN** | لا Deno محليًا ولا مشروع مستضاف. فحص نوعي في CI فقط |
| GitHub Actions | **NOT_RUN** | لا remote، ولا commit واحد في المستودع بعد |
| `supabase start` / pgTAP / Storage / Auth حقيقي | **NOT_RUN** | لا Docker ولا CLI |
| أداء، جهاز حقيقي، قارئ شاشة، استعادة نسخة، ماسح تبعيات/SBOM | **NOT_RUN** | خطط فقط، معاييرها في [TESTING](../TESTING.md) |

## Security findings

أربع مشاكل حقيقية عُثر عليها وأُصلحت في هذه الدفعة، واحدة منها كشفها اختبار كتبته قبل قراءة الكود:

1. **تسريب بيانات حساب سابق عبر نتيجة متأخرة (HIGH).** في `HomesController`، كانت نتيجة `list()` قيد التنفيذ تُكتب في الحالة مباشرة داخل العملية؛ فإذا وقع `clear()` (خروج أو تبديل حساب) قبل وصولها، تعود منازل الحساب السابق وتُعرض. أُعيدت بنية المتحكم بحيث لا تُطبَّق أي نتيجة إلا بعد فحص الحقبة (epoch). مغطى باختبار `clear drops the previous account data and ignores an in-flight result`.
2. **عقد مكسور بين العميل والخادم (HIGH لجهة التوفر، لا التفويض).** `list_home_members` وEdge Function `home-reauth` كانا مناديين وغير موجودين. القاعدة كانت ترفض بشكل صحيح (fail closed) لكن الميزة كانت معطلة. أُضيفت الدالتان مع اختبارات سلبية: MEMBER/VIEWER لا يعدّان الأفراد، ADMIN لا يرى الدعوات، غير العضو يحصل على فراغ، ولا يظهر `token`/`digest` في أي مفتاح مُعاد.
3. **نطاق خروج خاطئ محتمل في verifier (MEDIUM، وقائي).** التحقق من الرمز يُنشئ جلسة عابرة؛ استخدام `signOut()` بنطاقه الافتراضي كان سيُخرج المستخدم من كل أجهزته كأثر جانبي لتأكيد عملية. النطاق الآن `local` صريح ومعلّق عليه.
4. **انحراف بين المخطط والتصميم (MEDIUM).** `revoked_sessions` و`ownership_acceptances` موجودان في SQL وغير مصنفين في العقد، و`feature_flags` مصنف كمنجز وغير موجود. صُنّف الأول، وأُجّل الثاني إلى المرحلة 3 صريحًا، وأُضيفت بوابة تمنع تكرار الانحراف في الاتجاهين.

إضافات تصليب: `anonKey` المهجور استُبدل بـ `publishableKey`؛ الجلسة و**PKCE verifier** كلاهما في مخزن النظام الآمن (`first_unlock_this_device`، بلا مزامنة iCloud)؛ `detectSessionInUri: false` يُغلق سطح الروابط العميقة في مرحلة لا تنشر أي رابط؛ أخطاء المزود تُترجم إلى مجموعة مغلقة ولا تصل نصوص SQL أو رسائل المزود إلى الواجهة.

مشكلة جودة عُثر عليها أيضًا: **بايت NUL حرفي** داخل ملف Dart (فاصل حمولة مفتاح التكرار) جعل الأدوات تعامله كملف ثنائي؛ أُزيل واستُبدل بترميز مسبوق بالطول لا يمكن لاسم أن يحاكي به زوجًا آخر.

**لا أدّعي عدم وجود ثغرات Critical/High.** لم يُشغَّل ماسح تبعيات، ولا اختبار اختراق، ولا Auth/Storage حقيقي، ولا الدالة الحافة. ما أدّعيه: لا توجد مشاكل معروفة ضمن نطاق الاختبارات المنفذة أعلاه.

## Privacy findings

- **أسماء أفراد المنزل**: التعداد محصور بالمالك والمسؤول على الخادم؛ بقية الأدوار ترى صفها فقط. بريد الأعضاء **لا يُعاد إطلاقًا**؛ `invited_email` يظهر للمالك الذي كتبه وحده.
- **رمز الدعوة**: يُعرض مرة واحدة، لا يُخزَّن على الجهاز ولا يُسجَّل. الخادم يحتفظ بالبصمة فقط.
- **التسجيل**: `AppLog.redact` يشطب البريد والرموز وJWT وسلاسل الأرقام، مع اختبارات؛ الدالة الحافة تسجّل `correlation_id` فقط ولا تسجّل رمزًا أو بريدًا.
- لا عنوان، لا موقع جغرافي، لا تحليلات، لا مراسل أعطال، ولا وثائق أو صور في هذه المرحلة.
- **خطر متبقٍ مصرّح به**: نسخ رمز الدعوة يضعه في حافظة النظام، وقد تحفظه بعض الأجهزة في سجل الحافظة. العملية بمبادرة المستخدم وبتحذير مكتوب، والبديل (مشاركة بلا نسخ) مؤجل.

## Performance findings

لا قياسات أداء. ما تحقق: كل شاشة تُجري رحلتين على الأكثر (أمر + إعادة قراءة)؛ الاستعلامات محدودة بـ 100 صف؛ اختبارات widget تؤكد سلامة التخطيط عند تكبير الخط ×2 وبلا استثناءات تجاوز. لا أرقام latency لأنه لا خدمة حقيقية بعد.

## Known risks

1. **إعادة التحقق غير مثبتة تشغيليًا.** حتى نشر `home-reauth`، الحذف ونقل الملكية سيفشلان بخطأ واضح. الفشل آمن (القاعدة ترفض)، لكن الميزة **ليست Done**.
2. **فارق إصدار PostgreSQL**: الاختبارات على 18.3، و`config.toml` يفترض 17، وإصدار المشروع المستضاف مجهول. يجب إغلاقه قبل أول migration مستضافة.
3. **بناء الإصدار لم يُشغَّل** محليًا (لا JDK/Android SDK)، وiOS يحتاج macOS.
4. **لا commit في المستودع بعد.** كل الملفات untracked، أي أن شرط «migrations مُدارة بـ Git» (§49) وبوابات CI غير فعّالة حتى أول commit وremote. هذا أول إجراء مطلوب.
5. **PGlite ليس Supabase**: `auth.users`/`auth.sessions` تجهيز اختباري. حدود المعدل، تأكيد البريد، تدوير الـ refresh token، وسلوك GoTrue الحقيقي غير مختبرة.
6. **مفاتيح الإيقاف (`feature_flags`) مؤجلة** إلى المرحلة 3 — مقبول الآن لأن لا مزود خارجي ولا نشر، وغير مقبول قبل أي إطلاق.
7. الترجمة في ملف Dart واحد لا ARB؛ الانتقال إلى gen-l10n عند إضافة لغة ثانية.

## Next

**إغلاق PHASE 2:** أول commit + remote، تشغيل الـ workflows الثلاثة، إنشاء مشروع Supabase وتسوية إصدار PostgreSQL، نشر `home-reauth` وإعادة اختبار الحذف/النقل فعليًا، ثم بناء إصدار Android (وiOS على macOS).

**PHASE 3 — Rooms + Assets** يبدأ بعد ذلك: شجرة الغرف/الأدوار، الأصول مع `asset_identifiers` و`asset_metadata` وحقول provenance (value/confidence/source/verification)، وسياسات VIEWER على الصف الأساسي، مع نفس دورة LOOP: تصميم → تنفيذ → format/analyze → وحدة/widget → اختبارات تفويض سلبية → أمن/خصوصية → RTL/وصولية → تقرير.
