import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../domain/home.dart';
import 'home_labels.dart';

/// Presentation only: counts, roles and names come from the existing controller.
class HomesOverview extends StatelessWidget {
  const HomesOverview({
    required this.homes,
    required this.busy,
    required this.error,
    required this.onRefresh,
    required this.onJoin,
    required this.onOpen,
    required this.onRename,
    super.key,
  });
  final List<Home> homes;
  final bool busy;
  final String? error;
  final Future<void> Function() onRefresh;
  final VoidCallback onJoin;
  final void Function(Home) onOpen;
  final void Function(Home) onRename;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final padding = constraints.maxWidth < 400 ? 16.0 : 24.0;
        final width = (constraints.maxWidth - padding * 2).clamp(0.0, 960.0);
        final wide =
            width >= 720 && MediaQuery.textScalerOf(context).scale(16) <= 24;
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(padding, 12, padding, 120),
          children: [
            Center(
              child: SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Welcome(onJoin: onJoin),
                    const SizedBox(height: 28),
                    if (error != null)
                      AppMessage(text: error!, onRetry: onRefresh)
                    else if (busy && homes.isEmpty)
                      const AppBusy()
                    else if (homes.isEmpty)
                      const Card(
                        child: AppEmptyState(
                          icon: Icons.add_home_outlined,
                          title: AppText.homesEmptyTitle,
                          body: AppText.homesEmptyBody,
                        ),
                      )
                    else ...[
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          Text(
                            AppText.homesTitle,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            AppText.homesCount(homes.length),
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(AppText.homesOpenHint),
                      const SizedBox(height: 16),
                      if (busy) ...[
                        const LinearProgressIndicator(),
                        const SizedBox(height: 16),
                      ],
                      Wrap(
                        spacing: 16,
                        runSpacing: 16,
                        children: [
                          for (final home in homes)
                            SizedBox(
                              width: wide ? (width - 16) / 2 : width,
                              child: _HomeCard(
                                home: home,
                                onOpen: () => onOpen(home),
                                onRename: home.canRename
                                    ? () => onRename(home)
                                    : null,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onJoin});
  final VoidCallback onJoin;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppTheme.navy,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.home_work_outlined,
                  color: Color(0xFFAFDFD4),
                  size: 26,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppText.homeRecord,
                  style: TextStyle(
                    color: Color(0xFFAFDFD4),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            AppText.homesWelcome,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            AppText.homesWelcomeBody,
            style: TextStyle(color: Color(0xFFD9E5F0), height: 1.7),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            key: const Key('homes-join-shortcut'),
            onPressed: onJoin,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF8499AF)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            icon: const Icon(Icons.group_add_outlined),
            label: const Text(AppText.joinHome),
          ),
        ],
      ),
    ),
  );
}

class _HomeCard extends StatelessWidget {
  const _HomeCard({
    required this.home,
    required this.onOpen,
    required this.onRename,
  });
  final Home home;
  final VoidCallback onOpen;
  final VoidCallback? onRename;
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: InkWell(
      key: Key('home-open-${home.id}'),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0xFFE4F2ED),
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(
                        Icons.home_outlined,
                        color: Color(0xFF245A4B),
                        size: 28,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      home.name,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700, height: 1.4),
                    ),
                  ),
                ),
                if (onRename != null)
                  IconButton(
                    tooltip: AppText.rename,
                    onPressed: onRename,
                    icon: const Icon(Icons.edit_outlined),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Label(text: roleLabel(home.role)),
                if (tenureLabel(home.tenure).isNotEmpty)
                  _Label(text: tenureLabel(home.tenure)),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    AppText.openHomeRecord,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const ExcludeSemantics(child: Icon(Icons.chevron_right)),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Text(text, style: Theme.of(context).textTheme.labelLarge),
    ),
  );
}
