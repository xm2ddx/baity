import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../l10n/app_text.dart';
import '../domain/home.dart';
import 'home_labels.dart';

class HomeDashboardHeader extends StatelessWidget {
  const HomeDashboardHeader({required this.home, super.key});
  final Home home;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: AppTheme.navy,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.home_work_outlined, color: Color(0xFFAFDFD4)),
        const SizedBox(height: 12),
        Text(
          home.name,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          [
            roleLabel(home.role),
            tenureLabel(home.tenure),
          ].where((value) => value.isNotEmpty).join(' · '),
          style: const TextStyle(color: Color(0xFFD9E5F0)),
        ),
        const SizedBox(height: 16),
        const Text(
          AppText.dashboardIntro,
          style: TextStyle(color: Colors.white, height: 1.6),
        ),
      ],
    ),
  );
}

/// Uses natural card heights so Arabic labels can wrap at large text scales.
class HomeDashboardActions extends StatelessWidget {
  const HomeDashboardActions({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          constraints.maxWidth >= 720 &&
          MediaQuery.textScalerOf(context).scale(16) <= 24;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children)
            SizedBox(
              width: wide
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth,
              child: child,
            ),
        ],
      );
    },
  );
}
