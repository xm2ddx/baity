# Authorization contract v1

عقد سياسة، وليس نتيجة RLS ناجحة. deny by default. الهوية anonymous مرفوضة لكل محتوى منزل. كل قرار يتطلب profile active + session مسموحة + home active + ownership/membership حية + scope العملية. لا يقبل role/home_id/actor من body كسلطة.

## الأدوار

OWNER مشتق من homes.owner_id، وبقية الأدوار في home_members. ADMIN يدير المحتوى، MEMBER يسجل تحديثات الأسرة، VIEWER يقرأ selected data فقط. المقصود بـnormal updates: إضافة جهاز/إكمال صيانة/إضافة وثيقة لنفسه/مسودة معاينة؛ ليس حذف تاريخ غيره أو إدارة الأدوار.

| المورد / العملية | OWNER | ADMIN | MEMBER | VIEWER |
| --- | --- | --- | --- | --- |
| منزل واسم ومنطقة زمنية | read/update؛ delete عبر reauth | read/update | read | اسم ملخص فقط |
| الغرف/الأصول | CRUD | CRUD | read/create/update حقول عادية | projection للأصول المختارة |
| serial / metadata خاصة | read/write | read/write | read/write داخل المنزل | لا وصول |
| خطة صيانة وحذف أصل | manage | manage | read فقط | summary مختار فقط |
| إكمال/تخطي مهمة | نعم | نعم | نعم مع سبب skip | لا |
| وثائق raw | جميع المصرح بها | جميع المصرح بها | own upload + explicit scope | explicit document scope فقط |
| ضمانات/مصروفات | manage | manage | read/create/update؛ لا حذف تاريخ | لا raw؛ summary اختياري بلا contact/cost |
| معاينة draft | manage | manage | own draft؛ read المصرح | لا إلا تقرير مختار |
| معاينة finalized | read؛ correction جديد | read؛ correction جديد | read المصرح | تقرير مختار |
| health snapshots | read | read | read | summary مختار؛ no raw reasons |
| دعوات/تعيين admin/revoke | owner-only | لا | لا | لا |
| transfer/delete/export all/temporary grant | reauth + scoped command | لا | لا | لا |
| export selected non-sensitive report | نعم | نعم | own inspection فقط | لا |
| emergency info | manage | manage | read/update | لا افتراضيًا |
| notifications/preferences/device | own فقط | own فقط | own فقط | own فقط |
| support access grant | explicit consent + reauth | لا | لا | لا |

التفاصيل الدقيقة للأعمدة تُثبت مع كل migration؛ UPDATE columns allowlist يمنع تغيير home_id/creator/revision/status authoritative. لا member يرقّي نفسه ولا admin يدعو owner. نقل أصل بين المنازل غير مدعوم؛ export/import صريح مستقبلًا وليس UPDATE home_id.

## مسارات خاصة

- profiles/preferences/device: self only. لا global list profiles؛ أسماء المشاركين عبر projection خاص بالمنزل بلا بريد/هاتف.
- catalog categories/currency: authenticated read؛ كتابة خادمية. recalls مصادر/إشعارات عامة لا تشتمل على تطابق ملكية المستخدم؛ recall_matches منزلية.
- audit/outbox/reauth/deletion/receipts: server-only، لا raw client SELECT. history API يعرض subset تجاري آمن ومرتبط بالمنزل، وليس جميع audit events.
- VIEWER: لا وصول raw لصفوف homes/assets/documents/expenses؛ grants لدور authenticated وحدها لا تميز viewer، لذا تمنع RLS هذا المسار له وتوفر endpoint projection يتحقق من member_resource_scopes ويرجع allowlist name/category/brand/model/condition/service summary إذا اختير. home summary يعرض الاسم فقط بعد تحقق العضوية. UUID guessing واستخدام PostgREST بدل endpoint لا يوسع الوصول.
- temporary technician: لا Auth household role ولا direct DB/Storage. token digest + expiry + revocation + asset active + grant scope في كل طلب. ملف manual مختار وخدمة مختارة فقط؛ لا serial/contact/address/invoice افتراضيًا. field scope whitelist لا SQL/jsonpath supplied by caller.
- support: console metrics لا محتوى؛ actor دعم معلوم وconsent له scope/reason/expiry. كل فتح content audited قبل الرد. break-glass separate server workflow بمراجعين اثنين وincident وتسجيل، لا زر يمنح القراءة الشاملة.

## المنفَّذ في PHASE 2 (مثبت باختبارات)

الأوامر والاستعلامات الموجودة فعليًا اليوم، وكلها دوال `security definer` بـ `search_path` مثبت، ممنوحة لـ `authenticated` ومسحوبة من `anon`/`public`. لا يملك العميل أي `INSERT/UPDATE/DELETE` مباشر على أي جدول.

| الاستدعاء | من يُسمح له | ما يعيده/يفعله |
| --- | --- | --- |
| `list_my_homes()` | أي عضو | منازل العضوية فقط؛ `tenure` محجوب عن VIEWER |
| `create_home` / `rename_home` | مالك؛ والتسمية للمسؤول أيضًا | إنشاء بمفتاح تكرار وإيصال، وتسمية بفحص `revision` |
| `list_home_members(home)` | OWNER/ADMIN: الكل — MEMBER/VIEWER: صفهم فقط — غير العضو: مجموعة فارغة | معرّف المستخدم والاسم والدور وتاريخ الانضمام. **لا بريد** |
| `list_home_invitations(home)` | OWNER فقط (غيره: فارغ) | الحالة المحسوبة والبريد المدعو. **لا token ولا digest** |
| `invite_home_member` / `revoke_home_invitation` / `revoke_home_member` | OWNER فقط | رمز يُعاد مرة واحدة، ويُخزَّن كبصمة؛ السحب يُبطل الدعوة غير المقبولة أيضًا |
| `accept_home_invitation(token)` | صاحب البريد المطابق والمُتحقق منه | استخدام واحد، وانتهاء صلاحية، وقفل المنزل قبل قفل الدعوة |
| `begin_home_reauth` → verifier → `delete_home` / `transfer_home` | OWNER + تحدٍ مُصدَّق من الخادم + `revision` مطابق | النقل يشترط قبول الطرف الآخر على نفس `revision`؛ الحذف مُسيَّج بـ generation |
| `accept_ownership` | ADMIN/MEMBER/VIEWER | قبول مؤقت الصلاحية يسبق النقل |
| `revoke_current_session` | صاحب الجلسة | يُفقد JWT صالح التوقيع وصوله فورًا |

### المرحلة 3 — الغرف والأصول

| الاستدعاء | من يُسمح له | ملاحظة التفويض |
| --- | --- | --- |
| `list_rooms` / `list_assets` / `get_asset` | OWNER/ADMIN/MEMBER | VIEWER يُستثنى في الدالة وفي سياسة RLS معًا |
| `create_room` / `update_room` | OWNER/ADMIN/MEMBER | مفتاح تكرار للإنشاء، و`revision` للتعديل |
| `delete_room` | OWNER/ADMIN | يفشل بـ `room_not_empty` إن بقي فيها جهاز |
| `create_asset` / `update_asset` / `set_asset_metadata` | OWNER/ADMIN/MEMBER | قائمة حقول مسموحة؛ `home_id` و`lifecycle` و`replaced_by` غير قابلة للكتابة هنا |
| `add_asset_identifier` / `remove_asset_identifier` | OWNER/ADMIN/MEMBER | يعيد `duplicate_in_home` كتحذير؛ لا بحث عابر للمنازل |
| `replace_asset` / `retire_asset` / `delete_asset` | OWNER/ADMIN | الحذف يفشل إن كان الجهاز مسجلًا كبديل لجهاز آخر |
| `grant_asset_scope` / `revoke_asset_scope` | OWNER/ADMIN | النطاق يسقط تلقائيًا مع سحب العضوية أو حذف الجهاز |
| `list_shared_assets` | أي عضو، وهو المسار **الوحيد** للـ VIEWER | أعمدة مسموحة: الاسم، النوع، الشركة، الموديل، الحالة. لا رقم تسلسلي ولا غرفة ولا تاريخ شراء ولا تفاصيل |
| `list_asset_categories` / `list_feature_flags` | أي عضو | كتالوج خادمي؛ نوع جديد لا يحتاج إصدار تطبيق |

الحالات السلبية المثبتة في `tools/rooms-assets.test.mjs`: جهاز في غرفة منزل آخر (مفتاح مركّب يرفض)، حذف غرفة عامرة، VIEWER لا يقرأ صفًا خامًا ولا حتى لجهاز شورك معه، مفتاح غير موجود في القالب، مفتاح محجوز يكرر حقيقة معروفة، حجم تجاوز الحد، استبدال بالنفس أو بجهاز من منزل آخر، حذف جهاز مشار إليه، تاريخ شراء مستقبلي، ونوع غير موجود في الكتالوج.

الحالات السلبية المثبتة في `tools/database.test.mjs`: عزل منزلين، منع كل كتابة مباشرة، منع ترقية الدور الذاتية، رفض المجهول، انتهاء عضوية مسحوبة، حساب قيد الحذف، جلسة محذوفة أو مسحوبة، تحدٍ غير مُصدَّق أو من جلسة أخرى، إعادة استخدام دعوة، وتأكيد أن كل جداول `public`/`private` عليها RLS.

### المنفذ في 5a — الصيانة

| الاستدعاء | من يُسمح له |
| --- | --- |
| `list_maintenance_plans` / `list_maintenance_tasks` / `list_maintenance_events` | OWNER/ADMIN/MEMBER — والمشاهد محجوب في الدالة وفي RLS معًا |
| `save_maintenance_plan` / `deactivate_maintenance_plan` / `generate_maintenance_tasks` | OWNER/ADMIN |
| `create_manual_task` / `complete_task` / `skip_task` | OWNER/ADMIN/MEMBER مع revision ومفتاح تكرار |
| `create_evidence_source` / `list_home_evidence` | OWNER/ADMIN/MEMBER، والرؤية تتبع `can_read_document` |

توصية الشركة مرفوضة على مستوى القيد بلا مصدر من نفس المنزل. التخطي يحتاج سببًا. الإنجاز ذرّي ولا يتكرر. استبدال الجهاز يُلغي مهامه المفتوحة ويوقف خططه. [اختبارات الصيانة](../tools/maintenance.test.mjs) تثبت ذلك مع عبور المنازل والكتابة المباشرة.

### المنفذ في 5b — صحة المنزل

`compute_home_health` و`get_home_health`: OWNER/ADMIN/MEMBER. لا يملك أي دور تطبيقي `INSERT/UPDATE/DELETE` على `health_score_snapshots` أو `health_score_components` — الكتابة من الدالة الخادمية وحدها، والمشاهد لا يقرأ اللقطة الخام ولا أسبابها. `set_asset_warranty_status` لنفس الأدوار الثلاثة، والادعاء من المستخدم بينما الختم الزمني من الخادم. [اختبارات الصحة](../tools/health-score.test.mjs) تثبت رفض الكتابة المباشرة وحجب المشاهد وعزل المنازل.

### المنفذ في 5c — المصروفات

| الاستدعاء | من يُسمح له |
| --- | --- |
| `list_expenses` / `expense_totals` | OWNER/ADMIN/MEMBER — والمشاهد محجوب في الدالة وفي RLS معًا |
| `save_expense` (تسجيل وتصحيح) | OWNER/ADMIN/MEMBER مع revision ومفتاح تكرار |
| `delete_expense` | OWNER/ADMIN فقط |

ما تنفقه الأسرة ليس ضمن نطاق ضيف للقراءة، فالمشاهد لا يرى مبلغًا. والعضو يسجل ويصحح ولا يحذف: حذف المصروف حذف لتاريخ التكلفة. لا كتابة مباشرة على `expenses` لأي دور — `select` وحده ممنوح، والباقي عبر دوال `security definer`. المفاتيح المركبة `(home_id, asset_id)` و`(home_id, maintenance_event_id)` تجعل استشهاد مصروف بجهاز أو حدث من منزل آخر مستحيلًا بنيويًا. [اختبارات المصروفات](../tools/expenses.test.mjs) تثبت ذلك مع عبور المنازل والدقة العشرية والتاريخ المستقبلي وإعادة تشغيل مفتاح التكرار.

### المنفذ في 6e — أجهزة التنبيهات

| الاستدعاء | من يُسمح له |
| --- | --- |
| `register_notification_device` | `service_role` فقط، عبر بوابة `notification-device` بعد تحقق Supabase Auth من الجلسة |
| `list_my_notification_devices` / `revoke_notification_device` | المستخدم على أجهزته هو فقط؛ لا يُعاد الرمز أو بصمته أو الجلسة |
| `resolve_notification_devices` | `service_role` فقط، أثناء محاولة إرسال حية بحجز صالح |

`private.device_tokens` بلا أي صلاحية لأدوار التطبيق. الرمز مشفّر بـAES-GCM بمفتاح خارج القاعدة ومربوط بالمستخدم والجلسة والتثبيت والمنصة. سحب الجلسة يمسح النص المشفّر فورًا. [اختبارات الأجهزة](../tools/notification-devices.test.mjs) تثبت العزل ومنع سرقة التثبيت أو الرمز والمسح عند الخروج.

**قاعدة عامة مثبتة باختبار دائم:** لا دالة في `public` أو `private` قابلة للتنفيذ من anon أو PUBLIC. [الحارس](../tools/function-privileges.test.mjs) يسأل PostgreSQL بعد تطبيق كل الترحيلات، لا نص الترحيلات.

### المنفذ في 6f — معلومات الطوارئ

| الاستدعاء | من يُسمح له |
| --- | --- |
| `get_home_emergency` | OWNER/ADMIN/MEMBER؛ المشاهد والغريب يحصلان على null دون كشف وجود المنزل |
| `save_emergency_information` | OWNER/ADMIN/MEMBER مع revision |
| `save_emergency_contact` | إضافة: OWNER/ADMIN مع مفتاح تكرار؛ تعديل: OWNER/ADMIN/MEMBER مع revision |
| `delete_emergency_contact` | OWNER/ADMIN مع revision |

لا صلاحية جدول لأي دور على `emergency_information` أو `emergency_contacts`. وثيقة التأمين يجب أن تكون من المنزل نفسه وقابلة للقراءة للمستدعي، والربط الذي لا يراه المستدعي لا يملك تغييره فلا يُسقطه حفظ العضو. [اختبارات الطوارئ](../tools/emergency.test.mjs) تثبت ذلك مع عبور المنازل وسحب العضوية.

### المنفذ في 7a — تقارير المعاينة

| الاستدعاء | من يُسمح له |
| --- | --- |
| `list_inspection_reports` / `get_inspection_report` | OWNER/ADMIN كل التقارير؛ MEMBER تقاريره فقط؛ VIEWER والغريب null |
| `start_inspection` | OWNER/ADMIN/MEMBER مع مفتاح تكرار؛ المقارنة فقط مع تقرير مُغلق يقرؤه المستدعي من نفس المنزل |
| `update_inspection_report` / `add_inspection_item` / `update_inspection_item` / `finalize_inspection` / `delete_inspection_draft` | مسودة يملكها المستدعي، أو أي مسودة لـOWNER/ADMIN |
| `start_inspection_correction` | OWNER/ADMIN على تقرير مُغلق |

تفسير «read المصرح» للعضو: تقاريره هو فقط. لا صلاحية جدول لأي دور على `inspection_reports` أو `inspection_items`، وtrigger يرفض تعديل التقرير المُغلق وعناصره حتى من مالك القاعدة، ويسمح فقط بمسح الروابط التي تُحذف مصادرها وبالحذف مع حذف المنزل. [اختبارات المعاينة](../tools/inspections.test.mjs) تثبت ذلك مع عبور المنازل وسحب العضوية.

### المنفذ في 7b — صور المعاينة

| الاستدعاء | من يُسمح له |
| --- | --- |
| `attach_inspection_media` / `remove_inspection_media` | من يملك تعديل المسودة (OWNER/ADMIN لأي مسودة، والعضو لمسودته)؛ المستند من نفس المنزل ويقرؤه المستدعي ومستلَم من البوابة |
| الصور داخل `get_inspection_report` | بقاعدة قراءة التقرير نفسها؛ عنوان المستند يُخفى عمّن لا يقرؤه |
| `delete_document` | OWNER/ADMIN كما كان، ويُرفض المستند المرتبط بمعاينة (`document_in_inspection`) |

لا صلاحية جدول لأي دور على `inspection_media`. البصمة تُنسخ من المستند على الخادم عند الربط، والإغلاق يرفض الصورة غير المفحوصة أو المرفوضة أو المتغيرة البصمة، وtrigger يثبت الصور بعد الإغلاق حتى أمام مالك القاعدة. [اختبارات الصور](../tools/inspection-media.test.mjs) تثبت ذلك مع عبور المنازل.

## RLS patterns المطلوب إثباتها

### المنفذ في 4a — الضمانات اليدوية

`list_asset_warranties/save_warranty`: OWNER/ADMIN/MEMBER فقط؛ `delete_warranty`: OWNER/ADMIN مع revision ومفتاح تكرار. لا قراءة raw أو RPC للـVIEWER حتى مع scope للجهاز. كل كتابة مباشرة ممنوعة. الحفظ يرفض الحقول غير المعروفة وادعاء source_verified، ويأخذ هوية التأكيد ووقته من الخادم. التأكيد السابق لا ينتقل تلقائيًا إلى تعديل جديد. [اختبارات الضمان](../tools/warranties.test.mjs) تثبت allow/deny وreplay بعد سحب العضوية وحذف المنزل.

لا مستندات أو توثيق خارجي في 4a؛ عقد الوثائق أعلاه يبقى متطلبًا للشريحة التالية.

### المنفذ في 4c — قراءة مستندات الجهاز

`list_asset_documents(home, asset)`: OWNER/ADMIN/MEMBER، والرؤية من `can_read_document` وحدها. الربط ليس مشاركة: مستند المالك المربوط بجهاز مشترك لا يظهر للعضو إلا بنطاق صريح (`grant_document_scope`)، وسحب النطاق يخفيه مرة أخرى. VIEWER لا يقرأ شيئًا، وغير العضو يحصل على مجموعة فارغة بلا كشف وجود الجهاز. `document_links` يبقى ممنوعًا على كل أدوار التطبيق قراءةً وكتابة. [اختبارات الربط](../tools/asset-documents.test.mjs) تثبت ذلك مع سحب العضوية ومنع ربط مستند من منزل آخر وقصر إلغاء الربط على OWNER/ADMIN.

USING يحد الصف القديم؛ WITH CHECK يثبت المنزل والصلاحية في الصف الجديد. membership lookup helper في private schema يعيد boolean للـcaller فقط، fixed search_path، لا recursive RLS على home_members ولا configurable user_id. إنشاء المنزل ومرجع مالكه ذري تحت RPC ومقيد auth.uid(). Mutation home lock يمنع سباق revoke/delete مقابل الكتابة الحساسة.

storage.objects لا يسمح client raw read/list/write؛ upload عبر capability واحدة لمفتاح خادمي quarantined لا overwrite. download عبر بوابة authorization. service_role server-only bypass يعني أن RLS لا يحمي خطأ worker؛ اختبارات IDOR تُجرى على endpoints أيضًا. [مرجع Supabase](https://supabase.com/docs/guides/storage/security/access-control).

## الجلسة وإعادة المصادقة

الأدوار من DB فتُسحب العضوية عند الطلب التالي مهما كان JWT قديمًا. profile status يمنع الحساب المحذوف قبل انتهاء token. للتحقق القوي من signout: auth session_id حي، ومعه سجل app revocation عند الحاجة وسياسات timeout صريحة؛ لا تعتمد على JWT expiry وحده. [Supabase sessions](https://supabase.com/docs/guides/auth/sessions).

reauth challenge: server issues nonce bound to actor/session/operation/resource، expires بعد 5 دقائق مقترحة، Auth challenge freshly verified على الخادم، ثم receipt single-use داخل transaction العملية. refresh token أو timestamp من العميل أو biometric لا تكفي. OAuth fresh-auth behavior يُتحقق منه في PHASE 2؛ إن لم يقدم provider دليلًا صالحًا، operation fails closed ويطلب OTP تحقق مناسبًا بدل تجاوز الشرط.

## اختبارات إلزامية في PHASE 2 وما يليها

fixtures: A مالك H1، B مالك H2، C admin H1، D member H1، E viewer H1 بنطاق asset1، F revoked، G deleted، anonymous. اختبار SELECT يعاين النتائج لا مجرد عدم وقوع exception، وUPDATE/DELETE يعاين عدد الصفوف والحالة النهائية. positive control لكل denial لمنع passing suite لأن الجميع ممنوعون. حالات التفصيل في [TESTING](../TESTING.md).
