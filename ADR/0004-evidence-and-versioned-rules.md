# ADR-0004 — Evidence and versioned rules

Status: accepted for design. Date: 2026-09-12.

Decision: user-confirmed facts منفصلة عن extracted candidates. مصدر الشركة يتطلب source URL وتاريخ استرجاع ونسخة عند توفرها. health score deterministic خادمي؛ قواعد الصيانة وإصدارات recall parser محفوظة. عدم توفر مصدر لا يعني no match. SHA-256 يثبت تطابق bytes، لا وقت الالتقاط ولا صحة الضرر أو سببه.

Alternatives: إرسال المستند للذكاء الاصطناعي ليعطي facts وscore يطمس مصدرها ويتيح hallucination. دفن unavailable في empty list ينتج طمأنة خاطئة. استبدال الأصل بصورة مضغوطة يفقد دليل bytes.

Consequences: UX يحتاج unknown/stale/needs review، وتكلفة الاحتفاظ بالأصل الاختياري. AI/OCR disabled حتى مراجعة processor واختبارات injection/safety؛ ليست dependency لتسجيل جهاز يدويًا. [الصحة](../HEALTH_SCORE.md) و[الاستدعاءات](../RECALLS.md) تعرفان قواعد التفسير.
