# ADR-0001 — Platform and boundaries

Status: accepted for design. Date: 2026-09-12.

Context: تطبيق عربي Android/iOS، سجل طويل العمر، privacy وoffline، فريق صغير في MVP.

Decision: Flutter/Dart للعميل، Supabase Auth/PostgreSQL/Private Storage، Edge API للتنسيق، worker معزول للمعالجة الثقيلة. Feature-first مع domain مستقل وports. لا microservices لكل feature ولا B2B كامل الآن.

Alternatives: native مزدوج يضاعف تنفيذ UI؛ واجهة ويب فقط لا تحقق تطبيق الجوال وoffline المطلوب؛ Edge-only يقلل البنية لكنه غير مناسب لعزل parsers الثقيلة. اختيار worker يضيف نشرًا وتكلفة تشغيل تُقاس في المرحلة 4.

Consequences: RLS وSDK adapters تعزل الارتباط بالمزود، لكنها لا تجعل الانتقال منه مجانيًا. SQL/Auth/Storage بحاجة خطة migration منفصلة عند تبديل المزود. لا تثبيت SDK أو package غير متحقق؛ [سجل المصادر](../docs/SOURCES.md) هو دليل المرشحين وليس lockfile.
