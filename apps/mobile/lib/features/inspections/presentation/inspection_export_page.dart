import 'package:flutter/material.dart';

import '../../../core/failure.dart';
import '../../../core/operation_id.dart';
import '../domain/inspection.dart';
import '../domain/inspection_export.dart';

class InspectionExportPage extends StatefulWidget {
  const InspectionExportPage({
    required this.homeId,
    required this.report,
    required this.repository,
    required this.saver,
    super.key,
  });
  final String homeId;
  final InspectionReport report;
  final InspectionExportRepository repository;
  final InspectionExportSaver saver;
  @override
  State<InspectionExportPage> createState() => _InspectionExportPageState();
}

class _InspectionExportPageState extends State<InspectionExportPage> {
  late final _selected = widget.report.items.map((i) => i.id).toSet();
  bool _notes = false, _media = false, _busy = false, _agreed = false;
  String _key = newOperationId();
  InspectionExportReceipt? _receipt;
  String? _message;
  void _changed(VoidCallback action) => setState(() {
    action();
    _key = newOperationId();
    _receipt = null;
    _message = null;
    _agreed = false;
  });
  Future<void> _prepare() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final receipt = await widget.repository.request(
        widget.homeId,
        widget.report.id,
        widget.report.revision,
        items: _selected.toList()..sort(),
        notes: _notes,
        media: _media,
        key: _key,
      );
      if (mounted) setState(() => _receipt = receipt);
    } catch (e) {
      if (mounted) setState(() => _message = failureMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final receipt = _receipt;
    if (receipt == null || !_agreed) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final saved = await widget.saver.save(() {
        if (!mounted) throw const AppFailure(FailureCode.unavailable);
        return widget.repository.download(widget.homeId, receipt.id);
      });
      if (mounted) {
        setState(
          () => _message = saved
              ? 'حُفظ ملف JSON في المكان الذي اخترته.'
              : 'أُلغي اختيار مكان الحفظ.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _message =
              'تعذر تأكيد حفظ الملف. تحقق من المجلد الذي اخترته قبل إعادة المحاولة. ${failureMessage(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('تصدير المعاينة — JSON')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'اختر عناصر التقرير المغلق. الملف يتضمن اسم المنزل، وحالات العناصر، وقراءات العدادات وأوقات الخادم. لا يشمل الفواتير أو جهات الاتصال أو هوية صاحب التقرير.',
          ),
          const SizedBox(height: 12),
          for (final item in widget.report.items)
            CheckboxListTile(
              value: _selected.contains(item.id),
              title: Text(
                item.assetName == null
                    ? item.roomName
                    : '${item.roomName} · ${item.assetName}',
              ),
              onChanged: _busy
                  ? null
                  : (value) => _changed(() {
                      if (value == true) {
                        _selected.add(item.id);
                      } else {
                        _selected.remove(item.id);
                      }
                    }),
            ),
          SwitchListTile(
            title: const Text('تضمين الملاحظات المكتوبة'),
            value: _notes,
            onChanged: _busy ? null : (v) => _changed(() => _notes = v),
          ),
          SwitchListTile(
            title: const Text('تضمين سجل الصور وبصماتها'),
            subtitle: const Text(
              'يتضمن أسماء الصور ومعرّفاتها وبصماتها وأوقات استلامها، دون ملفات الصور. لا يُصدّر السجل إذا لم يسمح الخادم بقراءة إحدى الصور المختارة.',
            ),
            value: _media,
            onChanged: _busy ? null : (v) => _changed(() => _media = v),
          ),
          Text(
            'العناصر المختارة: ${_selected.length} من ${widget.report.items.length}',
          ),
          FilledButton(
            onPressed:
                _busy ||
                    _selected.isEmpty ||
                    widget.report.state != InspectionState.finalized
                ? null
                : _prepare,
            child: const Text('تجهيز النسخة المختارة'),
          ),
          if (_receipt != null) ...[
            const SizedBox(height: 12),
            Text(
              'النسخة جاهزة. تنتهي صلاحيتها: ${_receipt!.expiresAt.toLocal()}',
            ),
            const Text(
              'هذه نسخة توثيقية مختارة. الوقت لا يثبت وقت التقاط الصور أو سبب الضرر.',
            ),
            if (widget.saver.supported) ...[
              CheckboxListTile(
                value: _agreed,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _agreed = v ?? false),
                title: const Text(
                  'أوافق على حفظ نسخة خارج التطبيق؛ لن يمكن سحبها بعد حفظها، وقد يكون المكان المختار خدمة سحابية.',
                ),
              ),
              OutlinedButton(
                onPressed: _busy || !_agreed ? null : _save,
                child: const Text('اختيار مكان الحفظ'),
              ),
            ] else
              const Text('حفظ التصدير متاح على Android حاليًا.'),
          ],
          if (_busy) const LinearProgressIndicator(),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_message!),
            ),
        ],
      ),
    ),
  );
}
