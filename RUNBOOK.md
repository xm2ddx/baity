# Operations runbook — design

المسؤولون الفعليون وقنوات المناوبة لم يحددوا. لا monitoring/backup deployment في هذه الدفعة.

## Incident loop

1. صنف: P0 فقد/تسرب بيانات أو broken authorization؛ P1 تعطل core؛ P2 provider اختياري. احفظ correlation IDs والأوقات لا المحتوى.
2. containment محدود: أوقف feature/worker المتأثر، اقفل upload/temporary sharing إذا لزم؛ لا توقف RLS ولا تجعل bucket عامًا للتشخيص.
3. تحقق البيئات والنسخة/المهاجرات/flags وsafe metrics. دعم المحتوى يحتاج consent صالح أو break-glass procedure موثق؛ لا browsing صور افتراضي.
4. fix + regression للحالة + اختبارات الجوانب المتأثرة. data-loss path لا يترك في backlog بينما تطلق الميزة.
5. recover تدريجيًا، reconcile jobs/objects، راقب denial/error/latency/cost. سجل incident وسبب جذري وإجراءات منع تكرار.

## إجراءات محددة

- Signed access anomaly: disable new tickets، revoke session/grant، راجع no-store/range route؛ لا تطبع signed URL. إذا كُشف native signed URL، لا تفترض Auth rotation تبطله؛ راجع مزود Storage وexpiry.
- Deletion stuck: اقفل aggregate deleting، افحص manifest/status فقط، أعد purge بنفس generation، انتظر انتهاء upload capabilities وكرر listing reconciliation؛ no manual DB cascade يفقد المفاتيح.
- Inspection failed: أبق encrypted spool، افحص media IDs/count/errors، retry same client ID؛ no «fully synced» بالعدد المحلي.
- High cost: disable OCR/AI/large upload admissions وفق flag، لا حذف وثائق أو صور معلقة لتخفيض التكلفة.
- Recall stale: show stale، preserve last success، لا clear alerts؛ source parser fixtures عند عودته.
- Suspected privacy breach: preserve minimal evidence، احتواء ومراجعة نطاق وتواصل incident من جهة المشغل وفق التزاماته التي يحددها فريق الخصوصية؛ لا مواعيد قانونية مخمنة.

## Kill switches

ocr_provider، ai_diagnostics، recall_ingestion، temporary_sharing، large_uploads، health_formula_next. خادم هو السلطة، defaults risky=false. reader failure يستخدم last-known restrictive setting أو off؛ core manual flow لا يتعطل. flag change audited بالسبب والنسخة؛ لا toggles محلية تتجاوز server authorization.

## الصيانة الروتينية

يوميًا backup age/quarantine/deletion/DLQ/cost/freshness، أسبوعيًا dependency/advisory review، مع كل release schema/client compatibility وprivate storage policy diff، ربع سنوي restore/DR وتمرين support access. أدوات فعلية وجدولة تُضاف في مراحلها؛ هذا جدول تشغيل لا automation مُنشأة الآن.
