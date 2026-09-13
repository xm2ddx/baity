# Offline and sync contract

تصميم للمرحلة 6/7. **المنفذ حتى الآن: نسخة الطوارئ بدون إنترنت فقط** (مشفّرة، باختيار صريح، بمدة 24 ساعة على ساعة الإقلاع، وتُقفل بعد إعادة التشغيل؛ Android فقط) — [6g](PHASE_6G_REVIEW.md). بقية ما في هذا الملف (الطابور، المزامنة، الصور دون اتصال) غير منفذ. Cache allowlist: أسماء الغرف والأصول وحالتها ومواعيد مهمة، emergency opt-in، metadata أدلة مختارة، inspection in progress. فواتير/عقود/serial للـviewer لا تحفظ محليًا، والفواتير لأي مستخدم ليست offline افتراضيًا. owner/member serial إن احتاجته تجربة الأصل يبقى في مخزن مشفر فقط وباختيار واضح.

## الحفظ المحلي

Keystore/Keychain يحمي مفاتيح encryption؛ قاعدة محلية مشفرة وspool ملفات مشفر، لا base64 اعتباره تشفيرًا ولا مفتاح ثابت في التطبيق. sessions تستخدم secure storage adapter حتى قبل تنفيذ cache. exclude sensitive cache/spool من OS/cloud backup، حماية app switcher/screenshots حيث تدعم المنصة دون وعد منع تصوير الشاشة.

لكل عملية op_id UUID، home_id، actor_id، entity_id، base_revision، payload schema_version، dependency IDs، state pending/sending/acknowledged/conflict/blocked/cancelled، attempt/next_retry وchecksum عند الحاجة. local save يكتب temp encrypted + fsync/atomic rename ثم DB transaction يربط الملف بالعملية؛ recovery reconciles files وqueue. لا يعرض «محفوظ» قبل durable acknowledgment محلي. full disk يوقف الالتقاط مع رسالة ولا يحذف الصور القديمة.

## البروتوكول

1. تحقق Auth/profile/membership قبل دفع queue؛ الترتيب parent قبل child، وبعض uploads بحد concurrency=2 أولي.
2. أرسل op_id + expected_revision. server يعيد authoritative revision وserver time بعد commit فقط. timeout بعد commit يعاد بنفس key، لا نسخة جديدة.
3. network failures تستخدم exponential backoff+jitter (1s إلى 60s) وتستأنف عند connectivity؛ بعد 10 محاولات متتابعة تعرض paused/retry دون حذف.
4. 401 يوقف ويفرد refresh واحدًا؛ 403/revoked/deleting يمنع إعادة الكتابة إلى المنزل. 409 conflict يعرض نسختين للمستخدم ويحتاج resolution command؛ لا silent overwrite.
5. pull cursor خادمي monotonic، مع deleted entity tombstones لفترة 30d مقترحة. عند انتهاء cursor أو تغير permission epoch: full authorized resync؛ purge cache غير المسموح، لا merge يسمح بإحياء المحذوف.

server jobs تقارن deletion_generation ولا تعتمد على وقت الجهاز. cancel صورة يكتب cancellation operation قبل إزالة local bytes، ويمنع finalize حتى لو عاد retry سابق. إذا حذف المستخدم المحلي شيئًا لم يصل إلى الخادم يلغى upload intent من الخادم عند الاتصال وتبقى tombstone حتى نهاية capability.

## فقد الوصول والعمل دون اتصال

سحب العضوية يمنع **الطلبات الخادمية التالية**؛ لا يمكن مسح bytes فورًا من جهاز مفصول. cache أسرة حساس يتطلب lease محلي ≤24h مقترحة منذ آخر تحقق، مع monotonic elapsed ومقاومة rollback للساعة؛ بعد reboot وعدم القدرة على إثبات lease يطلب اتصالًا. emergency offline يشرح للمستخدم عند التفعيل أنه نسخة محلية قديمة يمكن قراءتها على جهازه دون اتصال؛ لا يُسوّق كإبطال فوري.

logout العادي يمسح tokens ويقفل المفاتيح؛ إن كانت هناك صور غير متزامنة يعرض count وخيار إكمال المزامنة أو حذف محلي صريح. لا wipe صامت لصور لم تُرفع. انتهاء session لا يحذف draft؛ يعود نفس المستخدم ويعيد unlock. revoke يزيل نسخة البيانات المحملة عند الاتصال، وتبقى مسودة المستخدم غير المرفوعة معزولة inaccessible للـUI العادي حتى معالجة واضحة لهويته وحذفها؛ لا يُسمح برفعها إلى منزل لم يعد يملكه. مشاركة local export لمسودة بعد revoke تحتاج قرار خصوصية منفصل، غير متاحة تلقائيًا.

## سيناريو 100 صورة

كل صورة لها client_media_id وموقع مشفر وحجم وSHA-256 محلي للمقارنة. progress = server verified count / expected count، مع local pending count واضح. لا fully synced حتى يتحقق الخادم من hashes لكل media وfinalization transaction تقارن العدد وتمنع تغييرات جديدة. duplicate byte files يمكن إعادة استخدام داخل report المصرح فقط؛ لا global hash lookup يكشف ملفات الآخرين.

اختبارات إلزامية: crash في كل خطوة atomic save، إغلاق/reboot، شبكة بطيئة ومتقطعة، 401، 403، نفاد المساحة، حذف أثناء retry، queue upgrade من نسخة أقدم، فقد مفتاح، 100 صورة مع memory ثابتة. encrypted queue migration مع نسخة محلية آمنة قبل تغيير schema. لا تسويق «لا تفقد الصور» قبل تنفيذ هذه الاختبارات؛ key/device loss قبل sync خطر معلن.
