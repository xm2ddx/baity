# بيتي — الملف الصحي والرقمي للمنزل

**الحالة: المراحل 0–3 و5 منجزة محليًا، والمرحلة 4 عدا عرض محتوى المستندات، والمرحلة 6 عدا الإرسال الفعلي للإشعارات ونسخة الطوارئ دون اتصال، وتقارير المعاينة وصورها دون تصدير (7a/7b). لا نشر إنتاجي ولا مشروع مستضاف بعد.**

بيتي يحفظ سجل المنزل والغرف والأجهزة والوثائق والضمانات والصيانة والمعاينات. البداية B2C عربية، للأفراد والمستأجرين والملاك، دون اشتراط عنوان أو موقع جغرافي.

| المرحلة | الحالة |
| --- | --- |
| 0 اكتشاف، 1 معمارية/بيانات/تهديدات | منجزة — [التقرير](docs/PHASE_0_1_REVIEW.md) |
| 2 المصادقة والمنازل والصلاحيات | منجزة محليًا — [التقرير](docs/PHASE_2_REVIEW.md) |
| 3 الغرف والأصول | منجزة محليًا — [التقرير](docs/PHASE_3_REVIEW.md) |
| 4 المستندات والضمانات | الضمانات اليدوية — [تقرير 4a](docs/PHASE_4A_REVIEW.md)؛ المستندات ودليل الضمان — [تقرير 4c/4d](docs/PHASE_4C_REVIEW.md). رفع الملفات والصور من الجوال — [تقرير 4e](docs/PHASE_4E_REVIEW.md). يتبقى عرض محتوى المستند |
| 5 الصيانة وصحة المنزل والمصروفات | منجزة محليًا — [تقرير 5a](docs/PHASE_5A_REVIEW.md)، [تقرير 5b](docs/PHASE_5B_REVIEW.md)، [تقرير 5c](docs/PHASE_5C_REVIEW.md) |
| 6 التنبيهات والإشعارات والطوارئ | قائمة مواعيد الصيانة والضمانات — [6a](docs/PHASE_6A_REVIEW.md)، وتفضيلات المستلم ومعاينة الجدول — [6b](docs/PHASE_6B_REVIEW.md). طابور المحاولات وحالة التذكيرات — [6c](docs/PHASE_6C_REVIEW.md). تشغيل المزامنة وموصل الخادم — [6d](docs/PHASE_6D_REVIEW.md). تسجيل الأجهزة المشفّر — [6e](docs/PHASE_6E_REVIEW.md). معلومات الطوارئ وجهات الاتصال — [6f](docs/PHASE_6F_REVIEW.md). يتبقى ربط مزود الإرسال، ونسخة الطوارئ دون اتصال، والنشر |
| 7 المعاينات والتقارير | تقارير المعاينة وقائمة الغرف والإغلاق والتصحيح والمقارنة — [7a](docs/PHASE_7A_REVIEW.md). صور الغرف كدليل مفحوص — [7b](docs/PHASE_7B_REVIEW.md). التصدير وPDF متبقيان |

**الاختبارات المنفذة الآن:** 251 اختبار Node (قاعدة بيانات وعقود وبوابة محتوى)، و330 اختبار تطبيق (دومين، controllers، widgets، وموصل HTTP محلي). حدود هذه النتائج في [تقرير 5c](docs/PHASE_5C_REVIEW.md) و[مراجعة صور المعاينة](docs/PHASE_7B_REVIEW.md).

لم يُشغَّل بعد: بناء إصدار Android/iOS، نشر Edge Function إعادة التحقق، GitHub Actions (لا remote)، Supabase مستضاف. توجد الآن نقطة رجوع Git محلية؛ أكد صاحب المشروع عدم وجود GitHub أو Supabase مخصصين بعد.

## ابدأ من هنا

- [الاكتشاف وحدود المنتج](docs/DISCOVERY.md) و[مصفوفة المتطلبات الـ63](docs/REQUIREMENTS.csv).
- [المعمارية وحدود المكونات](ARCHITECTURE.md)، [نموذج البيانات](DATABASE.md)، [الصلاحيات](docs/AUTHORIZATION.md).
- [التهديدات](THREAT_MODEL.md)، [الأمن](SECURITY.md)، [الخصوصية](PRIVACY.md).
- [قرارات المعمارية](ADR/README.md)، [المصادر والإصدارات](docs/SOURCES.md).
- [تقرير المرحلتين 0/1](docs/PHASE_0_1_REVIEW.md)، [تقرير المرحلة 2](docs/PHASE_2_REVIEW.md)، [خطة الاختبارات](TESTING.md)، [خطة المرحلة 2 الأصلية](docs/PHASE_2_PLAN.md).
- [إعداد بيئة التطوير](docs/DEV_SETUP.md).

## ما يحتويه المستودع

`apps/mobile` تطبيق Flutter (feature-first، التحقق في الدومين والأوامر في controllers)، `supabase/migrations` مصدر المخطط الوحيد، `supabase/functions` دالة الحافة لإعادة التحقق، `tools` اختبارات محلية تعمل بلا خدمة مستضافة، و`docs`/`ADR` التصميم والقرارات.

الجداول تُنشأ عند الحاجة لا قبلها: فاحص العقود يرفض أي جدول تنشئه migrations ولم يُصنَّف، وأي جدول مصنَّف كمنجز ولم يُنشأ. جداول المراحل 4 و5 و6 كلها موجودة، ومن المرحلة 7 تقارير المعاينة وعناصرها وصورها؛ التصدير والاستدعاءات والدعم لم تُنشأ بعد.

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

لا توجد مفاتيح أو بيانات مستخدمين أو إعدادات سحابية في المستودع. ما لم يُشغَّل يُذكر بـ NOT_RUN في تقارير المراحل؛ لا يوصف سلوك بأنه يعمل قبل إثباته.
