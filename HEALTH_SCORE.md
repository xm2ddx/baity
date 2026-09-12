# Home Health Score — HHS-1

> الحالة: **منفذ ومختبر** في المرحلة 5b (migrations 0015–0016). الحساب في `public.compute_home_health` والقراءة في `public.get_home_health`. مكوّن التنبيهات يحمل سبب `alerting_not_implemented` حتى تُنفَّذ المرحلة 6.

تصميم deterministic خادمي لمرحلة 5، وليس تقييم AI أو شهادة سلامة. version = `HHS-1`؛ version السابق لا يغير تفسيره. حساب الأرقام بأعداد صحيحة/decimal دقيقة على الخادم، مع golden vectors نفسها عند عرض أي تقدير محلي غير authoritative.

## المكونات

| code | الوزن | numerator / denominator / missing |
| --- | --- | --- |
| asset_condition | 25 | لكل أصل active: good=100، fair=60، poor=20، unknown=0؛ sum / active_count؛ unknown ضمن missing |
| maintenance | 25 | 100 × عدد المهام المؤهلة completed في الموعد / كل المهام المؤهلة؛ cancelled مستبعد؛ open overdue وskipped وcompleted late=0 |
| warranty | 15 | 100 × أصول active ذات وضع ضمان موثق كامل / كل active assets؛ unknown=0 |
| safety | 15 | نفس on-time ratio لمهام safety_required ضمن النافذة؛ لا مهام = NULL «لم تضف فحوص سلامة» |
| critical_alerts | 10 | max(0,100 − 25×عدد critical alerts open)؛ قيمة واحدة مقامها 1 عند وجود أصل active |
| documentation | 10 | 100 × أصول active لها وثيقة ready مرتبطة من نوع invoice/manual/warranty / كل active assets |

تعريف مهمة مؤهلة: due_on في نافذة شاملة من as_of−89 يومًا إلى as_of وفق timezone المنزل، **مع إضافة كل open overdue الأقدم من النافذة** حتى لا يختفي الإهمال القديم. completed_on<=due_on نجاح؛ التسجيل المتأخر يراجع performed_on المقدم ولا يُقدم كوقت خادم. safety تدخل المكونين عمدًا لوزنها الأعلى؛ موثق وليس duplication خطأ.

اكتمال الضمان: كل نطاق coverage مُسجل معروف fixed بمصدر/تأكيد وend_date، أو lifetime مؤكد بمصدر وشروط، أو explicit no_warranty بتأكيد المستخدم في assets.warranty_status مع warranty_status_verified_at خادمي. يمكن start_date أن يبقى NULL ويظهر غير معروف. مجرد عدم إضافة ضمان لا يعني no_warranty. وجود جزء unknown يجعل وضع الأصل غير مكتمل. warranty يقيس اكتمال التوثيق وليس استمرار التغطية؛ الضمان المنتهي لا يخفضه إذا موثق، لكنه يولد تنبيهًا منفصلًا. هذه نقطة يجب شرحها في الواجهة.

critical_alerts لا يمثل recall coverage؛ إذا recall provider لم يُفعّل/تعطل، تعرض شارة مستقلة «الاستدعاءات غير متاحة/لم يتم التحقق». لا «منزلك آمن» حتى مع score مرتفع. inactive/replaced assets مستبعدة من denominator لكنها تبقى في التاريخ.

## حساب النتيجة والبيانات الناقصة

قيمة كل مكون = numerator/denominator بين 0 و100 دون تقريب وسيط. denominator=0 يجعل المكون NULL ويستبعد وزنه. score = round_half_up(Σ(weight×component)/Σ(applicable_weights)). اكتمال البيانات data_coverage = Σ(applicable_weights)/100 مع unknown counts ظاهرة؛ هذا **تغطية مكونات الحساب** لا ثقة AI ولا نسبة كل facts المكتملة.

لا score إذا لا أصل active أو applicable_weights<60: status insufficient_data، score=NULL. لا استبدال denominator صفر بـ100. الرقم مع partial coverage يحمل «تقييم جزئي». UX يفصل missing counts، last computed، source revision، والأسباب، ويعرض أمثلة تأثير كل مكون. المستخدم لا يستطيع كتابة snapshot أو component أو score؛ server يحفظ source_revision/as_of/reasons ويكتب audit calculation من دون PII.

## أمثلة مرجعية

| الحالة | المكونات بالترتيب السابق | coverage | المتوقع |
| --- | --- | --- | --- |
| فارغ | NULL كلها | 0% | NULL / insufficient_data |
| بيانات كاملة جيدة | 100,100,100,100,100,100 | 100% | 100 |
| مثال تفسيري | 92,76,94,88,100,80 | 100% | 87 |
| صيانة ضعيفة | 100,0,100,0,100,100 | 100% | 60 |
| الأصل موجود ولا مهام | 100,NULL,100,NULL,100,100 | 60% | 100 / تقييم جزئي؛ لا تأكيد سلامة |
| معظم البيانات مجهولة | 0,NULL,0,NULL,100,0 | 60% | 17 / تقييم جزئي وmissing ظاهر |

ملف [health-score-v1.json](contracts/health-score-v1.json) يحتوي أمثلة arithmetic؛ الفاحص المحلي يثبت اتساق المثال مع الأوزان فقط. اختبار جمع المدخلات من DB/authority/rolling window يضاف في PHASE 5، فلا نصف الفاحص كاختبار ميزة مكتملة.

## التغيير والتلاعب

تحديث أصل/مهمة/ضمان/وثيقة/alert يرفع source_revision ويضع recalculation job؛ daily tick يعالج مرور الزمن ولو لم يكتب المستخدم شيئًا. snapshot متأخرة تعرض stale؛ إعادة نفس input تعطي النتيجة نفسها. client writes إلى score=100 ترفض ولو مر عبر RPC غير مقصود. rules new version behind flag، shadow recalc وفروق على staging، ثم activate version؛ rollback يعود للنسخة السابقة دون مسح snapshots. لا تغيير silent للأوزان أو window أو rounding.
