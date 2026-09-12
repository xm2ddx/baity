# API contracts — proposed v1

عقود تصميم، ليست endpoints منشورة. UUIDs opaque، UTC ISO-8601 للـtimestamptz، YYYY-MM-DD للـdate، decimal strings للمال، explicit enum unknown fallback. كل request يحمل correlation ID عشوائي لا بيانات مستخدم، وكل command يحمل idempotency_key وexpected_revision عند التعديل. auth.uid هو actor؛ لا body actor_id موثوق.

```text
Result<T> = Success(data:T, revision, server_time, correlation_id)
          | Failure(code, retryable, correlation_id, field_errors?)
code = unauthenticated | access_denied | not_found | conflict
     | validation_failed | rate_limited | source_unavailable
     | upload_pending | hash_mismatch | home_deleting | reauth_required
```

external resource guessing يعاد كـnot_found دون كشف existence؛ UI يحافظ حالة revoked عند وجود session signal موثوق. لا إرجاع SQL/stack/provider raw errors. retryable فقط للشبكة/5xx/429 مع حدود؛ لا retry تلقائي لreauth أو scope denial.

| Command/query | مدخلات مختصرة | invariant/نتيجة |
| --- | --- | --- |
| CreateHome | name?، tenure، timezone، currency، key | transaction يولد owner_id من session وhome active؛ replay يعيد نفس ID |
| InviteMember / AcceptInvite / RevokeMember | home، role أو token؛ revision | owner-only invitation؛ token digest single-use، بريد موثق مطابق؛ revoke live |
| UpdateAsset | home، asset، fields allowlist، revision | composite ownership FK؛ no score/status authority؛ 409 عند conflict |
| RequestUpload | home، kind، size، mime، key | intent random object key+expiry، quota reserved؛ not ready |
| FinalizeUpload | intent، client hash، key | hash/scan server computed؛ لا ثقة client MIME/hash |
| OpenDocument | document، authenticated ticket? | live auth+scope، ready فقط، no-store؛ signed URL داخلي إن لزم |
| ConfirmExtractedFields | candidate IDs + selected values + revision | user action صريح؛ facts وprovenance ذريًا؛ no inferred values |
| CompleteMaintenance | task، performed_on، notes?، revision، key | task/event/outbox واحدة، costs عبر Money typed |
| ReadHealthScore | home | server snapshot أو insufficient/stale مع أسباب وversion |
| FinalizeInspection | report، expected count، revision | كل media verified وإقفال ذري؛ returns server time |
| RequestExport | home، selected scope، pdf/json، key، reauth للحساس | 202 job ID؛ snapshot revision محفوظ؛ revoke يعطل التحصيل |
| DeleteHome / DeleteAccount | target، challenge receipt، key | deleting state، durable purge، no premature completion |
| TransferOwnership | home، recipient acceptance، challenge receipt، revision | home lock، owner واحد، audit وموافقة الطرف الجديد |

Read paths تحفظ field-level privacy: raw asset base table لا يُعرض viewer؛ summary projection allowlist. privilege functions لا تعيد service credentials أو storage object internal path إذا لا يلزم.

## حدود الثقة في jobs

lease worker لا يعني أن entitlement سيبقى صالحًا؛ يفحص generation/home state قبل كل write وside effect. job payload يحمل reference لا صورة/نص فاتورة. signed provider delivery قد يصل بعد completion؛ payload عام، والتفاصيل تعتمد القراءة الحالية. export يبني فقط scope الذي كان مسموحًا ثم يعيد التحقق وقت تنزيله.

## توافق العملاء

API major v1 additive: الحقول الجديدة اختيارية، unknown enum يعرض حالة غير معروفة ويمنع transition حساس. لا حذف field قبل دعم إصدار العميل السابق واختباره. idempotency receipt retained 30d proposal بما يغطي offline queue window؛ العمليات الأقدم من ذلك تحتاج resync/review، لا replay عمياء. تغيير مصدر حساب/recurrence/parser version صريح، wire version مستقل عن إصدار التطبيق.
