# Expected edge behavior

كل حالة acceptance contract pending test؛ لا تعني وجود تنفيذ. يتبع TESTING معرف E بالترتيب.

| ID | الحالة | السلوك المطلوب / مرحلة |
| --- | --- | --- |
| E01 | no brand/no serial | NULL و«غير معروف»؛ إضافة يدوية لا تُمنع؛ 3 |
| E02 | ضمان lifetime | term_kind explicit ومصدر/شروط؛ لا تاريخ نهاية مصطنع؛ 4 |
| E03 | ضمان قطع بمواعيد مختلفة | صفوف scopes متعددة وتنبيه لكل نطاق مع dedupe؛ 4/6 |
| E04 | skipped maintenance | reason + event، لا completed؛ الخطة تستمر من anchor؛ 5 |
| E05 | asset replaced | رابط successor داخل المنزل، وقف plans القديمة، التاريخ يبقى؛ 3/5 |
| E06 | home sold | transfer مقبول وreauth؛ الفواتير الشخصية لا تصدر تلقائيًا؛ 2/لاحق |
| E07 | شخص غادر الأسرة | membership/scopes/token grant revoke، كل طلب جديد مرفوض؛ حدود offline معلنة؛ 2/6 |
| E08 | owner lost account | provider recovery، لا support يتحايل على الملكية؛ 2/11 |
| E09 | inspection partial upload | count confirmed/pending؛ no fully synced/finalized؛ 7 |
| E10 | same photo twice | client ID idempotent؛ لا dedupe/query عالمي يكشف homes؛ 7 |
| E11 | delete image during retry | cancellation wins/generation checked؛ cleanup orphan؛ 4/7 |
| E12 | diagnostic after deleted asset | not_found/cancelled، لا نتيجة تخزن ولا asset يعاد؛ 9 |
| E13 | recall withdrawn | alert withdrawn مع source وتاريخ دون فقد التاريخ؛ 10 |
| E14 | feed down days | unavailable/stale timestamp لا «آمن»؛ 10 |
| E15 | manufacturer URL changes | old provenance retained، reverify official، unavailable إن تعذر؛ 4/10 |
| E16 | push after task complete | inbox/current task completed؛ no re-open؛ 6 |
| E17 | same serial in two homes | مسموح؛ لا global unique ولا enumeration؛ 3 |
| E18 | duplicate asset within home | اقتراح دمج خاص بالمستخدم؛ لا حذف/دمج تلقائي؛ 3 |
| E19 | bad OCR | candidates/unreadable، user confirms، لا serial متوقع؛ 8 |
| E20 | huge PDF/corrupt image | quota/decoder limits، quarantine reject، friendly error؛ 4 |
| E21 | wrong clock/timezone change | server authority/UTC، dates محلية وreschedule canonical بلا duplicate؛ 5/6 |
| E22 | token expired during upload | pause/refresh/same key/resume، no duplicate document؛ 4 |
| E23 | deleted home while background work | deleting fence ثم hard delete؛ old generation rejected؛ 4/6 |
| E24 | old app/new backend | additive compatibility/unknown state، sensitive fail closed؛ 2–11 |
| E25 | disk full/process kill during capture | لا success قبل durable save؛ preserve existing queue؛ 6/7 |
| E26 | key lost before sync | لا fake recovery؛ إبلاغ أن غير المتزامن غير قابل لفك التشفير؛ 6 |
| E27 | warranty start unknown | NULL، expiry reminder فقط إذا end معلوم؛ 4 |
| E28 | notification quiet hours changed | cancel old schedule version وإعادة جدولة واحدة؛ 6 |
| E29 | export ready ثم revoke | download denied وتنظيف الملف عند expiry؛ 7 |
| E30 | account deletion with shared homes | لا ownerless home؛ transfer أو delete واضح، profile suspended؛ 2/4 |
