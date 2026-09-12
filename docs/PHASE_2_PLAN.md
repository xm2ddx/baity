# Next phase — Auth + Homes + RLS

هذه خطة المرحلة التالية فقط؛ لم يبدأ تنفيذها في هذه الدفعة.

## Preparation

تحقق latest stable Flutter artifact وbundled Dart/provenance ثم pin؛ SDK/CLI/Docker local installation موثق، flutter doctor، provider/project PostgreSQL version parity. اختر secure session adapter بعد official package review وnative tests. اسم bundle وApple/Google identities وGitHub remote/region قرارات تجهيز لاحقة؛ بيانات مصطنعة محليًا أولًا. يحتاج iOS runner macOS؛ Windows لا يثبت iOS build.

## Vertical slice

1. scaffold Flutter Android/iOS مع feature-first directories للميزات المُنفذة فقط، Arabic localization/theme/navigation، typed Result/HomeId/Role، لا logic داخل Widgets.
2. migrations profiles/currency_codes/homes/home_members وprivate auth helpers + audit minimal + reauth/operation receipts اللازمة؛ create-home transaction وactive profile check وsingle-owner FK. currency_codes قبل home FK؛ default grants revoked، RLS tests من أول migration.
3. Email OTP/provider-managed session، secure persistence، PKCE callback validation، revoke/signout، expired/error flows. Apple/Google adapters/config إن أضيفت لا تتجاوز provider evidence.
4. create/read/rename home، list own memberships، invite/revoke owner-only بإثبات بريد مطابق، fresh reauth contract لdelete/transfer. لا حساب دعم full read.
5. delete-home في هذه المرحلة بلا files، لكن lifecycle/job API لا يتعارض مع إضافة Storage purge بالمرحلة 4. race-safe owner transfer اختبار قبل عرضه؛ لا endpoint واسع مع UI مخفي.

## Exit criteria

A01–A05/A08/A12/A13/A16 ناجحة، positive/negative لكل table/RPC وforeign key؛ unit/widget/integration، lint/format، Android release وiOS build على macOS، local token storage inspection، deep-link replay/OTP abuse، redacted logs، RTL/large font/screen reader الأساسية. no Critical/High معروف ضمن الاختبارات. profile/delete/session races مثبتة لا mocked فقط. migration from empty + reset + compatible previous client fixture.

لا يظهر offline writes قبل تنفيذ durable encrypted queue؛ PHASE 2 network outage يعرض failure واضحة ولا يفقد input form أثناء retry. cache token secure مطلوب الآن، cache بيانات المنزل يأتي PHASE 6. التقرير بعد المرحلة يسجل changed files/tests/results/security/privacy/performance/risks/next phase مثل التقرير الحالي.
