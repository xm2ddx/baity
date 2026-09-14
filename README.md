# بيتي — الملف الصحي والرقمي للمنزل

**الحالة: المراحل 0–3 و5 منجزة محليًا، وعرض الصور وPDF موجود (4f/4g)، وتصدير معاينة مختارة إلى JSON (7c1) أو PDF يُنشأ على الجهاز (7c2). الإشعارات الفعلية متبقية، والعمل دون اتصال متاح لنسخة الطوارئ فقط (6g). دليل رفع قاعدة البيانات: [DEPLOY_SUPABASE](docs/DEPLOY_SUPABASE.md). بيانات المشاريع السحابية متوفرة؛ نشر المخطط والخدمات غير متحقق.**

بيتي يحفظ سجل المنزل والغرف والأجهزة والوثائق والضمانات والصيانة والمعاينات. البداية B2C عربية، للأفراد والمستأجرين والملاك، دون اشتراط عنوان أو موقع جغرافي.

| المرحلة | الحالة |
| --- | --- |
| 0 اكتشاف، 1 معمارية/بيانات/تهديدات | منجزة — [التقرير](docs/PHASE_0_1_REVIEW.md) |
| 2 المصادقة والمنازل والصلاحيات | منجزة محليًا — [التقرير](docs/PHASE_2_REVIEW.md) |
| 3 الغرف والأصول | منجزة محليًا — [التقرير](docs/PHASE_3_REVIEW.md) |
| 4 المستندات والضمانات | الضمانات اليدوية — [4a](docs/PHASE_4A_REVIEW.md)؛ المستندات ودليل الضمان — [4c/4d](docs/PHASE_4C_REVIEW.md). رفع الملفات والصور — [4e](docs/PHASE_4E_REVIEW.md). معاينة الصور — [4f](docs/PHASE_4F_REVIEW.md)، وعارض PDF مع أربعة فحوص مركزة — [4g](docs/PHASE_4G_REVIEW.md). تجربة الجوال الفعلية متبقية |
| 5 الصيانة وصحة المنزل والمصروفات | منجزة محليًا — [تقرير 5a](docs/PHASE_5A_REVIEW.md)، [تقرير 5b](docs/PHASE_5B_REVIEW.md)، [تقرير 5c](docs/PHASE_5C_REVIEW.md) |
| 6 التنبيهات والإشعارات والطوارئ | قائمة مواعيد الصيانة والضمانات — [6a](docs/PHASE_6A_REVIEW.md)، وتفضيلات المستلم ومعاينة الجدول — [6b](docs/PHASE_6B_REVIEW.md). طابور المحاولات وحالة التذكيرات — [6c](docs/PHASE_6C_REVIEW.md). تشغيل المزامنة وموصل الخادم — [6d](docs/PHASE_6D_REVIEW.md). تسجيل الأجهزة المشفّر — [6e](docs/PHASE_6E_REVIEW.md). معلومات الطوارئ وجهات الاتصال — [6f](docs/PHASE_6F_REVIEW.md). نسخة الطوارئ بدون إنترنت — [6g](docs/PHASE_6G_REVIEW.md). تسجيل الجوال لتنبيهات Firebase — [6h](docs/PHASE_6H_REVIEW.md) و[خطوات الربط](docs/FIREBASE_SETUP.md). الإرسال من الخادم عبر FCM — [6i](docs/PHASE_6I_REVIEW.md). عرض التذكير والتطبيق مفتوح — [6j](docs/PHASE_6J_REVIEW.md). يتبقى ربط Firebase فعلي والجدولة والنشر |
| 7 المعاينات والتقارير | تقارير المعاينة وقائمة الغرف والإغلاق والتصحيح والمقارنة — [7a](docs/PHASE_7A_REVIEW.md). صور الغرف كدليل مفحوص — [7b](docs/PHASE_7B_REVIEW.md). تصدير JSON مختار وحفظ Android — [7c1](docs/PHASE_7C1_REVIEW.md). تقرير PDF بخط Amiri من نفس النسخة — [7c2](docs/PHASE_7C2_REVIEW.md) |
| 8 قراءة الفواتير | قراءة فاتورة إنجليزية على الجوال وترجمتها للعربي واقتراح المبلغ والتاريخ — [8a](docs/PHASE_8A_REVIEW.md). الفواتير العربية لا تُقرأ بعد |
| 9–10 التشخيص، الاستدعاءات | لم تبدأ؛ تحتاج اختيار مزودين وقرارات منتج — [DISCOVERY](docs/DISCOVERY.md) |
| 11 تقوية الإنتاج | منع النسخ الاحتياطي والنقل في Android — [11a](docs/PHASE_11A_REVIEW.md). صفحة التراخيص وخط Amiri — [11b](docs/PHASE_11B_REVIEW.md). سجلات التطبيق بلا بيانات شخصية — [11c](docs/PHASE_11C_REVIEW.md). مسح نسخ الجهاز ورسائل الخطأ وتصميم باقي الشاشات — [11d](docs/PHASE_11D_REVIEW.md). حذف الحساب بعد مهلة 30 يومًا — [11e](docs/PHASE_11E_REVIEW.md) |

**أحدث التصميم:** بطاقات منازل مرنة، مقدمة وزر انضمام وتحديث بالسحب — [تقرير التصميم](docs/DESIGN_HOMES_REVIEW.md). نجحت 4 اختبارات مركزة للتصميم والمقاسات والصلاحيات.

**الفحوص السابقة:** 8 اختبارات مركزة ناجحة للتراخيص وشاشة الدخول؛ [11b](docs/PHASE_11B_REVIEW.md). التحقق العام متعذر حاليًا بسبب حزم ناقصة محليًا، ولم تُغيّر الإصدارات أو تُنزل بدائل. آخر نتائج كاملة مذكورة في التسليم السابق: 405 Flutter و281 Node؛ لم تُعد هنا. ابدأ من [HANDOFF](HANDOFF.md).

زوّد المستخدم بيانات GitHub وSupabase وFirebase. ضُبط origin محليًا وأُنشئ إعداد عميل Supabase في ملف متجاهل من Git، وأمر التشغيل `tools/run-mobile.ps1`. لم يُرفع الكود أو تُنشر خدمات. بدأت محاولة تشغيل Pixel_10 بطلب المستخدم ثم أُوقفت بعد تغييره الطلب، دون تجربة التطبيق. إعداد Firebase Android ما زال متبقيًا؛ انظر [4g](docs/PHASE_4G_REVIEW.md).

## ابدأ من هنا

- **[المخطط الكامل (Blueprint)](docs/BLUEPRINT.md):** سير عمل التطبيق، وهوية البراند، والمكونات، والحالات، والأخطاء، وتوثيق الـAPI، والأنميشن، وتحليل المشروع، وخطة ما بعد 1000 مستخدم.
- **[مراجعة الأمن والبيانات 2026-09-14](docs/SECURITY_REVIEW_2026-09-14.md)** و[جولات التصميم](docs/design/).
- **[الباقي على الإطلاق](docs/REMAINING.md)** و**[بيتي على iPhone](docs/IOS.md)**.

- [الاكتشاف وحدود المنتج](docs/DISCOVERY.md) و[مصفوفة المتطلبات الـ63](docs/REQUIREMENTS.csv).
- [المعمارية وحدود المكونات](ARCHITECTURE.md)، [نموذج البيانات](DATABASE.md)، [الصلاحيات](docs/AUTHORIZATION.md).
- [التهديدات](THREAT_MODEL.md)، [الأمن](SECURITY.md)، [الخصوصية](PRIVACY.md).
- [قرارات المعمارية](ADR/README.md)، [المصادر والإصدارات](docs/SOURCES.md).
- [تقرير المرحلتين 0/1](docs/PHASE_0_1_REVIEW.md)، [تقرير المرحلة 2](docs/PHASE_2_REVIEW.md)، [خطة الاختبارات](TESTING.md)، [خطة المرحلة 2 الأصلية](docs/PHASE_2_PLAN.md).
- [إعداد بيئة التطوير](docs/DEV_SETUP.md).

## ما يحتويه المستودع

`apps/mobile` تطبيق Flutter (feature-first، التحقق في الدومين والأوامر في controllers)، `supabase/migrations` مصدر المخطط الوحيد، `supabase/functions` دالة الحافة لإعادة التحقق، `tools` اختبارات محلية تعمل بلا خدمة مستضافة، و`docs`/`ADR` التصميم والقرارات.

الجداول تُنشأ عند الحاجة لا قبلها: فاحص العقود يرفض أي جدول تنشئه migrations ولم يُصنَّف، وأي جدول مصنَّف كمنجز ولم يُنشأ. جداول المراحل 4 و5 و6 موجودة، ومن المرحلة 7 تقارير المعاينة وعناصرها وصورها ومهام تصدير JSON. توليد PDF والاستدعاءات والدعم متبقية.

```bash
npm ci                                    # محرك اختبار القاعدة
npm run test:db                           # migrations + RLS إيجابي وسلبي على PostgreSQL حقيقي
node tools/validate-foundation.mjs        # اتساق التصميم مع المنفَّذ
node --test tools/validate-foundation.test.mjs

cd apps/mobile && flutter pub get
dart format --output=none --set-exit-if-changed . && flutter analyze && flutter test
```

الإعداد الكامل، والإصدارات المثبتة، وما هو ناقص ولماذا: [DEV_SETUP](docs/DEV_SETUP.md). التطبيق لا يحمل نقطة اتصال افتراضية؛ يُمرَّر `SUPABASE_URL` و`SUPABASE_PUBLISHABLE_KEY` عبر `--dart-define`.

## خريطة الوثائق التشغيلية

[الصحة](HEALTH_SCORE.md) · [الصيانة](MAINTENANCE_RULES.md) · [المعاينات](INSPECTIONS.md) · [الاستدعاءات](RECALLS.md) · [العمل دون اتصال](docs/OFFLINE.md) · [عقود الخدمات](docs/API_CONTRACTS.md) · [الاعتمادات والتكلفة](docs/SERVICE_DEPENDENCIES.md) · [المراقبة](docs/OBSERVABILITY.md) · [النسخ والاستعادة](BACKUP_RESTORE.md) · [التعافي](DISASTER_RECOVERY.md) · [التشغيل](RUNBOOK.md) · [الإطلاق](RELEASE.md).

لا توجد أسرار خدمة في الملفات المتتبعة. إعداد العميل في `.env.mobile.json` محلي ومتجاهل من Git. ما لم يُشغَّل يُذكر صراحة في تقارير المراحل؛ لا يوصف سلوك بأنه يعمل قبل إثباته.
