# Threat model v1 — PHASE 1

الأصول المحمية: صور المسكن، الوثائق والعنوان الضمني، serial، الهوية والجلسة، سجل الملكية والمعاينة، النسخ والمفاتيح. الخصوم: anonymous، عضو فضولي، viewer، عضو مسحوب، فني مؤقت، مستند خبيث، جهاز مسروق، موظف أو dependency مخترق. حدود الثقة: device↔API، Auth↔DB، app↔Storage، queue↔parser/vendor، operations↔content، backup↔restore.

كل صف **تهديد تصميمي** وليس ثغرة مُثبتة في تطبيق موجود. risk قبل الضابط، والضوابط لم تجتز تنفيذًا بعد؛ verification يبقى pending ولا ينخفض إلى zero.

| ID | سيناريو / خطر أولي | الضابط | اختبار الإثبات / المرحلة |
| --- | --- | --- | --- |
| T01 | IDOR/Broken access control بين منزلين — Critical | RLS + composite FKs + server auth | A يقرأ/يربط/يكتب H2 عبر REST/RPC؛ 2–4 |
| T02 | member يرقّي دوره أو ينقل ownership — Critical | owner-only RPC، column grants، lock وreauth | forged body/direct UPDATE/concurrent transfer؛ 2 |
| T03 | revoked/deleted JWT صالح — High | live membership/profile/session، إلغاء queue/scopes | old token بعد revoke/delete/logout؛ 2/6 |
| T04 | public bucket أو signed URL مسرّب — High | private + no direct signing + broker + no-store | URL/range بعد revoke، فحص logs؛ 4 |
| T05 | viewer/technician يتوسع إلى invoice/serial — High | projection وtoken scope وexpiry وdigest | enumerate IDs/change fields/replay expired/revoked؛ 3/4/لاحق |
| T06 | account takeover/token theft/passwordless spam — High | Auth controls + secure session adapter + throttles | extraction/OTP enumeration/resend abuse؛ 2 |
| T07 | deep link hijack/replay/open redirect — High | verified links/PKCE/state/nonce/allowlist | code في جلسة أخرى + malformed redirect؛ 2 |
| T08 | malicious PDF/image/parser escape/bomb — Critical | quarantine، limits، isolated worker no network | polyglot/corrupt/large dimensions/CPU timeout؛ 4 |
| T09 | prompt injection يكشف أسرارًا/يكتب facts — High | no tools/secrets، schema، provenance، confirmation | multilingual instructions داخل PDF/OCR؛ 8/9 |
| T10 | AI يقترح DIY خطرًا أو recall كاذبًا — High | safety policy/kill switch/evidence gates | gas/HV/interlock وambiguous match/feed failure؛ 9/10 |
| T11 | حذف يتسابق مع upload/job/restore — Critical | deletion generation + manifests + sweep + restore ledger | delete during finalize/retry/restore؛ 4/6/11 |
| T12 | 100 صورة offline تفقد عند crash/full disk — High | atomic encrypted spool/queue + confirmation | kill process/reboot/full disk/key loss؛ 6/7 |
| T13 | admin/support misuse — High | consent scoped/time-bound، metrics-only default، audit | support دون consent/بعد expiry؛ 11 |
| T14 | serial/address/document leaks في logs/push — High | allowlist logging، generic push، no sensitive telemetry | canary PII/URL في payload/log/crash/backup؛ 2–11 |
| T15 | dependency/CI supply chain — High | pinned commits/checksums/lock/SBOM، protected releases | secret/dependency/license/artifact scans؛ 2/11 |
| T16 | SQL injection / admin XSS / CSRF — High | parameterized SQL، escaped UI، no HTML، same-site/CSRF إن cookies | malicious fields/CSRF في console عند وجودها؛ 2/11 |
| T17 | replay أو double-spend job/expense — High | operation receipts، unique occurrence، atomic quota | concurrent duplicate & key payload mismatch؛ 2/5/6 |
| T18 | forged score/safety/timestamp/hash — High | server authority، versions، recomputed SHA | score=100، fake hash/device clock، zero data؛ 5/7 |
| T19 | backup metadata دون bytes أو restore يعيد محذوفًا — Critical | مستقل encrypted object backup/manifest/deletion replay | isolated full restore + hash + RLS؛ 11 |
| T20 | SSRF عبر manual URL أو export remote content — High | reviewed domains، egress deny private IPs، redirect revalidation | localhost/metadata IPv6/DNS rebinding/redirect؛ 4/10 |
| T21 | cost DoS/storage exhaustion — Medium | per-user/home quotas atomically، compression، circuit breaker | parallel uploads تجاوز limit/slowloris؛ 4/11 |
| T22 | جهاز offline بقيت عليه نسخة بعد revoke — High | opt-in encrypted cache، lease وwipe عند الاتصال | revoked offline/reconnect/key removal؛ 6 |

## حدود لا يمكن إخفاؤها

لا يمكن استرجاع صورة نزّلها مستخدم مصرح، ولا معرفة سحب عضوية من جهاز مفصول فورًا. لا يثبت SHA صحة الواقعة أو وقت التقاطها. encryption at rest لدى المزود لا يمنع كل موظف privileged ولا يعادل end-to-end encryption. امتلاك DB credential إدارية يتجاوز RLS؛ تقليل الوصول وفصل المفاتيح والتدقيق يحد الأثر.

T22 يحتاج توازنًا: emergency offline اختياري محلي يمكن أن يبقى على جهازه حتى اتصال لاحق؛ وثائق العضو والمشاهد لا تُخزن offline افتراضيًا. هذا risk معلوم لا يُسوّق كسحب فوري؛ lease لا يعتمد على ساعة حائط قابلة للتلاعب وحدها. [OFFLINE](docs/OFFLINE.md) يحدد السياسة.

## نتيجة المراجعة الحالية

عولجت على مستوى التصميم: bypass الـviewer، دوام signed links، نسخة DB دون Storage، retry بعد حذف، وثقة OCR/hash. لا يوجد تطبيق لاختبار exploit أو ماسح CVEs لحزم إنتاجية. هذه ليست شهادة خلو ثغرات. كل T له بوابة في TESTING، وCritical/High لا يغلق إلا بدليل تشغيل في مرحلته.
