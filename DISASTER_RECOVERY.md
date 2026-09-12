# Disaster recovery behavior

عقود قبل تنفيذ production. cache يخضع [OFFLINE](docs/OFFLINE.md)، وليس override لـauthorization. [جدول الاعتمادات](docs/SERVICE_DEPENDENCIES.md) يحدد timeout/retry/breaker ومسؤول كل خدمة.

| Incident | User-visible behavior | Operator action / recovery check |
| --- | --- | --- |
| DB unavailable | «تعذر الاتصال؛ هذه آخر بيانات محفوظة»؛ queue لا تدّعي sync | pause writers/optional jobs؛ تحقق restore point/RLS عند التعافي |
| Storage unavailable | metadata وupload paused؛ no lost-success | reconcile intents/bytes/hashes قبل finalize |
| Push unavailable | inbox مستمر، لا تسليم مزعوم | resume deduped + recheck task state |
| OCR unavailable | manual entry متاح؛ candidates السابقة موسومة | flag off، لا ارسال صامت لمزود آخر |
| AI unavailable | core asset management متاح | disable adapter؛ no fabricated diagnostic |
| Recall unavailable | source unavailable + last success | backoff/import رسمي؛ no NO_MATCH conversion |
| Auth degraded | no new auth/reauth؛ cache lease فقط | ممنوع تعطيل RLS لتجاوز المشكلة |
| Parser/scanner unavailable | quarantine لا ready | pause uploads مع حفظ pending bytes؛ isolate workload |
| Key compromise | sensitive ops suspend، sessions/credentials rotate | invalidate tickets/grants، investigate native signed URL expiry separately |
| Region/backup loss | read-only incident UI، لا ETA مخمن | isolated restore مع storage وdeletion replay؛ cutover بعد validation |

خطة التمرين: inject timeout/5xx/latency لكل adapter، قطع الشبكة أثناء save/finalize/export، تعطل worker بعد commit وقبل ack، تعطل DB بين manifest وحذف object. تأكد retry idempotent وعدم خلق success كاذب. إلغاء token لا يبطل كل native signed URL؛ البوابة والتحقق المستمر أساسيان.

rollback drill: إصدار backend جديد وعميل سابق على staging، افشل provider، أعد flag/formula/app إلى previous version مع schema expanded compatible، أعد queue وتحقق النتائج. لا down migration مدمرة أو restore فوق production كتجربة. readiness تتطلب أدلة RTO/RPO فعلية في BACKUP_RESTORE.
