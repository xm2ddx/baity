# ADR-0002 — Authorization and private content

Status: accepted for design. Date: 2026-09-12.

Decision: المنزل حد العزل؛ الملكية مرجع واحد في homes.owner_id. ADMIN/MEMBER/VIEWER عضويات إضافية، وOWNER دور مشتق من مرجع الملكية. VIEWER لا يقرأ صف asset الأساسي ذي البيانات الحساسة؛ يستخدم projection مصرحًا بنطاق محدد. الوثائق opt-in للأدوار الأقل.

المستندات عبر بوابة محتوى تتحقق في كل طلب من session/membership/grant، وتصل إلى Storage داخليًا. الروابط الموقعة قصيرة المدة عند الحاجة تبقى داخل الخادم؛ الصادر للعميل download ticket مبهم يتطلب جلسة ويُفحص عند الاستخدام. لا نعد بإبطال native signed URL سبق كشفه. RLS على Storage تمنع العميل من minting طريق بديل خارج البوابة.

Alternatives: public URLs مرفوضة؛ دور في JWT وحده قد يتأخر سحبه؛ home-wide VIEWER يخالف selected data. خدمة bypass شاملة أسهل لكنها توسع أثر خطأ واحدة؛ privileged worker ضيق ومراجع مع authorization tests مستقلة.

Consequences: تكلفة bandwidth/latency للبوابة واختبارات range requests؛ streaming خارج Edge عند تجاوز حدوده. يمكن سحب الوصول المستقبلي على الخادم، ولا يمكن استرجاع نسخة سبق تنزيلها أو ضمان سحب فوري من جهاز offline.
