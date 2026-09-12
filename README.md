# بيتي — الملف الصحي والرقمي للمنزل

**الحالة: PHASE 0 و1 و2 منجزة ومختبرة محليًا. لا نشر إنتاجي ولا مشروع مستضاف بعد.**

بيتي يحفظ سجل المنزل والغرف والأجهزة والوثائق والضمانات والصيانة والمعاينات. البداية B2C عربية، للأفراد والمستأجرين والملاك، دون اشتراط عنوان أو موقع جغرافي.

| المرحلة | الحالة |
| --- | --- |
| 0 اكتشاف، 1 معمارية/بيانات/تهديدات | منجزة — [التقرير](docs/PHASE_0_1_REVIEW.md) |
| 2 المصادقة والمنازل والصلاحيات | منجزة محليًا — [التقرير](docs/PHASE_2_REVIEW.md) |
| 3 الغرف والأصول | منجزة محليًا — [التقرير](docs/PHASE_3_REVIEW.md) |
| 4 المستندات والضمانات | لم تبدأ |

**الاختبارات المنفذة الآن:** 30 اختبار تفويض على PostgreSQL 18.3 حقيقي، 69 اختبار تطبيق (وحدة + widget)، 21 اختبار عقود، وتحليل ساكن بلا ملاحظة واحدة.

لم يُشغَّل بعد: بناء إصدار Android/iOS، نشر Edge Function إعادة التحقق، GitHub Actions (لا remote)، Supabase مستضاف. التفاصيل في [تقرير المرحلة](docs/PHASE_2_REVIEW.md#known-risks).

## ابدأ من هنا

- [الاكتشاف وحدود المنتج](docs/DISCOVERY.md) و[مصفوفة المتطلبات الـ63](docs/REQUIREMENTS.csv).
- [المعمارية وحدود المكونات](ARCHITECTURE.md)، [نموذج البيانات](DATABASE.md)، [الصلاحيات](docs/AUTHORIZATION.md).
- [التهديدات](THREAT_MODEL.md)، [الأمن](SECURITY.md)، [الخصوصية](PRIVACY.md).
- [قرارات المعمارية](ADR/README.md)، [المصادر والإصدارات](docs/SOURCES.md).
- [تقرير المرحلتين 0/1](docs/PHASE_0_1_REVIEW.md)، [تقرير المرحلة 2](docs/PHASE_2_REVIEW.md)، [خطة الاختبارات](TESTING.md)، [خطة المرحلة 2 الأصلية](docs/PHASE_2_PLAN.md).
- [إعداد بيئة التطوير](docs/DEV_SETUP.md).

## ما يحتويه المستودع

`apps/mobile` تطبيق Flutter (feature-first، لا منطق داخل Widgets)، `supabase/migrations` مصدر المخطط الوحيد، `supabase/functions` دالة الحافة الوحيدة، `tools` فاحصان يعملان بلا خدمة خارجية، و`docs`/`ADR` التصميم والقرارات.

الجداول تُنشأ عند الحاجة لا قبلها: فاحص العقود يرفض أي جدول تنشئه migrations ولم يُصنَّف، وأي جدول مصنَّف كمنجز ولم يُنشأ.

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
