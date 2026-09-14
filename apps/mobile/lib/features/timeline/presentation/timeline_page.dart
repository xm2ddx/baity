import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/ledger.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/ledger_text.dart';
import '../../expenses/domain/expense.dart';
import '../../expenses/presentation/expense_labels.dart';
import '../domain/timeline.dart';
import 'timeline_controller.dart';

/// «سجل البيت»: what happened, newest first, grouped by month.
class TimelinePage extends StatefulWidget {
  const TimelinePage({required this.scope, this.embedded = false, super.key});

  final HomeScope scope;

  /// Shown as a tab of the home: no back arrow, which would close the home.
  final bool embedded;

  @override
  State<TimelinePage> createState() => _TimelinePageState();
}

class _TimelinePageState extends State<TimelinePage> {
  late final TimelineController _controller = TimelineController(
    repository: widget.scope.timeline!,
    home: widget.scope.home,
  );

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: !widget.embedded,
      title: const Text(LedgerText.timelineTitle),
    ),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        final children = <Widget>[
          const SectionIntro(
            title: LedgerText.timelineTitle,
            description: LedgerText.timelineIntro,
            icon: Icons.history,
          ),
          if (_controller.error != null) ...[
            AppMessage(text: _controller.error!, onRetry: _controller.load),
            const SizedBox(height: 16),
          ],
          if (_controller.loaded && _controller.events.isEmpty)
            const AppEmptyState(
              icon: Icons.history,
              title: LedgerText.timelineEmptyTitle,
              body: LedgerText.timelineEmptyBody,
            ),
          ..._entries(),
          if (_controller.hasMore)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton(
                key: const Key('timeline-older'),
                onPressed: _controller.busy ? null : _controller.loadOlder,
                child: const Text(LedgerText.loadOlder),
              ),
            ),
        ];
        return RefreshIndicator(
          onRefresh: _controller.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: pagePadding(context, bottom: 32),
            children: children,
          ),
        );
      },
    ),
  );

  Iterable<Widget> _entries() sync* {
    final events = _controller.events;
    String? month;
    for (var i = 0; i < events.length; i++) {
      final event = events[i];
      final label = '${arabicMonth(event.occurredOn)} ${event.occurredOn.year}';
      if (label != month) {
        month = label;
        yield Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Text(
            label,
            style: const TextStyle(
              color: BaytiColors.muted,
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
            ),
          ),
        );
      }
      final next = i + 1 < events.length ? events[i + 1] : null;
      final lastInMonth =
          next == null ||
          next.occurredOn.month != event.occurredOn.month ||
          next.occurredOn.year != event.occurredOn.year;
      yield TimelineEntry(
        key: Key('timeline-${event.sourceId}'),
        when: ledgerDate(event.occurredOn),
        title: timelineTitle(event),
        detail: event.assetName,
        amount: event.money?.display,
        color: switch (event.kind) {
          TimelineKind.maintenance => BaytiColors.teal,
          TimelineKind.expense => BaytiColors.orange,
          TimelineKind.inspection => BaytiColors.blue,
          TimelineKind.unknown => BaytiColors.muted,
        },
        last: lastInMonth,
      );
    }
  }
}

String timelineTitle(TimelineEvent event) => switch (event.kind) {
  TimelineKind.maintenance => switch (event.subkind) {
    'completed' =>
      event.title == null
          ? LedgerText.maintenanceCompleted
          : '${LedgerText.maintenanceCompleted}: ${event.title}',
    'skipped' =>
      event.title == null
          ? LedgerText.maintenanceSkipped
          : '${LedgerText.maintenanceSkipped}: ${event.title}',
    'repair' => LedgerText.repair,
    'replacement' => LedgerText.replacement,
    'note' => LedgerText.note,
    _ => LedgerText.event,
  },
  TimelineKind.expense =>
    '${LedgerText.expense}: '
        '${expenseKindLabel(ExpenseKind.fromCode(event.subkind))}',
  TimelineKind.inspection => switch (event.subkind) {
    'move_in' => LedgerText.inspectionMoveIn,
    'move_out' => LedgerText.inspectionMoveOut,
    'periodic' => LedgerText.inspectionPeriodic,
    _ => LedgerText.event,
  },
  TimelineKind.unknown => LedgerText.event,
};
