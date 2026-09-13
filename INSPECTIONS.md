# Inspection and rental evidence

PHASE 7: move-in/move-out/periodic. rental comparison المتقدمة لاحقة. الغرفة → صور وملاحظات → condition good/minor_damage/major_damage/not_inspected. optional asset، meter readings ووحداتها، keys/remotes counts، existing damage. start draft يحدد snapshot الغرف، والجديدة لاحقًا تضاف صراحة حتى لا يختفي عنصر من checklist.

## الأصل والزمن

عند اختيار حفظ original: bytes خاصة مع SHA-256 يحسبه الخادم بعد upload؛ display derivative تُنزع منها metadata الحساسة ويحسب hash مستقل. device_capture_time غير موثوق؛ server_received_at يثبت الاستلام وserver_finalized_at إغلاق التقرير، **ولا يثبت وقت التقاط الصورة أو سبب الضرر**. لا صور GPS مطلوبة؛ EXIF لا يُستخدم لإسناد قانوني.

عند عدم حفظ الأصل: يوضح التقرير أن الدليل المحفوظ هو الملف المرفوع بعد التحويل، لا يكتب original hash لنسخة مختلفة. كل media تربط creator/item/room/asset إن وجد، checksum، bytes ومصدر الوقت. لا يكتفى بقبول hash أرسله العميل.

## حالة التقرير

draft → uploading → finalized. scan/hash mismatch تظل failed media/report not finalized؛ progress يعرض «تم تأكيد 67 من 100». finalization transaction يقفل report ويقارن expected_media_count وكل ready references وhome active. بعد الإقفال notes/media immutable؛ correction report جديد يشير إلى الأصل بدل تعديل الدليل بلا أثر. حذف report صريح يطبق document reference counting وسير purge، ولا يحذف ملفًا ما زال مطلوبًا لرابط آخر إلا بعد اختيار المستخدم.

## التقرير والتصدير

JSON عبر export job منفذ في [7c1](docs/PHASE_7C1_REVIEW.md)، بعبارة **«تقرير توثيقي من التطبيق»** واسم المنزل وتوقيت الخادم والحالات والاختيارات وسجل البصمات الاختياري، دون هوية المنشئ أو ملفات الصور. تنزيله معاد التحقق وحفظه عبر Android. توليد PDF Arabic/RTL مع خط embedded مرخص وrender/test لم ينفذ بعد؛ مكتبة pdfrx الحالية لعرض PDF وليست توليد تقارير. JSON versioned يحتفظ بالمراجع والمصادر والوقت دون أسرار أو signed URLs.

preview selection يبين ما سيشمله التقرير ويستبعد invoice/contact افتراضيًا. redacted export نسخة جديدة ولا يغير original. download short-lived authenticated ticket، no permanent email URL. compare يعرض before/after من منزل واحد مع تواريخ الاستلام والحالات؛ visual differences لاحقًا احتمالية لا إسناد مسؤولية للمستأجر.

## الإثبات المطلوب

offline hundred-photo scenario في [OFFLINE](docs/OFFLINE.md)، hash mismatch، ملف مكرر، حذف خلال الرفع، fully-synced false قبل confirmation، missing room، correction trail، export interruption، revoked requestor وقت تنزيل export، PDF clipping/RTL/large text، memory measurement. لا حالة success على PDF فارغ أو source unavailable.
