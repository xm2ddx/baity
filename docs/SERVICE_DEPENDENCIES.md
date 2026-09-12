# Service dependencies and cost design

كل timeout/threshold هنا budget مبدئي يحتاج قياسًا، وليس ضمان أداء خدمة. لم تُجهز موارد أو تُشترَ خدمات. Owner أدناه دور مسؤول، لم يُعيّن شخص فعلي بعد. [حدود Edge الرسمية](https://supabase.com/docs/guides/functions/limits) سبب فصل parser/render jobs عن request worker؛ لا background memory loop بديلًا عن durable queue.

| Service | Purpose | Failure impact | Fallback | Timeout | Retry | Circuit breaker | Owner |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Supabase Auth/SMTP | دخول وتجديد وOTP | لا جلسات جديدة | cache authorized وفق lease؛ no auth bypass | 10s | refresh single-flight؛ OTP user-driven cooldown | 5 failures/60s، probe بعد 60s | Backend |
| PostgreSQL/Data API | truth/RLS/transactions | لا writes ولا reads جديدة | encrypted stale cache | 8s read/15s command | 3 jitter idempotent only | 5/60s ثم 30s probe | Backend |
| Private Storage | bytes | upload/download يتعطل | queue + metadata | 30s idle، 5min chunk session budget | resume same intent، 5 ثم paused | failure rate>20%/5m min20 | DevOps |
| Media worker/scanner | hash/scan/derivatives/PDF | documents quarantined | لا عرض حتى نجاح scan | CPU5s/wall20s للparser مبدئيًا | 2 ثم rejected/manual support metadata | flag uploads off إذا scan stale | Security/Backend |
| APNs/FCM adapter | generic push | لا push | in-app inbox | 10s | 5 خلال 24h | 5/60s ثم 5m probe | Backend |
| OCR vendor optional | extraction candidates | لا scan assist | manual entry | 20s | واحدة فقط بطلب المستخدم بعد unknown result reconciliation | 3/5m ثم flag off | ML/Privacy |
| AI vendor optional | triage | لا assistant | صفحة الجهاز وsafe static stop message | 20s | لا replay تلقائي يضاعف التكلفة | 3/5m | ML/Security |
| Recall official source optional | notices freshness | source unavailable | last success + stale؛ manual official import | 15s | 3 exponential ثم الدورة التالية | per source؛ 5 failures | Content/Backend |
| Export worker | PDF/JSON | job pending/failed | retry محفوظ، بلا URL وهمي | 120s/job initial | 3 ثم DLQ | >10% failures/15m min10 | Backend |
| Metrics collector | operational counters | تقل الرؤية | bounded local drop؛ no app failure | 2s | batch واحدة ثم drop | 3 failures | DevOps |
| Encrypted backup store/KMS | DR | restoration risk | stop release gate + incident | حسب batch ≤30m initial | 3 ثم alert | لا اعتبار backup successful | DevOps |

## Cost attribution

مقاييس بلا PII: stored_bytes/quarantine_bytes/derivative_bytes، uploaded/downloaded_bytes، OCR requested pages/tokens، AI requested tokens، push attempts، DB compute/request/rows، worker CPU seconds، export bytes. IDs القياس منفصلة عن serial/home name، وper-user quota ledger خاص وغير متاح في analytics عامة.

cost(feature) = quantity × rate(snapshot_at,currency,provider,plan). لا أسعار مخمنة ولا جمع عملات بلا تحويل واضح. هذه الدفعة لا تقدم estimate نقدي لأنها بلا plan/region/load مثبت؛ قبل provision احصل أسعار رسمية واحسب low/base/high بحمل فعلي.

لا OCR تلقائي لكل صورة؛ thumbnails بحجم مناسب للعرض وlazy load، originals opt-in، compressed derivatives، lifecycle cleanup. monthly spend budget يحدده المشغل قبل production؛ alerts عند 50/80/100%، وعند 2× baseline المتحرك/ساعة مع حد أدنى لتقليل الضجيج. kill switch لا يحذف originals أو pending inspection لتقليل التكلفة. لوحة admin تعرض aggregates فقط لا ملفات المنزل.
