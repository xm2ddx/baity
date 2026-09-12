# Release gates and delivery plan

**Production gate: BLOCKED — no application, backend, or runtime security evidence yet.** هذه حالة المشروع الطبيعية بعد مرحلتي التصميم، وليست فشل اختبار ميزة نُفذت.

## CI الآن

[foundation workflow](.github/workflows/foundation.yml) يشغل فحوص عقود/وثائق فقط على PR/push. checkout pinned إلى commit تحقق عبر official release/tag؛ permissions contents:read، persist-credentials:false، لا deploy secrets ولا pull_request_target. لا remote موصول، لذلك لم يعمل GitHub Actions مستضافًا بعد. Node runner version يُسجل؛ toolchain إنتاجي pinned لاحقًا.

## PR gate مع أول تطبيق

dart format --output=none --set-exit-if-changed، flutter analyze، unit/widget/integration، supabase reset+migration+pgTAP/RLS، edge/worker tests، secret scan لكل repository والتاريخ، dependency/license/SBOM/security scan، artifact secret inspection. كل الأدوات والحزم/actions pinned بعد official verification، lockfiles committed، automated update PRs تراجع ولا auto-merge security-sensitive changes. لا continue-on-error أو skip عند غياب Docker/Flutter في job مطلوب.

في PHASE 2: أضف Android release build وiOS build على macOS وتسجيل flutter doctor/toolchain. التوقيع عبر CI secret storage/account المشغل؛ iOS build unsigned ليس اختبار store signing. لا production secrets في fork PR ولا prod data في test fixtures.

## بوابة الإنتاج الكاملة

| المجموعة | أدلة مطلوبة |
| --- | --- |
| Functional/Architecture/DB | رحلات signup→home→room→asset→warranty→maintenance→inspection→export→revoke/delete، حدود features، constraints/index plans |
| Authorization | RLS/roles/Auth/document/share/signed-ticket positive+negative، revoked/deleted/expired/old-client |
| Content/AI | parser quarantine/bombs، injection/safe triage، recall exactness؛ disabled feature مثبتة لا مجرد زر مخفي |
| Integrity/Privacy | health golden+DB authority، data inventory/PDPL review، Apple/Google disclosures تطابق actual SDK traffic |
| Recovery | backup **واستعادة فعلية**، RPO/RTO، storage hashes، deleted-data replay، rollback drill |
| Device/UX | Android/iOS release، offline 100 photos، large font/RTL/VoiceOver/TalkBack، slow network/low memory |
| Operations/Cost | dashboards thresholds/oncall، quotas/cost model، SBOM/advisories، no known Critical/High، no unresolved known data loss |

التنفيذ لكل finding: fix → regression → rerun affected gates؛ إعادة audit شامل قبل الإنتاج. نتيجة فحص وثائق ناجحة لا تُمرر runtime gate. دليل كل gate يسجل commit/environment/tool versions/test IDs/result/artifact/timestamp/reviewer. لا تستخدم «خالٍ تمامًا من الأخطاء»؛ أي تقرير جودة يحدد النطاق والقيود.

## النشر والتراجع

local synthetic → staging مستقل → migration expand → backfill checkpoints → compatibility verification → canary backend/flag → rollout mobile تدريجي حسب قنوات المتاجر → contract بعد إيقاف دعم العميل القديم. حماية الفرع ومراجعات CODEOWNERS تتطلب GitHub identities يحددها المشغل، فلا نخترع أصحاب مراجعة.

لا نشر إنتاجي أو رفع متجر أو إنشاء حساب سحابي في PHASE 0/1. خطة الخروج تستعيد app/flag السابق مع schema متوافق؛ restore مدمر آخر خيار incident بعد تحقق نطاقه وبياناته.
