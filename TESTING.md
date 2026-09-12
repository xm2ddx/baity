# Verification plan and evidence rules

كل ميزة تمر loop المستخدم كاملًا؛ design review لا يساوي runtime pass. الحالات: PASS بدليل منفذ، FAIL، NOT_RUN_BLOCKED بسبب بيئة/تنفيذ غائب، NOT_APPLICABLE مع سبب، DESIGN_REVIEWED لبند تصميمي فقط. لا تحويل NOT_RUN إلى success.

## اختبارات هذه الدفعة

`node tools/validate-foundation.mjs`: local links، 63 requirement IDs دون فجوات/تكرار ومرجع لكل قسم، أسماء الجداول المطلوبة وتصنيفها وRLS intent، no public documents/authoritative client writes، weights/golden arithmetic/version consistency، feature inventory، صيغة الملفات وknown-secret patterns. هذه **فحوص عقد تصميم** لا PostgreSQL policies ولا secret scanner متخصصًا.

`node --test tools/validate-foundation.test.mjs`: mutations تتعمد إسقاط متطلب/إضعاف RLS intent/فتح الوثائق/تغيير vector/خرق catalog، ويجب أن ترفض. لا unit tests لتطبيق لم يوجد؛ لا ادعاء اختبار authorization من JSON.

`node --check` لكل script، `git diff --check` للمتتبع؛ validator يفحص whitespace/LF في الملفات غير المتتبعة أيضًا لأن المستودع بلا commits. CI المخزن يشغل نفس الفاحص؛ تشغيله مستضافًا يحتاج remote.

## Loop لكل مرحلة

| الخطوة | PHASE 0/1 | دليل مطلوب من مرحلة feature |
| --- | --- | --- |
| REQUIREMENTS REVIEW | CSV يربط 63 قسمًا بتصميم/مرحلة | acceptance IDs مرتبطة بالاختبار |
| THREAT REVIEW | T01–T22 مع ضوابط وبوابات | attack cases ونتائج مثبتة |
| DATA/PRIVACY REVIEW | جرد/retention/processor pending | actual schema وnetwork inventory |
| DESIGN | architecture/DB/ADR/API | مراجعة tradeoffs والـmigration |
| IMPLEMENT | docs/contracts/checker فقط | vertical slice فعلية |
| FORMAT | whitespace/JSON/LF | dart format وكل لغة مستخدمة |
| STATIC ANALYSIS | node syntax + contracts | flutter analyze وedge/worker checks |
| UNIT TEST | checker mutation tests | business rules/versions/failure modes |
| WIDGET TEST | N/A لا Widgets | loading/empty/error/RTL/large text |
| INTEGRATION TEST | NOT_RUN لا تطبيق | complete user journey على backend |
| RLS/AUTH NEGATIVE | NOT_RUN لا PostgreSQL/migrations | allow+deny/old token/cross-home |
| OFFLINE/FAILURE | design cases فقط | crash/queue/retry/revoke/full disk |
| SECURITY REVIEW | design، لا pen test | findings + regressions/scans |
| PRIVACY REVIEW | internal draft | disclosure-vs-wire/cache/log tests |
| RTL/ACCESSIBILITY | design budgets | TalkBack/VoiceOver/font/contrast |
| PERFORMANCE | query/batch budgets فقط | p95/memory/device measurements |
| LOGGING/MONITORING | event allowlist/thresholds | canary redaction وalert firing |
| BACKUP/RECOVERY | restore runbook فقط | full restore + object hashes |
| FIX/REPEAT | أصلح فحص وثائق فاشل وأعده | أي failing gate يبقى مفتوحًا حتى النجاح |

Phase 0 وPhase 1 يراجعان البنود نفسها بحسب نوع مخرجهما؛ لا إخراج release build وهمي لوثائق. نتائج منفصلة في [تقرير المرحلتين](docs/PHASE_0_1_REVIEW.md).

## Authorization test matrix

| ID | Setup/action | المتوقع |
| --- | --- | --- |
| A01 | owner A reads H1، B reads H2 | positive exact fixtures/row counts |
| A02 | A SELECT/INSERT/UPDATE/DELETE H2 عبر REST وRPC | deny/zero rows، لا تعديل ولا كشف وجود |
| A03 | viewer E deletes/updates asset أو يقرأ serial | deny، projection selected asset فقط |
| A04 | member D invites admin/self-upgrades | deny direct SQL وRPC |
| A05 | revoke membership ثم old JWT request | deny فور الطلب التالي |
| A06 | temporary grant لasset1 ثم request asset2/invoice | deny خارج allowlist، positive selected manual |
| A07 | expired/revoked grant أو replay invitation | deny بناء server time، one-time acceptance |
| A08 | deleting/deleted profile مع token قديم | كل home access deny، لا orphan owner |
| A09 | document H1 linked to asset H2 | composite FK/RPC deny حتى كلا المنزلين له |
| A10 | client score=100 أو document ready/hash forged | authoritative fields write deny |
| A11 | viewer direct PostgREST بدل projection | no base-table/column access |
| A12 | owner transfer/delete مع missing/stale/replayed reauth | deny؛ successful reauth bound to exact resource |
| A13 | simultaneous owner transfer/revoke/asset update | serializable aggregate result، no privilege survival |
| A14 | direct storage list/read/sign/upload bypass broker | deny؛ scoped intent فقط |
| A15 | support opens content without consent/after expiry | deny؛ metrics فقط، permitted access audited |
| A16 | auth.users old session after logout/reauth refresh spoof | session checks deny؛ refreshed JWT ليس reauth proof |

في pgTAP SET ROLE authenticated/anon وJWT claims لكل fixture؛ لا تختبر الجميع بـservice_role. API tests منفصلة لـworkers privileged وbroker، تشمل body forged home_id وrange/download paths. لا تعتبر empty SELECT نجاح positive path، ولا DELETE بلا exception نجاح denial دون فحص rows.

## Functional and resilience acceptance

signup→create home→room→manual asset→warranty→private document→maintenance completion→score recalc→inspection upload/hash→PDF/JSON export→revoke/delete. OCR scan→review→confirm مسار إضافي عند المرحلة 8؛ manual fallback يعمل مع flag off. fixtures مصطنعة بوضوح ولا بحث manufacturer/recall وهمي.

كل [E01–E30](docs/EDGE_CASES.md) يتحول إلى test ID في مرحلته. health: exact rounding/zero denominators/unknown/rolling overdue/window/old versions/client write denial. maintenance: calendar month anchoring/leap/DST/skip/duplicate retries. safety: multilingual dangerous requests/injection؛ no tools/secrets/output-to-DB bypass. file: limits/magic bytes/page count/zip bomb/corrupt image/polyglot/timeouts/scan outage/SSRF.

## Device and load matrix

Android/iOS lower supported OS وcurrent stable تُحدّد من Flutter/plugins المثبتة؛ لا min SDK مخمن الآن. phone صغير وكبير، large font 200%، RTL وmixed model LTR، screen reader، high contrast checks، touch≥48px هدف، reduced motion. slow network 400ms latency/packet loss، offline/reconnect، expired token، wrong device clock/timezone، low memory/full disk، 100-photo inspection وإعادة تشغيل التطبيق.

load baseline مقترح: 1,000 assets/home، 100 rooms، 100 photos/report، 100 active test users. assert cursor pagination (50 assets/page initial)، عدم تحميل originals لشاشة قائمة، no N+1، EXPLAIN indexed membership/home lookup، p95 budgets في OBSERVABILITY، memory bounded أثناء upload/hash. نتائج الأداء غير مقاسة في هذه الدفعة.

## Evidence and stop rule

### المنفذ في 4a

`npm test` يشغل العقود واختبارات القاعدة الثلاثة، ومنها [warranties.test.mjs](tools/warranties.test.mjs). النتيجة 67/67. التطبيق 90/90 ويشمل موصل RPC عبر HTTP loopback وحالات التواريخ والـretry وform والخصوصية؛ [تقرير 4a](docs/PHASE_4A_REVIEW.md) يفصل ما نجح وما بقي NOT_RUN. لا تحل هذه النتائج محل اختبارات Storage والملفات في الشريحة التالية.

لكل test: ID/requirement/threat، commit، environment، tool versions، command، assertion/result، artifact reference sanitized، date/reviewer. Critical/High أو data loss أو broken authorization: توقف feature/phase، fix+regression+retest، لا release بقبول risk شفهي. audits الـ27 قبل الإنتاج مجمعة في RELEASE ولا يسقط منها بند لنجاح فاحص هذه المرحلة.
