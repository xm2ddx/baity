# Architecture — design baseline v1

الحالة: تصميم PHASE 1. [ADR](ADR/README.md) يميز القرارات المعتمدة للتصميم عن الاختيارات المؤجلة.

## النظام وحدود الثقة

```mermaid
flowchart LR
  U[المستخدم] --> M[Flutter / RTL]
  M --> L[مخزن محلي مشفر وطابور]
  M --> AU[Supabase Auth]
  M --> API[قراءات RLS وأوامر RPC]
  M --> E[Edge API / تحقق وصول]
  API --> DB[(PostgreSQL)]
  E --> DB
  E --> ST[(Private Storage / quarantine)]
  DB --> Q[Outbox / jobs durable]
  Q --> W[عامل معزول للصور وPDF والتصدير]
  W --> ST
  Q --> P[PushPort / APNs-FCM]
  E -. طلب صريح لاحقًا .-> O[OCR / Diagnostic / Recall adapters]
```

العميل غير موثوق؛ وجود حقل مخفي في الشاشة لا يمثل منع وصول. المصادقة تثبت الهوية، وRLS والعقود الخادمية تثبت أهلية المنزل والعملية والحقل. العضوية والحالة الحالية من DB، لا من user_metadata قابل للتعديل ولا claims قديمة للدور.

Supabase هو مخزن الحقيقة. قراءة البيانات المسموحة عبر Data API تحت JWT المستخدم؛ mutations الحساسة وعابرة الجداول عبر RPC بمعاملات. Edge تنسق المصادقة والروابط والطلبات الخارجية ولا تحل محل RLS. عامل الملفات منفصل بسبب حدود المعالجة والعزل؛ لا يُعطى ملف غير موثوق صلاحية شبكة أو أدوات. outbox يُكتب في المعاملة نفسها مع الحدث التجاري، وليس عملية HTTP لاحقة قابلة للفقد.

## Feature-first Clean Architecture

الهيكل **المخطط**؛ لا مجلدات أو Widgets صورية توهم بوجود التطبيق:

```text
apps/mobile/lib/
  app/                 # composition root, routes, theme, localization
  core/                # typed IDs, Result, Clock, connectivity, redaction
  features/<feature>/
    domain/            # entities, value objects, repository ports, invariants
    application/       # use cases, state transitions, coordination
    data/              # DTOs, Supabase/cache adapters, mapping
    presentation/      # accessible views and view models
supabase/migrations/   # incremental SQL + grants + RLS, added in phase 2
supabase/tests/        # pgTAP allow/deny, triggers, transaction races
supabase/functions/   # entrypoints and shared server adapters
workers/media/        # isolated scan/render pipeline, phase 4
contracts/            # versioned wire contracts and golden examples
```

Features: auth, homes, rooms, assets, documents, warranties, maintenance, health_score, inspections, rental_mode, emergency, alerts, expenses, reports, sharing, settings. Recall وdiagnostics adapters خلف services واضحة؛ يمكن ترقيتها إلى features حين يبدأ تنفيذها. لا إنشاء god service داخل core.

presentation → application → domain. data يحقق interfaces في domain ويحقنه composition root. domain لا يستورد Flutter أو Supabase أو حزمة UI. Widget لا يحسب موعدًا أو score ولا ينفذ SQL. لا feature يستورد data لميزة أخرى؛ التنسيق عبر use cases/ports/events. الاستثناءات تتحول إلى أخطاء typed، ولا تسرب response body أو SQL إلى المستخدم.

حالة الواجهة immutable مع view model لكل رحلة؛ يبدأ استخدام أدوات Flutter المدمجة ويُحسم اختيار مكتبة state/router عند تثبيت SDK وفحص استقرارها في المرحلة 2. لا ربط للدومين بقرار حزمة قابل للتغير. الاختيار يتبع فصل UI/data الذي تناقشه [إرشادات Flutter](https://docs.flutter.dev/app-architecture/guide) مع طبقة domain لتلبية تعقيد بيتي؛ ليس نسخًا ملزمًا لكل تفاصيل الإرشاد.

## حدود الخدمات

| Port | مسؤولية | fallback |
| --- | --- | --- |
| AuthSessionPort | الهوية وتجديد الجلسة وإنهاؤها | cache مقيد؛ mutations تتطلب وصولًا |
| HomeRepository / AssetRepository | aggregates وإصداراتها | قراءات محلية موسومة بآخر مزامنة |
| DocumentAccessPort | upload intent وفتح مستند مصرح | metadata فقط؛ retry معلوم |
| SecureCachePort / SyncQueuePort | تشفير ومتانة ومزامنة | لا persistence حساس إذا لم يثبت التشفير |
| HealthScorePort | قراءة snapshot من الخادم | last calculation + stale |
| PushPort | رسالة عامة + delivery result | inbox هو الحقيقة |
| ExportPort | طلب durable وتقدم وتحصيل آمن | job queued/failed، لا ملف وهمي |
| OcrPort | candidates فقط | إدخال يدوي |
| DiagnosticPort | triage آمن من سياق محدد | صفحة بيانات الجهاز + جهة مؤهلة |
| RecallProvider | نتيجة ومصدر وحالة توفر | DATA_SOURCE_UNAVAILABLE |

## الاتساق والفشل

كل تغيير aggregate يحمل revision وidempotency key. الخادم يولد الوقت ويقارن revision داخل transaction. key مقيد بـ actor + operation + resource؛ إعادة نفس key/payload تعيد نتيجة سابقة، اختلاف payload يرفض. لا last-write-wins للمعاينات أو الضمانات أو الملكية. upload finalize يتطلب hash computed server-side. retry لا يعيد إحياء جهاز/منزل محذوف.

home.lifecycle = active/deleting؛ كل كتابة ووظيفة خلفية تقفل/تفحص aggregate المنزل وحالته داخل المعاملة قبل الالتزام، وتكرر الفحص قبل side effect غير transactional. الحذف saga وليس cascade يفقد مسارات الملفات. التفاصيل في [DATABASE](DATABASE.md) و[OFFLINE](docs/OFFLINE.md).

## توسع وحدود الإصدار

منزل واحد هو حد العزل B2C، دون global serial search. future organization/project/unit ترتبط بالمنزل عبر نموذج مستقل وقرار وصول جديد؛ لا إضافة organization_id قابلة للإهمال إلى كل policy اليوم. نقل الملكية عملية صريحة وليس تغيير user_id عبر العميل. health/maintenance/recall parser لها versions محفوظة، والعميل القديم يتعامل مع حالات غير معروفة دون تحويلها إلى success أو safe.

## التشغيل

بيئات local/staging/production منفصلة مفاتيحها وStorage وAuth callbacks. fixtures مصطنعة فقط. Git-managed expand→migrate→contract؛ rollback تطبيق متوافق أولًا، ولا down migration مدمرة آلية. فصل خدمة الدعم التشغيلية عن محتوى المنزل. لا يتم نشر مورد سحابي في هذه الدفعة.
