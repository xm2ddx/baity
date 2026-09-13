# Monitoring and logging contract

لا collector مُفعّل الآن. structured events allowlist: event_code، component، outcome/error_code، correlation_id، duration_ms، retry_count، app_version، rule_version. no raw request/response، لا address/serial/invoice text/phone/email/tokens/signed URLs/document contents، ولا model prompts في crash breadcrumbs. request IDs عشوائية لا تحمل هوية.

**المنفَّذ في التطبيق (11c):** `AppLog` يطبق الـallowlist حرفيًا بدل الاعتماد على redactor. الحقول المسموحة: component، outcome، error_code، error_type (اسم نوع الخطأ فقط)، correlation_id (UUID فقط)، duration_ms وretry_count (أعداد صحيحة ≥0)، app_version، rule_version. قيم النص رموز قصيرة فقط (حرف أول، أرقام وشرطة سفلية ونقطة، ≤48، بلا 4 أرقام متتالية)؛ غير ذلك `[redacted]`. الحقول غير المسموحة تُسقط ويُسجَّل عددها `fields_dropped`. `failure()` يسجل نوع الخطأ ورمزه (AppFailure/PlatformException) **ولا يسجل نص الخطأ أبدًا**. تفاصيل أخطاء Flutter الكاملة (`FlutterError.presentError`) تُطبع في نسخ debug فقط، لأن Flutter في release يطبع نص الاستثناء الخام في سجل الجهاز. الاختبارات تمرر canaries (بريد، JWT، رمز FCM، مفتاح Supabase، هاتف بمسافات، اسم منزل عربي، UUID، رمز تحقق) وتتحقق أنها لا تظهر.

Redactor يُختبر بـcanary secrets/PII، لكنه دفاع إضافي؛ الأساس عدم جمع fields. SDK default logging يُخفض ويُراجع؛ access log query strings معطل للبوابات. logs retention 30d مقترح؛ audit 90d منفصل وصلاحية قراءة محدودة.

| Metric | threshold مبدئي / evidence | Response |
| --- | --- | --- |
| crash-free sessions/users | target≥99.5% بعد opt-in measurement؛ sample حد أدنى | rollback إذا release regression |
| API 5xx | >2%/5m مع ≥100 requests | page backend، trace code فقط |
| latency | p95 reads≤800ms، writes≤1.5s load target | slow query plan/index review |
| DB saturation/locks | CPU>80%/15m أو locks>5s | shed noncritical jobs، scale بعد التشخيص |
| storage/signed broker errors | >5%/5m min20 أو cross-scope denial spike | وقف mint/رفع المتأثر والتحقيق |
| inspection uploads | oldest pending>24h أو failure>5%/15m | إظهار retry/support، عدم حذف queue |
| OCR/AI | error>10%/15m min20، p95>20s | breaker/manual fallback |
| recall freshness | last success>72h افتراضي لكل مصدر | stale + notify operator؛ لا no_match |
| push | >10% failures/15m min20 | inbox مستمر، revoke invalid token |
| RLS deny anomalies | >5× baseline أو probing≥20/min/actor pseudonym | throttle + investigate؛ لا توسيع policy |
| jobs | DLQ count>0 أو deletion pending>7d | operator action/runbook |
| backup/restore | backup age>24h أو restore evidence absent | incident وblock production readiness |
| cost | budget levels أو 2× baseline | disable optional providers، preserve data |

هذه أهداف تصميم لا نتائج benchmark. dashboard filters بالبيئة والنسخة لا اسم المنزل. حفظ آخر backup check الناجح وrestore drill الناجح كحدثين مختلفين؛ لا يحول أحدهما إلى الآخر.

Timeline تجاري: asset_added، warranty_added، maintenance_completed، document_added، recall_status_changed، inspection_finalized، asset_replaced. security audit: ownership_transfer/member_invite/revoke/export/temporary_access/support_access/document_delete/critical_setting. UI taps ليست history.
