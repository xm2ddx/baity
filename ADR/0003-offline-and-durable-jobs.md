# ADR-0003 — Offline and durable jobs

Status: accepted for design. Date: 2026-09-12.

Decision: قاعدة محلية مشفرة + مفاتيح Keystore/Keychain، write-ahead queue ومعرفات عمليات عشوائية. inspection media محفوظة بصورة ذرية مشفرة قبل إشعار المستخدم بأنها محفوظة. لا فاتورة offline افتراضيًا. outbox خادمي للرفع/الإشعارات/التصدير والحذف.

Alternatives: الذاكرة وحدها تفقد المعاينة عند إغلاق التطبيق؛ cache غير مشفر يكشف تفاصيل المنزل؛ اعتبار background callback ضمانًا لإتمام الوظيفة لا يوفر سجل إعادة محاولة دائمًا.

Consequences: conflicts تحتاج UI للمراجعة؛ key loss لا يستعاد من الخادم للبيانات غير المتزامنة. لا حذف silent للـqueue عند انتهاء الجلسة؛ الاحتفاظ المحلي المقيد أو قرار حذف صريح. حدود سحب offline موثقة في [OFFLINE](../docs/OFFLINE.md). إذا تعذر إثبات تشفير adapter فلا يُطلق offline الحساس.
