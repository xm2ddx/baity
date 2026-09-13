import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../core/failure.dart';
import '../domain/notification_preferences.dart';
import '../domain/push_registration.dart';

class NotificationSettingsPage extends StatefulWidget {
  const NotificationSettingsPage({required this.scope, super.key});
  final HomeScope scope;
  @override
  State<NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> {
  final _form = GlobalKey<FormState>();
  final _thresholds = TextEditingController();
  NotificationPreferences? _saved;
  bool _enabled = true, _busy = false;
  String _zone = 'Asia/Riyadh', _start = '22:00', _end = '08:00';
  String? _error, _notice;
  List<ReminderPreview>? _preview;
  Map<String, int>? _status;
  List<NotificationDevice>? _devices;
  final _outcome = GlobalKey();
  static const _statusLabels = {
    'queued': 'بانتظار المحاولة',
    'leased': 'قيد التجهيز',
    'sending': 'جارٍ الإرسال',
    'accepted': 'قبلتها خدمة الإشعارات',
    'failed': 'تعذّر إرسالها',
    'cancelled': 'أُلغيت',
    'uncertain': 'نتيجة الإرسال غير مؤكدة',
  };
  static const _zones = {
    'Asia/Riyadh': 'الرياض',
    'Asia/Dubai': 'دبي',
    'Africa/Cairo': 'القاهرة',
    'Europe/London': 'لندن',
    'America/New_York': 'نيويورك',
    'Etc/UTC': 'التوقيت العالمي',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _thresholds.dispose();
    super.dispose();
  }

  void _apply(NotificationPreferences value) {
    _saved = value;
    _enabled = value.enabled;
    _zone = value.timezone;
    _start = value.quietStart;
    _end = value.quietEnd;
    _thresholds.text = value.thresholds.join(', ');
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
      _preview = null;
      _status = null;
      _devices = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) _error = failureMessage(error);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_error != null ||
            _notice != null ||
            _devices != null ||
            _status != null ||
            _preview != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final target = _outcome.currentContext;
            if (target != null && target.mounted) {
              Scrollable.ensureVisible(
                target,
                alignment: 0.2,
                duration: const Duration(milliseconds: 200),
              );
            }
          });
        }
      }
    }
  }

  Future<void> _load() => _run(() async {
    final result = await widget.scope.notificationPreferences.read();
    if (mounted) _apply(result);
  });
  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false) || _saved == null) return;
    await _run(() async {
      final value = await widget.scope.notificationPreferences.save(
        NotificationPreferences(
          timezone: _zone,
          enabled: _enabled,
          quietStart: _start,
          quietEnd: _end,
          thresholds: parseReminderThresholds(_thresholds.text)!,
          revision: _saved!.revision,
        ),
      );
      if (mounted) {
        _apply(value);
        _notice = 'حُفظت تفضيلات التذكير.';
      }
    });
  }

  Future<void> _showPreview() => _run(() async {
    final result = await widget.scope.notificationPreferences.preview(
      widget.scope.home.id,
    );
    if (mounted) _preview = result;
  });
  Future<void> _showStatus() => _run(() async {
    final result = await widget.scope.notificationPreferences.status(
      widget.scope.home.id,
    );
    if (mounted) _status = result;
  });

  /// The system permission prompt appears only here, after the user asks.
  Future<void> _enablePush() => _run(() async {
    final result = await widget.scope.pushRegistration!.enable();
    if (mounted) {
      _notice = switch (result) {
        PushEnableResult.enabled => 'سُجّل هذا الجهاز للتنبيهات. إرسال التذكيرات من الخادم لم يُشغَّل بعد، فلن تصل إشعارات الآن.',
        PushEnableResult.permissionDenied => 'لم يُسمح بالإشعارات على هذا الجهاز. اسمح بها من إعدادات الجوال ثم أعد المحاولة.',
      };
    }
  });
  Future<void> _showDevices() => _run(() async {
    final result = await widget.scope.notificationPreferences.devices();
    if (mounted) _devices = result;
  });
  Future<void> _revokeDevice(String id) => _run(() async {
    if (!await widget.scope.notificationPreferences.revokeDevice(id)) {
      throw const AppFailure(FailureCode.denied);
    }
    final result = await widget.scope.notificationPreferences.devices();
    if (mounted) {
      _devices = result;
      _notice = 'أُوقفت تنبيهات الجهاز. يحتاج تسجيل دخول جديدًا لتفعيله.';
    }
  });

  /// Only a new sign-in on that device turns its alerts back on, so nothing is
  /// stopped on a single tap.
  Future<void> _confirmRevoke(String id) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('إيقاف تنبيهات هذا الجهاز؟'),
            content: const Text(
              'لن تصل إليه تذكيرات بعد الآن، ولا تعود إلا بتسجيل دخول جديد على الجهاز نفسه.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                key: const Key('confirm-revoke-device'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('إيقاف'),
              ),
            ],
          ),
        ) ??
        false;
    if (confirmed && mounted) await _revokeDevice(id);
  }

  Future<void> _pick(bool start) async {
    final parts = (start ? _start : _end).split(':');
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.parse(parts[0]),
        minute: int.parse(parts[1]),
      ),
    );
    if (selected == null || !mounted) return;
    final text =
        '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (start) {
        _start = text;
      } else {
        _end = text;
      }
      _preview = null;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إعدادات التذكير')),
    body: _saved == null && _busy
        ? const AppBusy()
        : ListView(
            padding: pagePadding(context),
            children: [
              const SectionIntro(
                title: 'إعدادات التذكير',
                description:
                    'أوقات الهدوء وأيام التذكير وأجهزة التنبيه، لكل منازلك.',
                icon: Icons.notifications_active_outlined,
              ),
              const Text(
                'هذه تفضيلات حسابك لجميع المنازل. يمكنك تسجيل هذا الجهاز للتنبيهات، لكن إرسال التذكيرات من الخادم لم يُشغَّل بعد؛ يمكنك حفظ الإعدادات ومعاينة المواعيد.',
              ),
              const SizedBox(height: 16),
              if (_saved != null)
                AbsorbPointer(
                  absorbing: _busy,
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SwitchListTile(
                          title: const Text('التذكيرات في الجدول'),
                          value: _enabled,
                          onChanged: (value) => setState(() {
                            _enabled = value;
                            _preview = null;
                          }),
                        ),
                        DropdownButtonFormField<String>(
                          key: ValueKey('zone-$_zone'),
                          initialValue: _zone,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'منطقتك الزمنية',
                          ),
                          items:
                              {
                                    ..._zones,
                                    if (!_zones.containsKey(_zone))
                                      _zone: _zone,
                                  }.entries
                                  .map(
                                    (entry) => DropdownMenuItem(
                                      value: entry.key,
                                      child: Text(entry.value),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (value) => setState(() {
                            _zone = value!;
                            _preview = null;
                          }),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'أوقات الهدوء: تساوي البداية والنهاية يلغي فترة الهدوء.',
                        ),
                        OutlinedButton(
                          onPressed: () => _pick(true),
                          child: Text('بداية الهدوء: $_start'),
                        ),
                        OutlinedButton(
                          onPressed: () => _pick(false),
                          child: Text('نهاية الهدوء: $_end'),
                        ),
                        TextFormField(
                          key: const Key('reminder-thresholds'),
                          controller: _thresholds,
                          decoration: const InputDecoration(
                            labelText: 'التذكير قبل انتهاء الضمان بالأيام',
                            helperText: 'حتى ٨ قيم بين ٠ و٣٦٥، مفصولة بفاصلة. اتركها فارغة لإلغاء تذكيرات الضمان.',
                            helperMaxLines: 4,
                          ),
                          onChanged: (_) => setState(() => _preview = null),
                          validator: (value) =>
                              parseReminderThresholds(value ?? '') == null
                              ? 'أدخل أيامًا صحيحة دون تكرار.'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _busy ? null : _save,
                          child: const Text('حفظ الإعدادات'),
                        ),
                        OutlinedButton(
                          onPressed: _busy ? null : _showPreview,
                          child: const Text('معاينة بالإعدادات المحفوظة'),
                        ),
                        OutlinedButton(
                          onPressed: _busy ? null : _showStatus,
                          child: const Text('حالة التذكيرات'),
                        ),
                        if (widget.scope.pushRegistration != null)
                          OutlinedButton(
                            key: const Key('push-enable'),
                            onPressed: _busy ? null : _enablePush,
                            child: const Text('تفعيل التنبيهات على هذا الجهاز'),
                          )
                        else
                          const Text(
                            'تنبيهات الهاتف غير مهيأة في هذه النسخة من التطبيق.',
                            key: Key('push-unavailable'),
                          ),
                        OutlinedButton(
                          onPressed: _busy ? null : _showDevices,
                          child: const Text('أجهزة التنبيهات'),
                        ),
                        const Text(
                          'المعاينة لهذا المنزل، خلال السنة القادمة، وأول ٥٠٠ موعد فقط. لا تعني أن إشعارًا قد أُرسل.',
                        ),
                      ],
                    ),
                  ),
                ),
              if (_busy) const LinearProgressIndicator(),
              // Outcomes sit under the buttons that caused them. Rendered at the
              // top of the list they appeared above where the user had scrolled,
              // so a save looked like it did nothing.
              SizedBox(key: _outcome, height: 0),
              if (_error != null) ...[
                AppMessage(
                  text: _error!,
                  onRetry: _saved == null ? _load : null,
                ),
                if (_saved != null)
                  TextButton(
                    onPressed: _busy ? null : _load,
                    child: const Text(
                      'إعادة تحميل المحفوظ وإلغاء تعديلات النموذج',
                    ),
                  ),
              ],
              if (_notice != null)
                Text(_notice!, key: const Key('preferences-saved')),
              if (_devices != null) ...[
                if (_devices!.isEmpty)
                  const Text('لا توجد أجهزة مسجلة للتنبيهات بعد.'),
                for (final device in _devices!)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(switch (device.platform) {
                            'ios' => 'جهاز iPhone أو iPad',
                            'android' => 'جهاز Android',
                            _ => 'جهاز',
                          }),
                          Text(
                            'آخر تسجيل: ${MaterialLocalizations.of(context).formatMediumDate(device.lastSeen)}',
                          ),
                          if (device.active)
                            OutlinedButton(
                              key: ValueKey('revoke-device-${device.id}'),
                              onPressed: _busy
                                  ? null
                                  : () => _confirmRevoke(device.id),
                              child: const Text('إيقاف تنبيهات هذا الجهاز'),
                            )
                          else
                            const Text('التنبيهات متوقفة لهذا الجهاز'),
                        ],
                      ),
                    ),
                  ),
              ],
              if (_status != null) ...[
                const Text(
                  'قبول خدمة الإشعارات لا يؤكد وصول التذكير إلى الهاتف.',
                ),
                if (_status!.isEmpty)
                  const Text('لا توجد محاولات إرسال مسجلة.'),
                for (final entry in _status!.entries)
                  ListTile(
                    title: Text(_statusLabels[entry.key] ?? 'حالة أخرى'),
                    trailing: Text('${entry.value}'),
                  ),
              ],
              if (_preview != null) ...[
                const SizedBox(height: 16),
                if (_preview!.isEmpty)
                  const Text('لا توجد مواعيد قادمة وفق الإعدادات المحفوظة.'),
                for (final row in _preview!)
                  Card(
                    child: ListTile(
                      title: Text(
                        row.kind == 'warranty'
                            ? 'ضمان: قبل ${row.threshold} يومًا'
                            : 'صيانة: يوم الاستحقاق',
                      ),
                      subtitle: Text(
                        '${row.localTime}\n${row.timezone}',
                        textDirection: TextDirection.ltr,
                      ),
                    ),
                  ),
              ],
            ],
          ),
  );
}
