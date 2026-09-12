# Recall architecture — disabled until phase 10

لا feed أو API متصلة الآن. `RecallProvider` adapter لا يفترض endpoint غير موثق. البداية manual/admin import من مصدر حكومي/مصنع رسمي مسموح، مع مراجعة المصدر ومطابقة النموذج؛ استيراد لا يفتح صلاحيات محتوى المنزل للمسؤول.

## العقد

```text
fetchNotices(country, cursor) ->
  Available(notices, retrievedAt, sourceId, parserVersion, cursor)
  Unavailable(sourceId, lastSuccessfulAt?, errorCode, retryAfter?)
  Stale(notices, lastSuccessfulAt, lastAttemptAt, parserVersion)
match(assetFacts, notice, country) ->
  possible_match | confirmed_match | not_match | needs_review
```

نتيجة successful search دون match هي NO_MATCH في سياق المصدر والوقت، لا إعلان سلامة عالمي. DATA_SOURCE_UNAVAILABLE لا تتحول إلى [] أو not_match. UI يعرض «آخر تحقق» و«المصدر غير متاح»/«بيانات قديمة». stale threshold مقترح 72h للfeed الدوري، مع source-specific override مُراجع؛ لا يعمم على كل مصدر.

## قواعد التأكيد

confirmed يحتاج official evidence + country صحيح + model مطابق وفق parser مُراجع + serial range إن اشترطه التنبيه ومع توفر serial موثق. brand وحده أو fuzzy model = possible/needs_review. لا parse serial كعدد إذا له حروف/leading zeros؛ range له نوع وقواعد المصدر. unknown country أو missing serial مع شرط range = needs_review. الأصول بلا serial تظل صالحة في التطبيق.

احفظ source_url/retrieved_at/notice date/version/checksum حيث متاح وfields التي طابقت وأسباب النتيجة دون تسريبها إلى telemetry. withdrawn notice يحدّث alert withdrawn ويحافظ التاريخ. URL تغير: احتفظ provenance القديم وأعد التحقق من الرسمي، لا استبدال عشوائي. no global serial search ولا manufacturer request يحمل serial دون غرض/إفصاح صحيح.

## الأمن والتحقق

URL fetch يتبع domain allowlist ومراجعة redirects/IPs ضد SSRF، timeout وحدود حجم، raw payload untrusted. parser versions immutable واختبارات fixtures مصطنعة تشمل ambiguous/withdrawn/leading zero/locale/source outage. إيقاف flag يمنع ingestion/matching الجديد ويظهر التوقف، ولا يمسح known alert مؤكدًا.

قبول المرحلة يتطلب مصدرًا رسميًا متاحًا فعليًا وشروط معالجة موثقة؛ إذا غاب يبقى import interface وتصميمه دون claims تغطية.
