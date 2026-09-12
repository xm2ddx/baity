# Backup and restore — proposed runbook

**لا توجد نسخة أو تجربة استعادة فعلية حتى الآن.** [Supabase backups](https://supabase.com/docs/guides/platform/backups) يوضح أن نسخة DB لا تشمل bytes المخزنة عبر Storage؛ لذلك لا يكفي نجاح DB restore لحفظ صور المنزل.

## الأهداف المقترحة

RPO DB ≤24h مع daily backup مبدئيًا، ويمكن تقليله بشراء/تفعيل PITR بعد مراجعة الخطة؛ RPO Storage ≤24h عبر نسخ مستقل، RTO إجمالي ≤8h هدف يختبر قبل النشر. inspection غير المتزامنة موجودة على الجهاز فقط، خارج RPO الخادم. retention backup ≤30d مقترح يراجع مع الخصوصية وقدرات الخطة. لا تعتمد مجانية الخطة على backup غير موجود.

## مكونات النسخة

DB schema/data/Auth حسب آلية المزود المثبتة، storage objects originals/derivatives/reports + object manifest(home reference protected, bucket,key,size,SHA-256,version,time)، migrations وfunctions/worker image digests، إعدادات Auth callbacks/RLS/grants/flags، secret recovery procedure خارج repo. encrypted independent backup مع KMS منفصل وصلاحيات write/read مفصولة. object deletion/version lifecycle يتوافق مع retention، ولا يُدّعى versioning تلقائي في Supabase.

consistent cut: يسجل backup epoch وDB snapshot point ثم ينسخ object manifest ويحافظ objects المشار إليها؛ يحصي references المفقودة ويعيد snapshot/delta حتى اتساق المجموعة. نسخ bytes قبل أو بعد DB بلا reconciliation لا يحقق الاتساق. حفظ deletion ledger خارج snapshot القديمة حتى لا يعيد restore بيانات مطلوب حذفها.

## تمرين الاستعادة المطلوب

1. أنشئ بيئة معزولة بلا push/email/OCR/AI وnetwork egress مقيد. عين operator وسجل start time وbackup IDs دون secrets.
2. استعد DB وفق إجراءات المزود والخطة الفعلية؛ اضبط custom role credentials وAuth configuration من secret procedure، لا ملفات مفاتيح في logs.
3. استعد bytes إلى private buckets فقط. قارن **كل** manifest entry بالحجم وSHA، واعزل unmatched/orphan؛ لا sample فقط للمعاينات التي تُعد irreplaceable.
4. أعد تطبيق deletion ledger الأحدث وrevocations، ثم ارفض jobs القديمة/capabilities المتقادمة. لا إعادة إرسال push/export من outbox قديم.
5. شغّل migrations compatibility وRLS positive/negative وstorage broker read/deny على fixtures/حسابات اختبار في بيئة الاستعادة.
6. افتح تقريرًا ذا صور ووثيقة ضمان، تحقق hash/روابط داخلية وUTF-8/RTL. اثبت أن deleted/revoked لا يعود وأن نسخ الملفات لا تصبح public.
7. سجل actual RPO/RTO، counts، mismatches، failed checks، operator/reviewer ووقت آخر restore ناجح. لا cutover قبل إصلاح الفشل وإعادة التمرين.
8. امسح بيئة التمرين والبيانات وفق runbook موثق، ولا تنتج نسخة إنتاجية مجانية للمطورين.

يُجرى قبل production، وبعد تغيير تخزين/تشفير جذري، ثم ربع سنوي مقترح. checksum verification للنسخة اليومية مفيد لكنه ليس restore drill. failure يفتح incident ويوقف readiness حتى الإصلاح. تفاصيل retention/region/المزود المستقل قرارات مفتوحة، لا شراء أو إعداد في هذه الدفعة.
