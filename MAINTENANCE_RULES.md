# Maintenance rules — schedule-v1

> الحالة: **منفذ ومختبر** في المرحلة 5a (migrations 0012–0014). حساب المواعيد في `private.schedule_occurrence`، والتنبيهات المذكورة أدناه تخص المرحلة 6 ولم تُنفذ بعد.

ثلاثة origins ثابتة في wire contract: MANUFACTURER_RECOMMENDED، USER_DEFINED، SYSTEM_SUGGESTED. الأولى تتطلب evidence source مطابقًا للـmodel وشروط المصدر، مع retrieved_at وversion المتاحين. USER_DEFINED اختيار المستخدم؛ SYSTEM_SUGGESTED يظهر «اقتراح عام» ولا يرقى تلقائيًا إلى توصية شركة. لا default interval باسم شركة بلا دليل.

## جدولة

rule version `schedule-v1`. MVP supports once/date، every N days، every N calendar months من anchor_date. N موجب. في الأشهر القصيرة: اليوم min(anchor day,last day of target month)، ونحسب كل occurrence من anchor الأصلي، لا من نتيجة الشهر السابق؛ 31 يناير → 28/29 فبراير → 31 مارس. التخزين due_on date، والتنبيه يُحوّل إلى scheduled_at باستخدام IANA timezone المنزل وتفضيل المستخدم.

completion لا يغير recurrence anchor في v1؛ إعادة ضبطه قرار مستخدم صريح ينسخ plan version ويترك التاريخ. skip يطلب سببًا ولا يعتبر completed، ويظهر في health maintenance ratio. replaced asset يوقف plans وينهي tasks open بحالة cancelled reason asset_replaced، دون نقل warranty أو التاريخ للبديل تلقائيًا.

occurrence_key = plan_id + schedule_version + ordinal، UNIQUE يمنع التكرار في job retry. إكمال task ذري؛ event وtask status وoutbox/revision في transaction واحدة. worker يتحقق live home/asset/plan عند الإرسال فلا تنبيه بعد إكمال المهمة. لا job دائم في ذاكرة Edge.

## الأولويات والتنبيهات

عاجل: critical alert مفتوح أو task متأخر؛ قريب: due خلال 30 يومًا بما فيها warranty threshold؛ لاحق ما عدا ذلك. safety critical يصعد بلا تعليمات DIY خطرة. default warranty thresholds 90/30/7 days قابلة للتعديل؛ تاريخ مجهول لا يولد end reminder، lifetime لا يولد expiry وهميًا.

notification dedupe: recipient + source event + canonical occurrence/threshold + schedule_version. إذا أضيف ضمان داخل عدة thresholds تُرسل أقرب رسالة ملخصة بدل إرسال الماضي كله. inbox واحد ومجموعة push يومية افتراضية عند وجود جديد. quiet hours مبدئيًا 22:00–08:00 حسب recipient timezone؛ لا تجاوز emergency صامت لهذه الساعات في MVP. DST gap ينتقل لأول وقت صالح وfold يختار occurrence واحدة؛ تُختبر رغم أن Riyadh لا تستخدم DST.

انقطاع push: inbox محفوظ، retry exponential مع jitter ≤5 محاولات خلال 24h ثم DLQ؛ delivery receipt لا يثبت أن المستخدم قرأ. يُعاد فحص entitlement/source state قبل send؛ تفاصيل الشاشة بعد Auth. lock screen: «لديك تنبيه في بيتي» لا موقع غرفة أو اسم أو مبلغ. stale push بعد completion يفتح الحالة الحالية ولا يعيد فتح المهمة.

اختبارات PHASE 5/6: leap year/month-end، bad device clock، timezone change، concurrent complete، skipped، disabled plan، deleted home، alert withdrawal، duplicate jobs، quiet hours عابرة منتصف الليل. المدد والسياسات هنا مقترحة للاختبار وليست claim عن أداء provider.
