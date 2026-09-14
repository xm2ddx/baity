import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../app/widgets/ledger.dart';
import '../../../l10n/ledger_text.dart';
import '../../homes/presentation/home_dashboard_controller.dart';
import '../domain/expense.dart';
import 'expense_labels.dart';

/// The «دفتر البيت» ring for the ledger: SAR spending by kind, refunds and
/// other currencies left out and said so. Every slice is also a written row,
/// so the chart never carries a number on its own.
class SpendingDonut extends StatelessWidget {
  const SpendingDonut({required this.totals, super.key});

  final List<ExpenseTotal> totals;

  static const _palette = [
    BaytiColors.orange,
    BaytiColors.teal,
    BaytiColors.blue,
    Color(0xFF8A6D1F),
    Color(0xFF6B4FB8),
    BaytiColors.muted,
  ];

  @override
  Widget build(BuildContext context) {
    final sar = [
      for (final total in totals)
        if (total.money.currency == 'SAR' && !total.kind.isRefund) total,
    ];
    if (sar.isEmpty) return const SizedBox.shrink();
    double value(ExpenseTotal total) =>
        double.tryParse(total.money.amount) ?? 0;
    return Card(
      key: const Key('expense-donut'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            DonutChart(
              segments: [
                for (var i = 0; i < sar.length; i++)
                  DonutSegment(
                    value: value(sar[i]),
                    color: _palette[i % _palette.length],
                    label: expenseKindLabel(sar[i].kind),
                  ),
              ],
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    spentInSar(sar),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Text(
                    LedgerText.currency,
                    style: TextStyle(color: BaytiColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < sar.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _palette[i % _palette.length],
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(expenseKindLabel(sar[i].kind))),
                    Text(
                      sar[i].money.display,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            const Text(
              LedgerText.excludesRefunds,
              style: TextStyle(color: BaytiColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
