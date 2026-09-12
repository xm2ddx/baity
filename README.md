# بيتي — الملف الصحي والرقمي للمنزل

**الحالة: المراحل 0–3 منجزة محليًا، والمرحلة 4 عدا التقاط الملفات وعرضها، والصيانة (5a) وصحة المنزل (5b). لا نشر إنتاجي ولا مشروع مستضاف بعد.**

بيتي يحفظ سجل المنزل والغرف والأجهزة والوثائق والضمانات والصيانة والمعاينات. البداية B2C عربية، للأفراد والمستأجرين والملاك، دون اشتراط عنوان أو موقع جغرافي.

| المرحلة | الحالة |
| --- | --- |
| 0 اكتشاف، 1 معمارية/بيانات/تهديدات | منجزة — [التقرير](docs/PHASE_0_1_REVIEW.md) |
| 2 المصادقة والمنازل والصلاحيات | منجزة محليًا — [التقرير](docs/PHASE_2_REVIEW.md) |
| 3 الغرف والأصول | منجزة محليًا — [التقرير](docs/PHASE_3_REVIEW.md) |
| 4 المستندات والضمانات | الضمانات اليدوية — [تقرير 4a](docs/PHASE_4A_REVIEW.md)؛ المستندات ودليل الضمان — [تقرير 4c/4d](docs/PHASE_4C_REVIEW.md). يتبقى التقاط الملفات وعرض المحتوى |
| 5 الصيانة وصحة المنزل | الصيانة — [تقرير 5a](docs/PHASE_5A_REVIEW.md)؛ صحة المنزل HHS-1 — [تقرير 5b](docs/PHASE_5B_REVIEW.md). المصروفات لم تبدأ |

**الاختبارات المنفذة الآن:** 140 اختبار Node (قاعدة بيانات وعقود وبوابة محتوى)، و173 اختبار تطبيق (دومين، controllers، widgets، وموصل HTTP محلي). حدود هذه النتائج في [تقرير 5b](docs/PHASE_5B_REVIEW.md).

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

الجداول تُنشأ عند الحاجة لا قبلها: فاحص العقود يرفض أي جدول تنشئه migrations ولم يُصنَّف، وأي جدول مصنَّف كمنجز ولم يُنشأ. الاستثناء الجزئي الوحيد للمرحلة 4 هو `warranties`؛ لا يعني إنجاز بقية جداول المستندات.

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
