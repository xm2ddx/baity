# Security baseline

الحالة: متطلبات تصميم غير مثبتة بتنفيذ بعد. baseline: [OWASP MASVS](https://mas.owasp.org/MASVS/)، [MASTG](https://mas.owasp.org/MASTG/)، [MASWE](https://mas.owasp.org/MASWE/). نربط فئاتها باختبارات ولا ندعي شهادة امتثال. Threat IDs في [THREAT_MODEL](THREAT_MODEL.md).

| baseline | الضابط المخطط | الإثبات المطلوب |
| --- | --- | --- |
| STORAGE / CRYPTO | session/cache/media مشفرة؛ مفاتيح منصة؛ منع OS backup الحساس | تفتيش filesystem/backup على Android/iOS؛ key loss وlogout |
| AUTH | RLS + grants + live membership + reauth | tests cross-home وcolumn escalation وsession revocation |
| NETWORK | TLS، validation افتراضي بلا trust-all، timeouts | proxy/invalid cert واختبار absence للبيانات في logs |
| PLATFORM | PKCE/nonce، callback allowlist، app links مُثبتة، no arbitrary redirects | deep link malformed/replay/other session |
| CODE / RESILIENCE | pinned dependencies، SBOM، scanners، production debug off | release artifact scan وdependency review |
| PRIVACY | minimal collection وprivate content وconsent | data inventory إلى network captures/store disclosures |

## الأسرار والجلسات

publishable key ليس credential إدارية؛ service_role/secret key لا يدخل bundle أو client logs أو remote config. secrets عبر secret manager خاص بالبيئة، صلاحيات قصيرة/محدودة حيث يدعم المزود. لا نسخ production data للمطور. SDK session persistence يجب أن يستخدم secure adapter؛ default التخزين لا يُفترض آمنًا. [supabase_flutter](https://pub.dev/packages/supabase_flutter) يوثق default shared preferences وخيار تخصيصه.

Auth OTP responses لا تكشف وجود الحساب؛ quotas حسب IP/identity/device بصورة تراعي الخصوصية، resend cooldown، provider rate limits/bot controls حسب التقييم. لا OTP في analytics. account recovery عبر provider مع تحقق، لا إعادة تعيين ملكية عبر موظف دعم.

## الملفات غير الموثوقة

قيم ابتدائية مقترحة لا مزايا مُنفذة: MIME allowlist JPEG/PNG/PDF، حجم الصورة ≤15 MiB، ≤24 megapixels وأي ضلع ≤12,000px، PDF ≤20 MiB و100 صفحة، parser memory ≤256 MiB وCPU timeout 5s وwall 20s في worker مستقل. حدود ingress تفحص قبل full allocation؛ الحجم والتواقيع والأبعاد بعد decode محدود. HEIC يُضاف بعد اختبار decoder أو تحويل موثوق على الجهاز، ولا يغيّر الأصل المحفوظ اختيارًا.

1. upload intent authenticated، quota reservation ذرية، random server key، no filename path traversal، capability تنتهي خلال 5 دقائق مقترحة ومقيدة بهذا الملف/الحجم.
2. bytes في quarantine private. MIME المدعى لا يكفي؛ magic bytes + decode validation + PDF page/object/embedded payload limits. رفض encrypted PDF/untrusted embedded scripts/attachments في MVP. ضغط zip/HTML/SVG ليس مقبولًا.
3. scan معزول بلا network egress، non-root، read-only runtime، مساحة مؤقتة مشفرة محدودة، scanner definitions timestamp. فشل scan/timeout = pending أو rejected، وليس clean.
4. server hash streaming للأصل، ثم derivative من decoder مع إزالة GPS/EXIF الحساسة. hash مشتق مستقل؛ لا يستبدل hash الأصل.
5. mark ready فقط بعد confirmations، وتقديم preview خامد sandboxed. لا render untrusted HTML ولا جلب remote resources من PDF.
6. broker authorization في كل download/range، response no-store وcontent disposition مناسب؛ signed link داخلي قصير 60s عند الحاجة ولا يُسجل. export ticket يتطلب جلسة. bytes سبق تسليمها لا يمكن استرجاعها.

هذه الحدود تختبر بملفات corrupt/polyglot/decompression bombs/oversize/path tricks. worker لا يحمل service_role عامًا إن أمكن تزويده job-specific capability؛ عند الحاجة إلى bypass محدود يفحص home/generation ويعزل worker account وتراقب صلاحياته. Parser isolation ليس ضمانًا ضد كل CVE.

## الذكاء الاصطناعي والمصادر

كل invoice/manual/OCR text untrusted. output schema مغلق ومحدود، raw content داخل data envelope، no tools ولا secrets في model context، deny links/commands generated as execution. مجرد system prompt لا يكفي؛ output validation، source provenance، user confirmation، network/tool isolation واختبارات adversarial. OCR لا يكتب serial/ضمان، لا fallback متعدد vendors تلقائيًا.

diagnostics يتوقف عند رائحة غاز/دخان/شرر/صدمة كهربائية/مخاطر high voltage؛ رسالة إيقاف استخدام واستعانة بجهة مؤهلة أو طوارئ وفق السياق. لا خطوات فتح دوائر/غاز/refrigerant/interlocks، ولا قرار سببية ضرر في صور الإيجار. الاستدعاءات لا تُؤكد دون match موثق. kill switches خادمية fail closed للقدرات عالية المخاطر.

## سياسة النتائج الأمنية

Critical/High في auth أو فقد البيانات توقف المرحلة المتأثرة. fix ثم regression ثم إعادة الاختبارات المطلوبة. لا إغلاق finding بـ«لا يتوقع أن يستعمله المستخدم». مراقبة التشغيل لا تبيح إدراج المحتوى الحساس. private audit append-only للـapp roles، أرشفة خارج قاعدة التشغيل بمفتاح مستقل حسب retention؛ DB superuser لا يمكن اعتباره ممنوع العبث مطلقًا.
