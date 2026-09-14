# Official sources and version evidence

Checked: **2026-09-12 (Asia/Riyadh)**. المصادر أدناه رسمية أو صفحات الحزم التي تديرها الجهة الناشرة. نتائج البحث ليست lockfiles؛ لا تثبيت package أو SDK في PHASE 0/1. ملاحظات التصميم الخاصة ببيتي ليست ضمانات صادرة من المزود.

## Versions and environment

| Component | Evidence observed | Decision |
| --- | --- | --- |
| Flutter | **حُسم في PHASE 2 (2026-09-12):** release manifest الرسمي `releases_windows.json` أعاد `current_release.stable = 9584c6713b324636289d067944a46fd6b49df14b` وصفًا لـ 3.47.4 بتاريخ 2026-09-11؛ و[tags](https://github.com/flutter/flutter/tags) أظهر 3.47.4 كأحدث stable و3.48.0-*.pre كـ pre-release فقط | **3.47.4 مثبت ومشغل محليًا**: `flutter --version` أكد revision 9584c6713b — نفس hash الـ manifest. CI يثبّت نفس الرقم |
| Dart | نفس manifest أعاد `dart_sdk_version = 3.13.3` لـ 3.47.4، و[Announcing Dart 3.13](https://dart.dev/blog/announcing-dart-3-13) أكد الإصدار | bundled Dart 3.13.3؛ `environment.sdk` في pubspec مقيد بـ `>=3.13.3 <4.0.0` ولا يُختار Dart مستقلًا |
| supabase_flutter | [official publisher package](https://pub.dev/packages/supabase_flutter) عرض stable 2.17.2؛ وقراءة الحزمة محليًا أكدت أن `anonKey` **deprecated** لصالح `publishableKey`، وأن `LocalStorage`/`GotrueAsyncStorage` هما نقطتا الاستبدال الآمن | 2.17.2 مثبت وناجح في `pub get` + analyze + tests؛ استُخدم `publishableKey` وتجاهُل الـ deprecated؛ prerelease 3.x مستبعد |
| image_picker | [pub.dev](https://pub.dev/packages/image_picker) (2026-09-13): stable 1.2.3، الناشر الموثق flutter.dev، ترخيص Apache-2.0 وBSD-3-Clause، Android SDK 24+ وiOS 13+، ومفتاحا Info.plist للكاميرا والصور مطلوبان | **1.2.3 مثبت** في 4e مع `requestFullMetadata: false`؛ minSdk الافتراضي في Flutter 3.47.4 هو 24 (FlutterExtension.kt) وهدف iOS في المشروع 15.0؛ لم يُبنَ أو يُجرَّب على جهاز بعد |
| file_selector | [pub.dev](https://pub.dev/packages/file_selector) (2026-09-13): stable 1.1.0، الناشر الموثق flutter.dev، ترخيص BSD-3-Clause، Android SDK 21+ وiOS 12+ | **1.1.0 مثبت** في 4e لاختيار PDF/JPEG/PNG؛ النوع يُحدَّد من البايتات لا من فلتر الاختيار؛ لم يُجرَّب على جهاز بعد |
| Supabase/PostgreSQL/CLI | [Supabase CLI v2.117.0](https://github.com/supabase/cli/releases) (2026-09-07)؛ [JWT claims reference](https://supabase.com/docs/guides/auth/jwt-fields) أكد وجود `session_id` و`aal` — وهو أساس `private.current_actor()`؛ اختبارات القاعدة تشغّل PostgreSQL 18.3 (PGlite 0.5.8) | CLI/Docker غير مثبتين محليًا بعد. **فارق إصدار معلن:** الاختبارات على PG18.3 بينما `config.toml` يفترض major 17؛ يجب إثبات إصدار المشروع المستضاف وتسوية الاثنين قبل أول migration مستضافة |
| Reauthentication | [verifyOtp](https://supabase.com/docs/reference/javascript/auth-verifyotp) لا يقبل `type: 'reauthentication'`؛ nonce الخاص بـ reauthenticate() يُستهلك عبر تحديث كلمة المرور فقط | لا كلمة مرور في هذا المنتج، فاعتُمد رمز بريد لمرة واحدة يتحقق منه verifier على الخادم — [ADR-0005](../ADR/0005-reauthentication-verifier.md) |
| Edge runtime / workers | [limits](https://supabase.com/docs/guides/functions/limits) | runtime الفعلي وتوافق workers يفحصان قبل اختيار حزم؛ فصل CPU-heavy work |
| GitHub checkout | [v7.0.1 release](https://github.com/actions/checkout/releases/tag/v7.0.1)، official API latest أعاد tag وpublished_at 2026-07-20T15:10:05Z؛ git ls-remote أكد 3d3c42e5aac5ba805825da76410c181273ba90b1 | pinned في workflow الوثائق فقط |
| Local tools | Flutter 3.47.4 / Dart 3.13.3 (مثبت في `C:\develop\flutter-bayti`)، Node v24.19.0 + npm 11.17.0 (winget، OpenJS)، Git 2.55.0.windows.5؛ Supabase CLI وDocker وJDK وAndroid platform/build-tools **غير مثبتة** | analyze/format/test تعمل محليًا؛ اختبارات القاعدة تعمل عبر PGlite بلا Docker؛ `flutter build apk --release` محليًا **NOT_RUN** (لا JDK/SDK) ويُغطى في CI |
| GitHub Actions (جديد) | `actions/setup-node` v7.0.0 = `820762786026740c76f36085b0efc47a31fe5020`، `subosito/flutter-action` v2.23.0 = `1a449444c387b1966244ae4d4f8c696479add0b2`، `denoland/setup-deno` v2.0.5 = `22d081ff2d3a40755e97629de92e3bcbfa7cf2ed` (GitHub tags API، 2026-09-12) | مثبتة بـ SHA في [app](../.github/workflows/app.yml) و[database](../.github/workflows/database.yml) و[edge](../.github/workflows/edge.yml) |

في PHASE 0/1 أعادت محاولة قراءة manifest الإصدارات NoSuchKey، فلم يُثبَّت أي إصدار اعتمادًا على تخمين. في PHASE 2 نجحت القراءة من المسار الصحيح (`releases_windows.json`) وطابق `current_release.stable` ما أظهره `flutter --version` بعد التثبيت (revision `9584c6713b`)، فأصبح الـ pin مسندًا بدليلين مستقلين لا بصفحة footer.

**درس بيئة مثبت بالتجربة:** المستودع كان في مسار يحتوي اسمًا عربيًا (`Documents\ChatGPT\بيتي`)، وكان `flutter analyze` ينهار هناك بـ `analysis server exited with code 255`، بينما نفس الشجرة بعد نسخها إلى مسار ASCII حلّلت في 12.2s. المستودع الآن في `C:\dev\baity`. لا تُعِد مسارًا غير ASCII لجذر مشروع Flutter على Windows.

## Decisions backed by sources

| المصدر | ما تحقق وكيف يؤثر |
| --- | --- |
| [Flutter architecture](https://docs.flutter.dev/app-architecture/guide) | فصل UI/data؛ نعزل domain لتعقيد بيتي |
| [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security) | grants وpolicies معًا، exposed schemas وviews تحتاج مراجعة؛ service role يتجاوزها |
| [Storage access](https://supabase.com/docs/guides/storage/security/access-control) | policies على storage.objects؛ لا paths عامة كحماية |
| [Private buckets](https://supabase.com/docs/guides/storage/buckets/fundamentals) | authenticated/private access؛ لا public invoice bucket |
| [Storage downloads](https://supabase.com/docs/guides/storage/serving/downloads) | signed URLs حتى expiry ولا يبطلها تغيير Auth key؛ لذلك broker checks |
| [Auth sessions](https://supabase.com/docs/guides/auth/sessions) | token قد يبقى بعد signout؛ session_id verification عند الحاجة |
| [Backups](https://supabase.com/docs/guides/platform/backups) | Storage bytes منفصلة عن DB backup؛ restore plan يشملهما |
| [Regions](https://supabase.com/docs/guides/platform/regions) | تحقق region قبل البيانات الحقيقية؛ لا ادعاء إقامة سعودية |
| [MASVS](https://mas.owasp.org/MASVS/)، [MASTG](https://mas.owasp.org/MASTG/)، [MASWE](https://mas.owasp.org/MASWE/) | baseline validation/testing/weakness mapping، لا شهادة جاهزة |
| [SDAIA knowledge center](https://dgp.sdaia.gov.sa/wps/portal/pdp/knowledgecenter/) | مصدر PDPL/اللائحة والنقل؛ مراجعة operator/privacy مطلوبة قبل الإنتاج |
| [Apple privacy details](https://developer.apple.com/app-store/app-privacy-details/)، [Google Data Safety](https://support.google.com/googleplay/android-developer/answer/10787469) | disclosures تُبنى على الجمع الفعلي والأطراف الثالثة |
| [GitHub secure use](https://docs.github.com/en/actions/reference/security/secure-use)، [checkout](https://github.com/actions/checkout) | pin SHA وتقليل token permissions وعدم تشغيل PR غير موثوق بامتيازات الإنتاج |

## Package admission checklist

عند الحاجة فقط: official package/publisher + latest stable evidence + license/maintenance/advisories + platform/min SDK compatibility + transitive graph + privacy/network behavior + lock/checksum + اختبارات release. اعتُمدت في 4e حزمتا image_picker وfile_selector من ناشر flutter.dev، وflutter_secure_storage مثبتة منذ مرحلة سابقة. اعتُمدت مكتبة PDF في 4g كما أدناه. OCR/encrypted DB/push/router/state libraries لم تعتمد بعد. لا تستخدم `latest` غير مقيد في CI.

## 4g — PDF (2026-09-13)

راجعت [صفحة pdfrx 2.6.1](https://pub.dev/packages/pdfrx/versions/2.6.1) ووثائق PdfDocument وPdfDocumentRefData والمصدر المثبت. الناشر espresso3389.jp، الترخيص MIT. ثبتنا 2.6.1 صراحة وملف lock؛ تبعيات المحرك المحلولة pdfrx_engine 0.6.0 وpdfium_flutter/pdfium_dart 0.3.0. يدعم محركها منصات الجوال المستهدفة، لكن بناء Android/iOS لم يُنفذ في هذه الجولة، فلا ادعاء بتوافق إصدار الإنتاج بعد.
يُستخدم مسار البيانات في الذاكرة فقط، مع تعطيل تحديد النص وعدم إضافة معالج روابط أو مدير تنزيل خطوط. ضُبط حد التحميل الأصلي إلى 20 MiB ليتطابق مع حد المستند، وميزانية صور الصفحات 32 MiB. اختُبر فتح PDF فعلي والتنقل ودورة حياة العارض على مضيف Windows؛ التفاصيل في [4g](PHASE_4G_REVIEW.md).

## 7c2 — تقرير المعاينة PDF (2026-09-13)

| العنصر | ما تحقق وكيف | القرار |
| --- | --- | --- |
| pdf | [pub.dev/packages/pdf](https://pub.dev/packages/pdf): stable 3.13.0 (2026-06-16)، الناشر nfet.net، ترخيص Apache-2.0، سجل التغييرات يذكر دعم الكتابة العربية منذ 1.9.0 وRTL في 3.10.5 | **3.13.0 مثبت** بـ`flutter pub add pdf:3.13.0`؛ تبعيات محلولة جديدة: bidi 2.0.13، barcode 2.2.9، qr 3.0.2، image 4.9.2، archive 4.0.9، xml 7.0.1، path_parsing 1.1.0 (ملف lock) |
| bidi | [pub.dev API](https://pub.dev/api/packages/bidi): آخر إصدار 2.0.13 (2025-04-03)؛ pdf 3.13.0 يطلب `^2.0.10` | **خلل مثبت بالتجربة:** يرمي RangeError عندما تبدأ الفقرة بحرف همزة/مدة يليه تشكيل («أُغلق»، «إِ»)؛ 657 من 30000 نص عشوائي. لا إصدار أحدث يصلحه، فأُضيفت علامة RLM غير مرئية أول كل فقرة (`bidiSafe`) → 0 من 30000، ولا تبقى العلامة في النص المرسوم |
| خط Amiri | [google/fonts/ofl/amiri](https://github.com/google/fonts/tree/main/ofl/amiri): Amiri-Regular.ttf (431116 بايت، sha256 `ab391c4147d054c48976e98322ad0eefe1427aa0e0502a12a4c75d80a70cfcd7`)، Amiri-Bold.ttf (413480 بايت، sha256 `cfccb794268e7d573d857e6d6a67f89cf8a053e8ffd85dfa0c8ec1bb36fc4827`)، OFL.txt (sha256 `72de68e5954f4fdd24702292ef5a32f003ca960ec9330dc86e5eefb5dffb9b22`) | ترخيص SIL OFL 1.1، الملفات والترخيص في `apps/mobile/assets/fonts/amiri/`. فحص جدول cmap: كل أشكال الحروف العربية U+FE80–FEFC موجودة في الوزنين، مع الأرقام العربية واللاتينية وU+200E/200F |

## 11a — منع النسخ الاحتياطي في Android (2026-09-13)

| العنصر | ما تحقق وكيف | القرار |
| --- | --- | --- |
| Android Auto Backup | [developer.android.com/identity/data/autobackup](https://developer.android.com/identity/data/autobackup) (آخر تحديث 2026-02-26): `allowBackup` افتراضيًا true؛ للتطبيقات التي تستهدف API 31+ قد لا يوقف `allowBackup="false"` النقل من جهاز لجهاز على بعض الأجهزة؛ Android 12+ يقرأ `dataExtractionRules` (أقسام cloud-backup وdevice-transfer، والقسم الغائب يعني نقل كل شيء)، وAndroid 11 وأقل يقرأ `fullBackupContent`؛ نطاقات exclude التسعة | `allowBackup="false"` + استبعاد كل النطاقات في الملفين. `cross-platform-transfer` (Android 16 QPR2، API 36.1) لم يُضف: يتطلب معرّفات تطبيق iOS غير موجودة |
| flutter_secure_storage 11.1.1 | README في الحزمة المثبتة: النسخ الاحتياطي يسبب `InvalidKeyException: Failed to unwrap key` ويوصي بـ`allowBackup="false"` | متوافق مع القرار |
| إصدارات SDK | FlutterExtension.kt في Flutter 3.47.4: compileSdk 36، targetSdk 36، minSdk 24 | لذلك يلزم الملفان معًا |

## 6h — Firebase Cloud Messaging على Android (2026-09-13)

| العنصر | ما تحقق وكيف | القرار |
| --- | --- | --- |
| firebase_core / firebase_messaging | [pub.dev API](https://pub.dev/api/packages/firebase_messaging): firebase_core 4.14.0 وfirebase_messaging 16.6.0 (نُشرا 2026-08-24)، الناشر الموثق firebase.google.com، SDK `^3.6.0` وFlutter `>=3.27.0` | **مثبتان بالإصدار الدقيق**؛ تبعيات محلولة: _flutterfire_internals 1.3.77، firebase_core_platform_interface 8.1.1، firebase_core_web 3.11.0، firebase_messaging_platform_interface 4.10.0، firebase_messaging_web 4.2.5 |
| متطلبات Android للحزم | من الوسوم `firebase_core-v4.14.0` و`firebase_messaging-v16.6.0` في github.com/firebase/flutterfire: `local-config.gradle` يحدد minSdk 23؛ manifest الحزمة يضيف INTERNET وWAKE_LOCK وACCESS_NETWORK_STATE وPOST_NOTIFICATIONS | متوافق مع minSdk 24 للتطبيق؛ لا حاجة لإضافة إذن يدويًا |
| FCM Flutter client | [firebase.google.com/docs/cloud-messaging/flutter/client](https://firebase.google.com/docs/cloud-messaging/flutter/client) (آخر تحديث 2026-09-10): منع الإنشاء التلقائي على Android يتطلب تعطيل `firebase_messaging_auto_init_enabled` و`firebase_analytics_collection_enabled` معًا؛ `setAutoInitEnabled(true)` يعيد التفعيل ويبقى بعد إعادة التشغيل | الإعدادان مطفآن في manifest، ويُفعَّل الإنشاء بعد موافقة المستخدم |
| Firebase Android setup | [firebase.google.com/docs/android/setup](https://firebase.google.com/docs/android/setup) (آخر تحديث 2026-09-10): Google services plugin 4.5.0؛ رفع minSdk إلى 26 مذكور فقط لمشاريع AGP 4.2 أو أقدم | لا ينطبق (AGP 9.1.0) |
| Google services Gradle plugin | [developers.google.com/android/guides/google-services-plugin](https://developers.google.com/android/guides/google-services-plugin) (آخر تحديث 2026-09-10): البناء يفشل عند غياب `google-services.json` | **لم تُضف الإضافة**؛ Firebase يبدأ بـ`FirebaseOptions` من `.env.mobile.json` حتى يبقى البناء بدون الملف ممكنًا |

## 6i — الإرسال عبر FCM HTTP v1 (2026-09-13)

| المصدر | ما تحقق | القرار |
| --- | --- | --- |
| [FCM send v1](https://firebase.google.com/docs/cloud-messaging/send/v1-api) (آخر تحديث 2026-09-10) و[projects.messages.send](https://firebase.google.com/docs/reference/fcm/rest/v1/projects.messages/send) (2026-09-08) | `POST https://fcm.googleapis.com/v1/projects/{id}/messages:send`، نطاق `https://www.googleapis.com/auth/firebase.messaging`، رأس `Authorization: Bearer`، والرد الناجح `{"name": ...}` | رسالة `token` + `notification{title,body}` فقط؛ `name` هو معرّف المزود |
| [OAuth 2.0 for service accounts](https://developers.google.com/identity/protocols/oauth2/service-account) | JWT بـ`alg: RS256`، مطالبات iss/scope/aud=`https://oauth2.googleapis.com/token`/iat/exp (حد أقصى ساعة)، ثم POST بـ`grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer`؛ الرد `access_token` و`expires_in` | مُنفَّذ بـ`node:crypto` دون مكتبة؛ يُعاد استعمال الرمز حتى دقيقة قبل انتهائه |
| [FCM ErrorCode](https://firebase.google.com/docs/reference/fcm/rest/v1/ErrorCode) (2026-02-03) | UNREGISTERED=404 (أوقف الرمز)، INVALID_ARGUMENT=400، SENDER_ID_MISMATCH=403، QUOTA_EXCEEDED=429، UNAVAILABLE=503 (أعد المحاولة)، INTERNAL=500، THIRD_PARTY_AUTH_ERROR=401 | 404 يعطّل الرمز؛ 400/403 فشل؛ 429/503/401 قابلة للإعادة؛ 500 وما سواه غير مؤكد لتجنب الإرسال المكرر |

## 6j — عرض التذكير والتطبيق مفتوح (2026-09-13)

| العنصر | ما تحقق وكيف | القرار |
| --- | --- | --- |
| flutter_local_notifications | [pub.dev API](https://pub.dev/api/packages/flutter_local_notifications): 22.3.1 (نُشر 2026-09-13)، الناشر dexterx.dev، وسوم الترخيص bsd-3-clause، SDK `^3.10.0` وFlutter `>=3.38.1`؛ README الحزمة المثبتة: desugaring مطلوب منذ 10+، AGP ≥8.11.1، compileSdk ≥35، التوافق مع firebase_messaging ≥6.0.13 | **22.3.1 مثبت** بإذن صريح من صاحب المشروع؛ تبعيات: timezone 0.11.1، platform_interface 12.2.0، linux 8.0.1، windows 3.1.1، web 1.0.0، dbus 0.7.15 |
| desugar_jdk_libs | [Google Maven metadata](https://dl.google.com/android/maven2/com/android/tools/desugar_jdk_libs/maven-metadata.xml): الإصدارات حتى 2.1.5 | **2.1.5** في `app/build.gradle.kts` (README يذكر 2.1.4) |
| ML Kit Text Recognition v2 | [developers.google.com/ml-kit/vision/text-recognition/v2](https://developers.google.com/ml-kit/vision/text-recognition/v2): «recognizes text in Chinese, Devanagari, Japanese, Korean, and Latin scripts» — **لا عربي**؛ google_mlkit_text_recognition 0.17.1 على pub.dev | لم يُثبت. قراءة فاتورة عربية على الجوال غير ممكنة بهذه الأداة؛ القرار معاد لصاحب المشروع |

## 11e — حذف الحساب (2026-09-13)

| المصدر | ما تحقق | القرار |
| --- | --- | --- |
| [supabase/auth openapi.yaml](https://github.com/supabase/auth/blob/master/openapi.yaml) (فرع master، 2026-09-13) | المسار `/admin/users/{userId}` بعملية `delete` «Delete a user»، بأمان `APIKeyAuth` و`AdminAuth`، ويرد 404 إن لم يوجد المستخدم | عامل `workers/accounts/account_purge.mjs` يرسل `DELETE /auth/v1/admin/users/{id}`؛ 404 يُحسب محذوفًا |
| [Supabase API keys](https://supabase.com/docs/guides/api/api-keys) | «Send publishable and secret keys on the apikey header, not on Authorization: Bearer»؛ مفاتيح `service_role` القديمة JWT | المفتاح السري في `apikey` فقط؛ القديم في الترويستين، كما في عامل التذكيرات |
| قرار صاحب المشروع (2026-09-13) | حذف كامل بعد مهلة 30 يومًا؛ المنازل المملوكة وحده تُحذف؛ المشتركة تتطلب نقل الملكية | ترحيل `202609130030_account_deletion.sql` |

## 8a — قراءة فاتورة إنجليزية وترجمتها على الجوال (2026-09-13)

| المصدر | ما تحقق | القرار |
| --- | --- | --- |
| pub.dev API | google_mlkit_text_recognition **0.17.1**، google_mlkit_translation **0.15.1**، google_mlkit_commons **0.13.0** (نُشرت 2026-08-17)؛ الناشر الموثق flutter-ml.dev (مجتمع مستقل يغلّف ML Kit، ليس Google)؛ ترخيص MIT؛ Android وiOS؛ SDK `^3.12.0` وFlutter `>=3.44.0` | **مثبتة بالإصدار الدقيق بإذن صريح من صاحب المشروع** |
| build.gradle للحزم المثبتة | التعرّف: `com.google.mlkit:text-recognition:16.0.1` (مضمّن في التطبيق)؛ الترجمة: `com.google.mlkit:translate:17.0.3`؛ minSdk 21 | القراءة لا تحتاج تنزيلًا ولا Google Play services |
| [Text recognition v2](https://developers.google.com/ml-kit/vision/text-recognition/v2) و[Android guide](https://developers.google.com/ml-kit/vision/text-recognition/v2/android) | يدعم Latin وChinese وDevanagari وJapanese وKorean — **لا عربي**؛ النسخة المضمّنة «About 4 MB size increase per script per architecture» | فواتير إنجليزية فقط، وهذا مكتوب في الشاشة |
| [ML Kit Translation](https://developers.google.com/ml-kit/language/translation) و[supported languages](https://developers.google.com/ml-kit/language/translation/translation-language-support) و[Android guide](https://developers.google.com/ml-kit/language/translation/android) (آخر تحديث 2026-09-10) | الترجمة على الجهاز «don't require you to send users' text to a remote server»؛ العربية `ar` مدعومة؛ «Language models are around 30MB… only download them using Wi-Fi unless the user has specified otherwise»؛ «intended for casual and simple translations» | ملفات اللغة تُنزَّل بموافقة المستخدم **على الواي فاي فقط** (قرار صاحب المشروع)؛ الترجمة تُعرض للاطلاع والأصل هو المرجع |

## تصميم «دفتر البيت» والعمّال وCI — 2026-09-14

| الشيء | الإصدار المثبت | الدليل |
| --- | --- | --- |
| خط Almarai (عادي، عريض، عريض جدًا) + OFL.txt | 1.000 | [github.com/google/fonts/tree/main/ofl/almarai](https://github.com/google/fonts/tree/main/ofl/almarai)، رخصة SIL Open Font License 1.1. نُزّل بطلب صاحب المشروع عند اختيار التصميم. SHA-256: Regular `5b5cad33…9622`، Bold `06401391…8613`، ExtraBold `9f8f72f1…9a07` |
| actions/checkout | v7.0.1 | [صفحة الإصدارات](https://github.com/actions/checkout/releases) |
| actions/setup-node | v7.0.0 | [صفحة الإصدارات](https://github.com/actions/setup-node/releases) |
| subosito/flutter-action | v2.23.0 (مع `flutter-version: 3.47.4`) | [صفحة الإصدارات](https://github.com/subosito/flutter-action/releases) |
| صورة Node للعامل | `node:24-bookworm-slim` | [Docker Hub](https://hub.docker.com/_/node/tags?name=24-bookworm-slim) |
| ClamAV | `clamav/clamav:1.5.3` (مع قواعد التواقيع) | [وثائق ClamAV Docker](https://docs.clamav.net/manual/Installing/Docker.html) و[Docker Hub](https://hub.docker.com/r/clamav/clamav/tags) |
| بروتوكول clamd | `zVERSION` و`zINSTREAM` بقطع طولها 4 بايت big-endian تنتهي بقطعة صفرية؛ الرد `stream: OK` أو `stream: <name> FOUND` | [ClamD Protocol](https://docs.clamav.net/manual/Usage/ClamdProtocol.html) |
| R8 في Flutter | «Code shrinking is always enabled in release builds» — لا يلزم تعديل Gradle | [docs.flutter.dev/deployment/android](https://docs.flutter.dev/deployment/android) |

لا حزم pub أو npm جديدة في هذه الدفعة.
