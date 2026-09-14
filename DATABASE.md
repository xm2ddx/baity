# Database — logical model v1

تصميم منطقي للتنفيذ التدريجي، **ليس DDL مُنفذًا**. PHASE 2 يبدأ profiles/homes/home_members وقواعد الوصول فقط؛ الجداول اللاحقة لا تُنشر الآن. الأسماء المطلوبة محفوظة، والإضافات أدناه لها سبب وظيفي. [عقد الأساس](contracts/foundation.json) يسجل تصنيف الجداول وإصدار القواعد، ولا يولد SQL تلقائيًا.

## الأنواع والقواعد المشتركة

- PK = UUID عشوائي؛ لا serial ولا عنوان في رابط. FK للهوية يشير إلى auth.users إلا حيث يحتفظ سجل تاريخي بهوية مجهّلة بعد الحذف.
- `created_at/updated_at` = timestamptz خادمي، `revision` = bigint موجب للتزامن. تواريخ الشراء والضمان = date؛ timezone اسم IANA في المنزل/تفضيلات المستخدم. device captured_at منفصل وغير موثوق للوقت.
- المال `numeric(19,4)` + currency FK إلى currency_codes(code char(3), minor_units). JSON wire قيمة decimal string، وDart Money يرفض double؛ التحقق من الدقة بحسب العملة. لا جمع SAR/USD بلا تحويل صريح ذي مصدر وتاريخ.
- النصوص محدودة الطول، nonempty عند اللزوم؛ NULL معلومة غير معروفة لا سلسلة «unknown» ولا تاريخ وهمي. JSONB للخصائص الاختيارية ذات schema_version فقط، لا دفن العلاقات أو الصلاحيات داخله.
- الجداول المنزلية تحمل home_id NOT NULL وUNIQUE(home_id,id). أي FK بين جدولين منزليين تستخدم (home_id,parent_id) → (home_id,id) حتى لا يربط المستخدم وثيقة المنزل A بجهاز B. هذا تكرار مُبرر لحد العزل، لا نسخ facts.
- حالة المنزل active/deleting؛ لا soft delete عام. منع الكتابة إلى deleting داخل transaction، وhard delete بعد اكتمال purge. UUID لعنصر محذوف لا يعاد استعماله.
- RLS على كل جدول exposed، grants أقل صلاحية مع USING وWITH CHECK؛ service-only أيضًا لا grants للعميل. وظائف definer بعقد محدود وsearch_path ثابت وREVOKE EXECUTE FROM PUBLIC. تنفيذ الملكية والحذف وتغيير العضوية RPC فقط.
- فهارس home_id + مفاتيح التصفية والترتيب، وفهارس FKs الطرفية؛ لا افتراض أن FK يولد index تلقائيًا. كل migration تضيف الفهارس والسياسات والاختبارات معها. [PostgreSQL constraints](https://www.postgresql.org/docs/current/ddl-constraints.html).

## العلاقات الأساسية

```mermaid
erDiagram
  profiles ||--o{ homes : owns
  homes ||--o{ home_members : shares
  homes ||--o{ rooms : contains
  rooms |o--o{ assets : locates
  homes ||--o{ assets : records
  assets ||--o{ asset_identifiers : identifies
  assets ||--o{ warranties : covers
  assets ||--o{ maintenance_plans : schedules
  maintenance_plans |o--o{ maintenance_tasks : generates
  maintenance_tasks |o--o{ maintenance_events : resolves
  documents ||--o{ document_links : attaches
  assets |o--o{ document_links : references
  homes ||--o{ inspection_reports : documents
  inspection_reports ||--o{ inspection_items : includes
  inspection_items ||--o{ inspection_media : proves_bytes
  documents ||--o{ inspection_media : stores
  homes ||--o{ health_score_snapshots : measures
  health_score_snapshots ||--|{ health_score_components : explains
```

المخطط يلخص العلاقات؛ المرجع الكامل والجداول الإضافية أدناه. لا يستنتج RLS من هذا الرسم.

## الهوية والمنزل والأصول

| الجدول / مرحلة | الحقول الرئيسية عدا المشتركة | قيود وفهارس وحذف |
| --- | --- | --- |
| profiles / 2 | id FK auth.users PK، display_name?، locale، timezone، status active/deleting | قراءة ذاتية؛ البريد يظل في Auth لا نسخة غير لازمة؛ حذف بعد سير عمل الحساب |
| homes / 2 | owner_id FK profiles، name، tenure owner/tenant/other، property_type، timezone، currency_code، lifecycle، deletion_generation bigint | owner_id RESTRICT عند حذف الحساب؛ مالك واحد بمرجع واحد؛ index(owner_id) |
| home_members / 2 | home_id، user_id FK profiles، role ADMIN/MEMBER/VIEWER | UNIQUE(home_id,user_id)، index(user_id,home_id)؛ OWNER مشتق من homes.owner_id وليس صفًا ثانيًا؛ سحب = DELETE |
| rooms / 3 | home_id، name، floor_label?، sort_order | floor نص اختياري لتفادي جدول طوابق بلا حاجة؛ حذف غرفة مستخدمة RESTRICT مع نقل الأصول صراحة |
| asset_categories / 3 | code PK text، label_key، template_version، metadata_schema jsonb | catalog خادمي قابل للإضافة؛ category ليست enum مغلقة؛ لا بيانات شخصية |
| assets / 3 | home_id، room_id?، category_code FK، name، brand?، model?، purchased_on?، condition good/fair/poor/unknown، lifecycle active/replaced/retired، replaced_by_id?؛ warranty_status unknown/has_coverage/no_warranty وwarranty_status_verified_at? تضاف في 4 | FK غرفة وبديل من نفس المنزل؛ منع replaced_by=self والدورات عبر command؛ index(home_id,room_id,id) |
| asset_identifiers / 3 | home_id، asset_id، kind serial/barcode/other، value، value_normalized generated، provenance_id? يضاف في 4 | UNIQUE(asset_id,kind,value_normalized) — التطبيع (حروف كبيرة + قص المسافات) أدق من المقارنة الحرفية ويمنع تكرارًا صامتًا؛ serial يتكرر بين منزلين ومسموح، وduplicate داخل المنزل تحذير يعاد للمستخدم لا رفض ولا بحث عالمي |
| asset_metadata / 3 | home_id، asset_id، schema_version، properties jsonb | UNIQUE(asset_id)؛ حدود حجم ومفاتيح whitelist من template؛ لا تكرار brand/model/serial |

category seed planned: air_conditioner, water_heater, refrigerator, freezer, washer, dryer, oven, dishwasher, water_pump, water_tank, filter, elevator, fire_extinguisher, smoke_detector, tv, router, generator, solar_equipment, other. templates تيسير إدخال فقط، لا ضمان أو جدول مصنع مُختلق.

## الوثائق والضمانات والمعالجة

| الجدول / مرحلة | الحقول | قيود وسلوك |
| --- | --- | --- |
| documents / 4 | home_id، kind invoice/warranty/manual/contract/maintenance_receipt/insurance/inspection_report/other، bucket، object_key، state reserved/quarantined/scanning/ready/rejected/deleting، byte_size bigint، detected_mime، sha256 bytea، created_by، original_preserved bool، source_url?، retrieved_at?، document_version? | UNIQUE(bucket,object_key)، hash length=32 عند ready؛ ready لا يكتبه client؛ المصدر الرسمي لا يثبته URL وحده؛ purge قبل حذف metadata |
| document_links / 4 | home_id، document_id، asset_id?، warranty_id?، maintenance_event_id?، inspection_report_id? | exactly one target؛ composite FKs؛ unique لكل زوج document/target بفهرس جزئي؛ لا polymorphic UUID بلا FK |
| warranties / 4 | home_id، asset_id، provider?، coverage_scope، term_kind fixed/lifetime/unknown، start_date?، end_date?، coverage_notes?، claim_contact?، verified_status unverified/user_verified/source_verified، provenance_id? | fixed يحتاج end_date؛ start قد يبقى NULL؛ end>=start إذا عُرفا؛ lifetime/unknown بلا end؛ عدة صفوف لأجزاء ضمان مختلفة؛ الوثيقة عبر document_links فقط |
| upload_intents / 4، إضافة | home_id، document_id، actor_id، object_key، state، expected_bytes، expires_at، deletion_generation، idempotency_key | خادمي؛ اسم عشوائي، لا overwrite؛ reserve quota atomically؛ UNIQUE(actor_id,idempotency_key)؛ تنظيف حجوزات منتهية |
| extraction_candidates / 8، إضافة | home_id، document_id، asset_id?، field_name، value?، confidence numeric(5,4)?، source locator، user_verified bool، verified_by?، verified_at?، provider_version، state proposed/accepted/rejected/unreadable | confidence 0..1 أو NULL إذا لا يوفرها المزود؛ تأكيد ذري يحدّث fact وprovenance؛ النموذج لا يملأ user_verified |
| evidence_sources / 4، إضافة | home_id، document_id?، source_url?، retrieved_at?، document_version?، checksum?، locator?، evidence_kind، verified_by? | على الأقل document أو source_url؛ دليل خارجي لا يحتفظ بالملف دون حاجة؛ لا claims manufacturer بلا مصدر مطابق |

provenance_id في fact يشير إلى evidence_sources عند وجود دليل؛ أعمدة provenance الاختيارية في assets/identifiers تضاف بمرحلة 4 بعد جدول evidence_sources، ولا تنشئ مرحلة 3 FK إلى جدول غير موجود. candidate يحتفظ بمصدر الاستخراج والتأكيد بصورة منفصلة. user manual entry يسجل actor ووقت التغيير، ولا يلزمه مستند. حذف المصدر يزيل رابط provenance أو يجعل الحالة unverified عبر command؛ لا يبقى source_verified بلا دليل. المستندات المشتركة داخليًا أو الفنية تتطلب scope إضافيًا، لا مجرد معرفة UUID.

**تنفيذ 4a:** جدول warranties وحده منفذ من هذه المجموعة، مع revision وcreated_by/updated_by وverified_by/verified_at. حالتا التحقق المتاحتان الآن unverified/user_verified فقط، وprovenance_id مؤجل حتى evidence_sources. حد 50 ضمانًا لكل جهاز، 200 حرف لنطاق التغطية، 120 للجهة، 2000 للملاحظات، 240 للتواصل. حذف الأصل مقيد لحفظ التاريخ، وحذف المنزل يزيل بيانات ضماناته. بقية هذه المجموعة تصميم غير منفذ؛ [تقرير 4a](docs/PHASE_4A_REVIEW.md).

## الصيانة والصحة والمصروفات والتنبيهات

| الجدول / مرحلة | الحقول | قيود وفهارس |
| --- | --- | --- |
| maintenance_plans / 5 | home_id، asset_id، title، recommendation_type، evidence_source_id?، recurrence_kind day/month/once، interval_count?، anchor_date، schedule_version، priority، safety_required bool، active | MANUFACTURER_RECOMMENDED يحتاج دليل؛ positive interval؛ history لا يعاد تفسيره عند تغيير plan |
| maintenance_tasks / 5 | home_id، plan_id?، asset_id، due_on، occurrence_key، status open/completed/skipped/cancelled، priority، safety_required، completed_at? | UNIQUE(plan_id,occurrence_key) للـplan؛ index(home_id,status,due_on)؛ manual task لها idempotency مستقل |
| maintenance_events / 5 | home_id، asset_id، task_id?، event_kind completed/skipped/repair/replacement، performed_on، recorded_at، performed_by، notes?، skipped_reason? | الأحداث append-only؛ correction حدث جديد؛ task واحدة لا تُستكمل مرتين؛ المال في expenses |
| health_score_snapshots / 5 | home_id، health_score_version، source_revision، as_of، score nullable smallint، data_coverage numeric، calculation_status، computed_at | 0..100 أو NULL لغير الكافي؛ UNIQUE(home_id,version,source_revision,as_of)؛ server writes فقط |
| health_score_components / 5 | home_id، snapshot_id، component_code، weight، numerator numeric، denominator numeric، score?، missing_count، reason_codes jsonb | UNIQUE(snapshot_id,component_code)؛ immutable؛ لا invoice text أو serial في reasons |
| expenses / 5 | home_id، asset_id?، maintenance_event_id?، amount numeric(19,4)، currency_code، occurred_on، expense_kind، notes? | amount>=0؛ refunds بسجل مستقل ونوع صريح؛ index(home_id,currency_code,occurred_on) |
| alerts / 6c، منفذ للصيانة والضمان فقط | home_id، asset_id، task_id?، warranty_id?، kind، due_on، state open/withdrawn، dedupe_key، source_version | مرجع typed؛ UNIQUE(home_id,dedupe_key)؛ FK مركب داخل المنزل؛ حذف المصدر يحذف سجل التنبيه التابع؛ الاستدعاءات والخطورة ليست منفذة |
| notifications / 6c، منفذ | home_id، recipient_id، alert_id، event_key، channel، schedule_version، threshold_days، generation، scheduled_at، next_attempt_at، state، attempts، lease_token، leased_until، accepted_at?، provider_message_id? | UNIQUE(event_key) مستقل عن تغيير الساعة؛ FK(home_id,alert_id)؛ قراءة ملخص ذاتي عبر RPC؛ accepted قبول مزود وليس وصولًا؛ uncertain لا تعاد تلقائيًا |
| notification_preferences / 6b، منفذ | user_id PK، timezone، enabled، quiet_start time، quiet_end time، detail_level، warranty_thresholds int[]، revision | قراءة ذاتية وكتابة RPC بمراجعة؛ default 90/30/7؛ حد 8 قيم فريدة بين 0 و365؛ timezone validated؛ detail_level=generic فقط |
| device_tokens / 6e، منفذ في private | id، user_id، installation_id، session_id، platform، encrypted_token jsonb، token_hash، last_seen_at، revoked_at? | installation_id فريد؛ hash فريد للتسجيل النشط؛ AES-GCM بمفتاح خارجي؛ metadata ذاتية عبر RPC؛ sign-out يمسح ciphertext؛ حد 20 سجلًا للحساب |

## المعاينة والطوارئ والتصدير

| الجدول / مرحلة | الحقول | قيود وسلوك |
| --- | --- | --- |
| inspection_reports / 7 | home_id، kind move_in/move_out/periodic، creator_id، state draft/uploading/finalized، expected_media_count، server_finalized_at?، compared_report_id?، electricity_reading numeric?، water_reading numeric?، keys_count int?، remotes_count int? | readings/counts>=0، الوحدات صريحة؛ المقارنة نفس المنزل؛ لا finalized قبل كل hashes؛ finalized immutable |
| inspection_items / 7 | home_id، report_id، room_id، asset_id?، condition good/minor_damage/major_damage/not_inspected، notes? | UNIQUE(home_id,report_id,id) مرجع media؛ FK غرفة وجهاز متوافقان بالمنزل؛ حالة غير مفحوصة ليست good |
| inspection_media / 7 | home_id، report_id، item_id، document_id، client_media_id UUID، device_captured_at?، server_received_at، verified_sha256 | FK(home_id,report_id,item_id) إلى inspection_items؛ UNIQUE(report_id,client_media_id)، UNIQUE(item_id,document_id)؛ تكرار report_id لتحديد idempotency؛ الخادم يقارن hash بالوثيقة |
| emergency_information / 6 | home_id PK، main_breaker_location?، water_shutoff_location?، extinguisher_locations، smoke_alarm_locations، instructions?، insurance_document_id?، updated_by | private؛ offline opt-in واضح؛ لا geo؛ document FK لنفس المنزل |
| emergency_contacts / 6، إضافة | home_id، name، phone، kind، sort_order | إضافة typed لتجنب جهات اتصال داخل JSON غير مقيد؛ لا مزامنة جهات اتصال الهاتف |
| export_jobs / 7c1، منفذ JSON | home_id، report_id، requested_by، generation، selected_scope، format=json، state=ready، payload، expires_at، source_revision، idempotency_key | snapshot ثابت خاص بصاحب الطلب؛ RPC يعيد التحقق عند القراءة؛ صلاحية 24h وحد 20 مهمة/مستخدم/منزل و4 MiB. تنظيف منتهٍ محدود يحتاج مضيفًا دوريًا؛ توليد PDF لاحق |

## المشاركة والأمان والتشغيل والمستقبل

| الجدول / مرحلة | الحقول | قيود / سبب الإضافة |
| --- | --- | --- |
| home_invitations / 2، إضافة | home_id، invited_email protected، token_digest، role، invited_by، expires_at، accepted_at?، revoked_at? | unique digest؛ قبول authenticated بهوية تطابق البريد المتحقق؛ single-use؛ owner-only إنشاء الأدوار |
| revoked_sessions / 2، إضافة | session_id PK، user_id، revoked_at | سحب الجلسة على الخادم لا على الجهاز؛ JWT صالح التوقيع يفقد الوصول فورًا؛ كتابة عبر command واحد فقط |
| ownership_acceptances / 2، إضافة | home_id، user_id، owner_id، revision، expires_at | نقل الملكية لا يكتمل دون قبول الطرف الآخر على نفس revision؛ القبول ينتهي بمدة؛ يُلغى مع سحب العضوية |
| member_resource_scopes / 3–4، إضافة | home_id، member_id، asset_id?، document_id?، permission read | exactly one target؛ SELECT projections فقط للـviewer، ومستندات مختارة للـmember؛ grantor owner/admin؛ الحذف مع العضوية |
| temporary_access_grants / لاحق | home_id، asset_id، token_digest، allowed_fields، expires_at، revoked_at، created_by، reauth_event_id | token 256-bit من CSPRNG، hash فقط؛ 1h/24h؛ بوابة allowlist؛ لا direct table grants |
| temporary_access_documents / لاحق، إضافة | home_id، grant_id، document_id | documents اختارها المستخدم فقط؛ FK composite؛ لا فواتير افتراضيًا |
| support_access_grants / 11 | home_id، support_actor_id، reason، user_consent_at، expires_at، revoked_at، selected_scope | طلب دعم لا يمنح home membership؛ محتوى ممنوع إلا consent صالح ومراجع |
| audit_events / 2 تدريجيًا | actor_id?، home_id?، event_code، resource_type، resource_id?، occurred_at، correlation_id، safe_metadata | private schema، خادم append-only؛ ليس FK cascade إلى المنزل الذي توثق عملية حذفه؛ pseudonymize عند الحذف؛ retention مستقل |
| client_error_reports / 11، إضافة | user_id، received_at، event_code، error_type، error_code، app_version، platform، occurrences | رموز allowlist فقط بلا نص خطأ أو stack أو معرّف جهاز؛ كتابة عبر `report_client_errors` بحد 60/ساعة؛ قراءة عبر ملخص أعداد خادمي فقط؛ حذف بعد 30 يومًا ومع حذف الحساب |
| feature_flags / 3 (أُجّل عن 2: لا مزوّد خارجي ولا نشر بعد) | key PK، enabled، rollout_version، updated_at | خادمي كتابة؛ client يقرأ allowlist فقط؛ kill switch ليس authorization |
| operation_receipts / 2، إضافة | actor_id، operation، resource_id، key، request_hash، result_reference، expires_at | UNIQUE(actor_id,operation,resource_id,key)؛ منع replay؛ لا bodies حساسة محفوظة |
| reauth_challenges / 2، إضافة | actor_id، session_id، operation، resource_id، nonce_digest، issued_at، expires_at، consumed_at | proof server-verified من Auth fresh challenge، single-use؛ client timestamp/JWT iat ليس دليل reauth |
| outbox_jobs / 4، إضافة | home_id?، kind، resource_id، generation، payload_reference، state، lease_until، retry_at، attempt_count، idempotency_key | transactional enqueue، worker leases، bounded retries، DLQ؛ حذف المنزل يلغي jobs |
| deletion_jobs / 2 تصميم ثم 4 ملفات، إضافة | resource_id، resource_kind، generation، manifest encrypted، state، created_at، last_error_code | metadata تبقى حتى إزالة bytes والتأكد؛ minimal tombstone/ledger لمنع resurrection |
| consent_events / 4، إضافة | user_id، purpose، policy_version، granted، occurred_at | append-only minimal؛ consent قابل للسحب؛ لا تفرض consent للتشغيل كله |
| recall_sources / 10 | id، authority، country، base_url، status، last_attempt_at، last_success_at، parser_version | قراءة عبر projection آمن؛ ingestion خادمي فقط؛ URL allowlist مُراجع |
| recall_notices / 10 | source_id، source_notice_id، source_url، retrieved_at، brand، model_patterns، serial_rule?، countries، notice_date، status active/withdrawn، evidence_checksum? | UNIQUE(source_id,source_notice_id)؛ official evidence وparser_version؛ withdrawal لا يحذف التاريخ |
| recall_matches / 10 | home_id، asset_id، notice_id، status possible_match/confirmed_match/not_match/needs_review، evidence_reasons، matched_at، parser_version | UNIQUE(asset_id,notice_id,parser_version)؛ private؛ source unavailable محفوظ منفصل في source، وليس not_match |
| currency_codes / 2، إضافة | code char(3) PK، minor_units smallint، enabled | ينشأ قبل homes currency FK؛ مرجع عملات مُراجع؛ SAR seed، إضافة عملة لا تغير نوع DB |

## سلطة الكتابة ومصفوفة RLS

[AUTHORIZATION](docs/AUTHORIZATION.md) يحدد كل فئة. الجداول التشغيلية في private schema غير exposed وتظل RLS enabled إذا عرضت يومًا. catalog لا يحتوي بيانات منزل؛ أي projection global لا ينضم إلى assets أو identifiers. views تتطلب security_invoker حيث يدعمه إصدار PostgreSQL المختار، أو RPC ضيق مراجع؛ لا definer view مفتوح. [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security).

## الحذف والملكية

1. DeleteHome يتحقق owner وجلسة حية وreauth، يقفل homes ثم يغير lifecycle ويزيد deletion_generation ويكتب audit/job/manifest في transaction واحدة.
2. كل intake/worker يرفض generation قديمًا. تلغى exports/notifications/leases والـgrants؛ لا إنشاء upload جديد.
3. purge worker يحذف quarantine/ready/derivatives/exports عبر Storage API، لا حذف storage.objects SQL فقط. يتحقق من absence ويعيد sweep بعد انتهاء كل upload capability قديمة. retry idempotent عند timeout.
4. عند صفر ملفات وحجوزات جارية، purge DB children ثم home. ledger مستقل محدود المدة يمنع retries/restore من إعادة المنزل. failure يبقى deleting ولا يُقال «اكتمل الحذف».
5. حذف الحساب: suspend profile + revoke sessions أولًا، ثم لكل منزل يملكه transfer مقبول من المالك الجديد أو DeleteHome صريح. لا cascade يحذف بيوت مشتركة دون رحلة واضحة؛ تبقى العضويات الأخرى تُسحب ثم Auth deletion أخيرًا. التقارير المشتركة تنزع نسبة الهوية وفق policy المراجعة، ولا تعاد إتاحتها للحساب المحذوف.

TransferOwner يقفل المنزل؛ reauth للمالك الحالي وقبول بهوية موثقة من المالك الجديد، ثم تحديث owner_id وإزالة عضوية المستقبل OWNER وإضافة السابق ADMIN فقط إن اختار البقاء، وإلا لا وصول. منع مالك بلا profile active. لا حساب دعم يقرر المالك البديل تلقائيًا. قبل النقل تعرض قائمة النطاق وتوضح أن المالك الجديد سيستطيع الوصول إلى محتوى المنزل المتبقي بما فيه الوثائق؛ إزالة الفواتير الشخصية قرار صريح وسير حذف مستقل قبل إتمام نقل بيع المنزل. لبيع العقار دون هذا الوصول استخدم تقريرًا مختارًا/منقحًا؛ لا ندعي أن تغيير owner_id ينقح المستندات تلقائيًا.

## ترحيل البيانات

كل تغيير يضيف migration مستقلة برقم timestamp، وصلاحيات واختبارات معها. لا migrations تنفيذية في PHASE 1. Expand يضيف nullable/default آمن؛ migrate batches مع checkpoints وقياس locks؛ contract بعد نافذة دعم العميل السابق واختبار staging ونسخة قابلة للاستعادة. لا uniqueness عالمي لـserial لاحقًا ولا إعادة حساب صامت للقواعد.
