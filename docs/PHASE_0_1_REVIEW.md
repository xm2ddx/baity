# تقرير PHASE 0 وPHASE 1

التاريخ: 2026-09-12، Asia/Riyadh. **مخرجات الاكتشاف والتصميم أُنجزت ضمن النطاق المطلوب؛ لم يبدأ PHASE 2.** لا تطبيق أو backend أو release build في هذه الدفعة. الإنتاج غير جاهز، ولا تمثل فحوص التصميم إثباتًا لصلاحيات RLS أو أمن تطبيق.

## PHASE 0 — النتيجة

نطاق B2C وMVP ومراحل 2–11، الشخصيات ورحلاتها، UX عربي RTL، unknown/error/offline states، افتراضات المنتج، المخاطر والقرارات المفتوحة، ومتطلبات التجهيز موثقة. فُحص المستودع: Git محلي بلا commits/remote ولا ملفات تطبيق سابقة. لا AGENTS.md في سلسلة آباء workspace. تمت مراجعة المصادر الرسمية في [SOURCES](SOURCES.md)، دون تثبيت SDK أو packages أو اتصال ببيانات منزل حقيقية.

**نتيجة loop:** requirements/data/privacy/threat/design مراجعة تصميمية منجزة. فحص روابط ومصفوفة متطلبات وملفات PASS. widget/integration/RLS/release/device/performance/restore غير منفذة لغياب تطبيق/بيئة؛ ليست اختبارات ناجحة. لا اكتشاف ميداني أو مقابلات مستخدمين مُدعاة.

## PHASE 1 — النتيجة

معمارية feature-first/domain boundaries، 4 ADRs، نموذج منطقي من 46 جدولًا (الجداول الـ30 المطلوبة و16 إضافة مبررة)، composite FKs/constraints/index plans، مصفوفة صلاحيات وأوامر، private file broker/quarantine، reauth، deletion saga وoffline queue، score versioned، source provenance، تهديدات T01–T22، حالات E01–E30، وخطط الاختبار والخصوصية والتشغيل موثقة. نشر الجداول تدريجي مع التنفيذ، وليس migration ضخمة للمستقبل.

**نتيجة loop:** التصميم والاتساق المحلي PASS بعد fix/retest؛ functional runtime/security enforcement/privacy traffic/RTL on-device/load/backup recovery تبقى NOT_RUN، مع معايير خروج محددة في [TESTING](../TESTING.md). لا تُعتبر ميزات auth/storage/health/inspection «Done» بسبب وصفها.

## الاختبارات المنفذة والنتائج

البيئة: Windows PowerShell، Node v24.19.0، Git 2.55.0.windows.5.

| Command/check | النتيجة | ما يثبته وحدوده |
| --- | --- | --- |
| node tools/validate-foundation.mjs | PASS | 63 mappings، 46 table classifications، 10 arithmetic vectors، روابط محلية وformat وcredential-pattern canary scan |
| node --test tools/validate-foundation.test.mjs | PASS — 16/16 | اتساق العقود ورفض mutations غير الآمنة في **التصميم**؛ ليست RLS tests |
| node --check tools/validate-foundation.mjs | PASS | صحة syntax للفاحص |
| node --check tools/validate-foundation.test.mjs | PASS | صحة syntax لاختباراته |
| git diff --check | PASS ضمن tracked diff الفارغ | الملفات جديدة untracked؛ الفاحص يغطي whitespace/LF عليها بصورة مستقلة |
| GitHub Actions | NOT_RUN | workflow موجود، remote غير موصول |
| Flutter format/analyze/unit/widget/integration/release | NOT_RUN | لا SDK على PATH ولا تطبيق ضمن هذه المرحلة |
| PostgreSQL migrations/RLS/API negative tests | NOT_RUN | لا DB/CLI/Docker على PATH ولا migrations تنفيذية |
| penetration/dependency/SBOM scans | NOT_RUN | لا dependencies إنتاجية؛ canary scan ليس بديلًا لماسح متخصص |
| actual restore/DR/performance/RTL/accessibility | NOT_RUN | خطط وقبول فقط؛ لا أجهزة/خدمات مُجهّزة |

أول تشغيل كشف mismatch في مثال half_rounds_up (المدخلات كانت تنتج 86 لا 87). صُححت بيانات المثال لتنتج 86.5 وأعيدت الحزمة: 16/16 PASS والفاحص PASS. راجعت أيضًا currency_codes ليُنشأ قبل homes FK، وprovenance FK ليضاف بعد evidence_sources، وinspection_media report-scoped idempotency/composite FK، وتقييد raw viewer path. هذه إصلاحات تصميم وليست ثغرات منتج عولجت في الإنتاج.

## الملفات الجديدة — 38 ملفًا

| المجموعة | الملفات |
| --- | --- |
| الدخول والتصميم | [README](../README.md)، [ARCHITECTURE](../ARCHITECTURE.md)، [DATABASE](../DATABASE.md) |
| أمن وخصوصية | [SECURITY](../SECURITY.md)، [PRIVACY](../PRIVACY.md)، [THREAT_MODEL](../THREAT_MODEL.md) |
| قواعد المنتج | [HEALTH_SCORE](../HEALTH_SCORE.md)، [MAINTENANCE_RULES](../MAINTENANCE_RULES.md)، [INSPECTIONS](../INSPECTIONS.md)، [RECALLS](../RECALLS.md) |
| التشغيل والتحقق | [BACKUP_RESTORE](../BACKUP_RESTORE.md)، [DISASTER_RECOVERY](../DISASTER_RECOVERY.md)، [RUNBOOK](../RUNBOOK.md)، [TESTING](../TESTING.md)، [RELEASE](../RELEASE.md) |
| الاكتشاف والمتابعة | [DISCOVERY](DISCOVERY.md)، [REQUIREMENTS.csv](REQUIREMENTS.csv)، [SOURCES](SOURCES.md)، [هذا التقرير](PHASE_0_1_REVIEW.md)، [PHASE_2_PLAN](PHASE_2_PLAN.md) |
| العقود التفصيلية | [AUTHORIZATION](AUTHORIZATION.md)، [API_CONTRACTS](API_CONTRACTS.md)، [OFFLINE](OFFLINE.md)، [EDGE_CASES](EDGE_CASES.md)، [SERVICE_DEPENDENCIES](SERVICE_DEPENDENCIES.md)، [OBSERVABILITY](OBSERVABILITY.md) |
| ADR | [الفهرس](../ADR/README.md)، [0001](../ADR/0001-platform-and-boundaries.md)، [0002](../ADR/0002-authorization-and-private-content.md)، [0003](../ADR/0003-offline-and-durable-jobs.md)، [0004](../ADR/0004-evidence-and-versioned-rules.md) |
| machine-readable/checker | [foundation.json](../contracts/foundation.json)، [health-score-v1.json](../contracts/health-score-v1.json)، [validator](../tools/validate-foundation.mjs)، [tests](../tools/validate-foundation.test.mjs) |
| repository/CI | [.gitignore](../.gitignore)، [.gitattributes](../.gitattributes)، [foundation workflow](../.github/workflows/foundation.yml) |

## Security findings

تمت معالجة مخاطر على مستوى التصميم: signed URL بعد revoke، viewer raw data، cross-home references، job بعد deletion، backup بلا bytes، parser CPU/isolation، client-forged score، وثقة OCR. كل منها يحتاج إثبات تشغيل في مرحلته؛ لا أدعي «لا توجد ثغرات High/Critical» في منتج لم يُبنَ. لا مفاتيح أو وثائق منزل أضيفت؛ pattern scan المحدود لم يجد تطابقًا في الملفات.

## Privacy findings

لا جمع بيانات أو processors تشغيلية في هذه الدفعة. defaults: بلا عنوان/GPS، OCR/AI opt-in، private storage، offline وثائق حساسة off، generic push. احتفاظ/region/DPA/processor support والكيان المشغل غير معتمدة بعد وتمنع الإنتاج ببيانات حقيقية. offline revocation ونسخ سبق تنزيلها لها حدود مصرح بها، لا ضمان مسح فوري.

## Performance findings

لا benchmark تطبيق. التصميم يستخدم pagination وفهارس membership/home/FKs، streaming hash، concurrency limit للصور، worker معزول، وoutbox بدل request طويلة. الأرقام في OBSERVABILITY/SERVICE_DEPENDENCIES أهداف اختبار لا نتائج أداء أو SLA.

## Known risks and next phase

Flutter latest stable artifact/Dart pair لم يُثبتا من مصدر التنزيل، لذلك لم يُخمّن pin؛ supabase_flutter مرشح موثق فقط. Flutter/Dart/Supabase/Docker غير متاحة على PATH؛ iOS يحتاج macOS/signing. GitHub owner/remote، hosting region/plan، secure cache/media packages، processors، retention/RPO/RTO تحتاج تحقق قبل مرحلتها. لا سبب يدعو لتأخير التصميم لأجل هذه الحسابات، ولا سبب يبيح ادعاء الإطلاق دونها.

التالي **PHASE 2: Auth + Homes + RLS** وفق [خطة المرحلة](PHASE_2_PLAN.md)، مع اختبارات صلاحيات فعلية وإصدار بناء. انتهت هذه الدفعة عند 0/1 كما طُلب، دون deploy أو إنشاء مشروع سحابي أو بدء features لاحقة.
