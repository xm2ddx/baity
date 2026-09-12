# Architecture Decision Records

| ADR | القرار | الحالة |
| --- | --- | --- |
| [0001](0001-platform-and-boundaries.md) | Flutter + Supabase + فصل features | accepted for design |
| [0002](0002-authorization-and-private-content.md) | home boundary، صلاحيات بالبيانات الحالية، محتوى خاص | accepted for design |
| [0003](0003-offline-and-durable-jobs.md) | طابور مشفر، jobs durable، حذف مرحلي | accepted for design |
| [0004](0004-evidence-and-versioned-rules.md) | provenance وحساب deterministic وAI اختياري | accepted for design |
| [0005](0005-reauthentication-verifier.md) | إثبات هوية طازج للحذف/النقل يصدّقه الخادم وحده | accepted؛ منفذ في PHASE 2، غير منشور |

accepted for design لا يعني implemented/validated. تعديل قرار يضيف ADR جديدًا يذكر السبب والتأثير وترحيل البيانات؛ لا يُمحى القرار التاريخي. hosting region، retention النهائية، toolchain pins والحزم والمزودون قرارات مؤجلة في [Discovery](../docs/DISCOVERY.md).
