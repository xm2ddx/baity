import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/ledger.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../l10n/ledger_text.dart';
import '../../alerts/domain/attention.dart';
import '../../alerts/presentation/attention_page.dart';
import '../../assets/presentation/asset_labels.dart';
import '../../emergency/presentation/emergency_page.dart';
import '../../health/domain/health_score.dart';
import '../../health/presentation/health_page.dart';
import '../../maintenance/presentation/maintenance_tasks_page.dart';
import 'home_dashboard_controller.dart';
import 'home_detail_page.dart';
import 'home_shell_page.dart';

/// «بيتي»: the first tab of a home. Summary tiles, what is coming up as
/// calendar leaves, the appliances as cards, and the invoice shortcut.
class HomeDashboardPage extends StatefulWidget {
  const HomeDashboardPage({
    required this.scope,
    required this.onOpenTab,
    this.today,
    super.key,
  });

  final HomeScope scope;
  final void Function(HomeTab tab) onOpenTab;
  final DateTime Function()? today;

  @override
  State<HomeDashboardPage> createState() => _HomeDashboardPageState();
}

class _HomeDashboardPageState extends State<HomeDashboardPage> {
  late final HomeDashboardController _controller = HomeDashboardController(
    scope: widget.scope,
    today: widget.today,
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

  /// Reloads on return. A screen that answers `true` (the home was deleted or
  /// handed over) closes the whole home, back to the list.
  Future<void> _push(Widget page) async {
    final result = await Navigator.of(context)
        .push<Object?>(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    if (result == true) {
      await Navigator.of(context).maybePop();
      return;
    }
    await _controller.load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (!_controller.loaded) return const AppBusy();
          return RefreshIndicator(
            onRefresh: _controller.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pagePadding(context, bottom: 32),
              children: [
                _header(context),
                const SizedBox(height: 12),
                _summary(),
                if (_controller.readsHousehold) ...[
                  const SizedBox(height: 12),
                  _emergency(),
                  LedgerSectionHeader(
                    title: LedgerText.upcoming,
                    actionLabel: LedgerText.seeAll,
                    actionKey: const Key('dashboard-upcoming-all'),
                    onAction: () => _push(AttentionPage(scope: widget.scope)),
                  ),
                  ..._upcoming(),
                ],
                LedgerSectionHeader(
                  title: LedgerText.assets,
                  actionLabel: _controller.assets.isEmpty
                      ? null
                      : LedgerText.assetsCount(_controller.assets.length),
                  actionKey: const Key('dashboard-assets-all'),
                  onAction: () => widget.onOpenTab(HomeTab.assets),
                ),
                _assets(),
                if (_controller.readsHousehold &&
                    widget.scope.invoiceReading != null) ...[
                  const SizedBox(height: 16),
                  DarkActionCard(
                    key: const Key('dashboard-scan-invoice'),
                    icon: Icons.document_scanner_outlined,
                    title: LedgerText.scanInvoice,
                    subtitle: LedgerText.scanInvoiceHint,
                    onTap: () => widget.onOpenTab(HomeTab.expenses),
                  ),
                ],
                const SizedBox(height: 16),
                Center(
                  child: TextButton.icon(
                    key: const Key('dashboard-all-sections'),
                    onPressed: () => _push(HomeDetailPage(scope: widget.scope)),
                    icon: const Icon(Icons.apps),
                    label: const Text(LedgerText.more),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );

  Widget _header(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: InkWell(
                key: const Key('dashboard-switch-home'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => Navigator.of(context).maybePop(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          widget.scope.home.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: BaytiColors.muted),
                        ),
                      ),
                      const Icon(
                        Icons.expand_more,
                        size: 18,
                        color: BaytiColors.muted,
                        semanticLabel: LedgerText.switchHome,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_controller.readsHousehold)
            IconButton(
              key: const Key('dashboard-attention'),
              tooltip: LedgerText.upcoming,
              icon: const Icon(Icons.notifications_none),
              onPressed: () => _push(AttentionPage(scope: widget.scope)),
            ),
          IconButton(
            key: const Key('dashboard-manage'),
            tooltip: LedgerText.manageHome,
            icon: const Icon(Icons.tune),
            onPressed: () => _push(HomeDetailPage(scope: widget.scope)),
          ),
        ],
      ),
      Semantics(
        header: true,
        child: Text(
          LedgerText.appTitle,
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontSize: 30, fontWeight: FontWeight.w800),
        ),
      ),
    ],
  );

  Widget _summary() {
    final health = _controller.health;
    final score = health != null && health.status.hasScore
        ? health.score
        : null;
    final healthCaption = health == null || !health.status.hasScore
        ? LedgerText.healthUnavailable
        : (health.status == HealthStatus.partial
              ? LedgerText.healthPartial
              : LedgerText.healthFull);
    final tiles = <Widget>[
      SummaryTile(
        key: const Key('dashboard-health'),
        strong: true,
        label: LedgerText.healthLabel,
        value: score == null ? const Text('—') : CountUpText(value: score),
        caption: _controller.healthFailed
            ? LedgerText.sectionUnavailable
            : healthCaption,
        onTap: () => _push(HealthPage(scope: widget.scope)),
      ),
      if (_controller.readsHousehold) ...[
        SummaryTile(
          key: const Key('dashboard-upcoming'),
          label: LedgerText.upcomingLabel,
          value: _controller.upcomingFailed
              ? const Text('—')
              : CountUpText(value: _controller.maintenanceCount),
          caption: _controller.upcomingFailed
              ? LedgerText.sectionUnavailable
              : LedgerText.overdueCaption(_controller.overdueCount),
          onTap: () => _push(MaintenanceTasksPage(scope: widget.scope)),
        ),
        SummaryTile(
          key: const Key('dashboard-expenses'),
          label: LedgerText.monthExpensesLabel(arabicMonth(_controller.month)),
          value: Text(
            _controller.expensesFailed ? '—' : (_controller.monthSpent ?? '0'),
            textDirection: TextDirection.ltr,
          ),
          caption: _controller.expensesFailed
              ? LedgerText.sectionUnavailable
              : LedgerText.excludesRefunds,
          onTap: () => widget.onOpenTab(HomeTab.expenses),
        ),
      ],
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              tiles[i],
            ],
          ],
        ),
      ),
    );
  }

  /// First on purpose: in a power cut or a leak this is what someone opens
  /// the app for, so it sits right under the numbers.
  Widget _emergency() => Card(
    color: BaytiColors.orangeSoft,
    child: ListTile(
      key: const Key('dashboard-emergency'),
      leading: const Icon(
        Icons.health_and_safety_outlined,
        color: BaytiColors.orange,
      ),
      title: const Text(
        LedgerText.emergency,
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: const Text(LedgerText.emergencyHint),
      trailing: const Icon(Icons.chevron_left),
      onTap: () => _push(EmergencyPage(scope: widget.scope)),
    ),
  );

  Iterable<Widget> _upcoming() sync* {
    if (_controller.upcomingFailed) {
      yield const _Muted(LedgerText.sectionUnavailable);
      return;
    }
    if (_controller.upcoming.isEmpty) {
      yield const _Muted(LedgerText.nothingUpcoming);
      return;
    }
    for (final item in _controller.upcoming.take(3)) {
      final overdue = item.daysRemaining < 0;
      yield LedgerRow(
        key: Key('dashboard-upcoming-${item.sourceId}'),
        leading: DateBlock(date: item.dueOn, highlight: overdue),
        title: item.kind == AttentionKind.warranty
            ? '${LedgerText.warrantyEnds}: ${item.title}'
            : item.title,
        subtitle: item.assetName,
        trailing: overdue
            ? const StatusTag(label: LedgerText.overdue, tone: TagTone.alert)
            : StatusTag(label: LedgerText.inDays(item.daysRemaining)),
        onTap: () => _push(
          item.kind == AttentionKind.maintenance
              ? MaintenanceTasksPage(scope: widget.scope)
              : AttentionPage(scope: widget.scope),
        ),
      );
    }
  }

  Widget _assets() {
    if (_controller.assetsFailed) {
      return const _Muted(LedgerText.sectionUnavailable);
    }
    if (_controller.assets.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            const Expanded(child: _Muted(LedgerText.noAssets)),
            OutlinedButton(
              key: const Key('dashboard-add-asset'),
              onPressed: () => widget.onOpenTab(HomeTab.assets),
              child: const Text(LedgerText.addFirstAsset),
            ),
          ],
        ),
      );
    }
    const tones = [AssetTone.teal, AssetTone.blue, AssetTone.orange];
    final shown = _controller.assets.take(8).toList(growable: false);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            AssetTile(
              key: Key('dashboard-asset-${shown[i].id}'),
              name: shown[i].name,
              icon: assetIcon(shown[i].categoryCode),
              room: _controller.roomNames[shown[i].roomId],
              caption: [
                if ((shown[i].brand ?? '').isNotEmpty) shown[i].brand!,
                conditionLabel(shown[i].condition),
              ].join(' · '),
              tone: tones[i % tones.length],
              onTap: () => widget.onOpenTab(HomeTab.assets),
            ),
          ],
        ],
      ),
    );
  }
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(text, style: const TextStyle(color: BaytiColors.muted)),
  );
}

IconData assetIcon(String categoryCode) => switch (categoryCode) {
  'air_conditioner' => Icons.ac_unit,
  'water_heater' => Icons.water_drop_outlined,
  'refrigerator' || 'freezer' => Icons.kitchen_outlined,
  'washer' || 'dryer' => Icons.local_laundry_service_outlined,
  'oven' => Icons.microwave_outlined,
  'dishwasher' => Icons.countertops_outlined,
  'water_pump' || 'water_tank' => Icons.water_outlined,
  'filter' => Icons.filter_alt_outlined,
  'elevator' => Icons.elevator_outlined,
  'fire_extinguisher' => Icons.fire_extinguisher,
  'smoke_detector' => Icons.sensors,
  'tv' => Icons.tv,
  'router' => Icons.router_outlined,
  'generator' => Icons.power_outlined,
  'solar_equipment' => Icons.solar_power_outlined,
  _ => Icons.devices_other_outlined,
};
