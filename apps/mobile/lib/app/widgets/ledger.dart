import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../motion.dart';

/// The building blocks of the «دفتر البيت» look: a calendar block for dates, a
/// summary tile, a section header, status tags, asset cards, a donut and a
/// timeline entry. Each one sizes to its content so large text still fits.

const _months = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

String arabicMonth(DateTime date) => _months[date.month - 1];

/// «10 سبتمبر 2026». Western digits, as in the rest of the app.
String ledgerDate(DateTime date) =>
    '${date.day} ${arabicMonth(date)} ${date.year}';

class LedgerSectionHeader extends StatelessWidget {
  const LedgerSectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
    this.actionKey,
    super.key,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontSize: 18),
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            key: actionKey,
            onPressed: onAction,
            child: Text(actionLabel!),
          ),
      ],
    ),
  );
}

/// A calendar leaf: month on a band, day underneath. Overdue items get the
/// orange band, and the tag next to them says so in words.
class DateBlock extends StatelessWidget {
  const DateBlock({required this.date, this.highlight = false, super.key});

  final DateTime date;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Semantics(
    label: ledgerDate(date),
    excludeSemantics: true,
    child: Container(
      width: 52,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: BaytiColors.surface,
        border: Border.all(color: BaytiColors.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            color: highlight ? BaytiColors.orange : BaytiColors.ink,
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              arabicMonth(date),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.visible,
              softWrap: false,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              '${date.day}',
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

enum TagTone { alert, neutral, good }

class StatusTag extends StatelessWidget {
  const StatusTag({
    required this.label,
    this.tone = TagTone.neutral,
    super.key,
  });

  final String label;
  final TagTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      TagTone.alert => (BaytiColors.orangeSoft, BaytiColors.orange),
      TagTone.good => (BaytiColors.tealSoft, BaytiColors.teal),
      TagTone.neutral => (BaytiColors.surfaceSoft, BaytiColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Counts up to [value] once, or shows it at once when motion is off.
class CountUpText extends StatelessWidget {
  const CountUpText({required this.value, this.style, super.key});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.toDouble()),
    duration: Motion.of(context, Motion.count),
    curve: Motion.countCurve,
    builder: (context, current, _) =>
        Text('${current.round()}', semanticsLabel: '$value', style: style),
  );
}

class SummaryTile extends StatelessWidget {
  const SummaryTile({
    required this.label,
    required this.value,
    this.caption,
    this.strong = false,
    this.onTap,
    super.key,
  });

  final String label;

  /// Usually a [Text] or a [CountUpText].
  final Widget value;
  final String? caption;
  final bool strong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = strong ? Colors.white : BaytiColors.ink;
    final secondary = strong ? const Color(0xFFFFE4D8) : BaytiColors.muted;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 132, maxWidth: 200),
      child: Material(
        color: strong ? BaytiColors.orange : BaytiColors.surfaceSoft,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TextStyle(color: secondary, fontSize: 12)),
                const SizedBox(height: 4),
                DefaultTextStyle.merge(
                  style: TextStyle(
                    color: foreground,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  child: value,
                ),
                if (caption != null)
                  Text(
                    caption!,
                    style: TextStyle(color: secondary, fontSize: 12),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row in a ledger list: leading block, two lines, optional trailing widget.
class LedgerRow extends StatelessWidget {
  const LedgerRow({
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    super.key,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: BaytiColors.line)),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      color: BaytiColors.muted,
                      fontSize: 12.5,
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    ),
  );
}

enum AssetTone { teal, blue, orange, neutral }

/// An appliance as a card with a coloured picture area and its room on a badge.
class AssetTile extends StatelessWidget {
  const AssetTile({
    required this.name,
    required this.icon,
    this.room,
    this.caption,
    this.tone = AssetTone.neutral,
    this.onTap,
    super.key,
  });

  final String name;
  final IconData icon;
  final String? room;
  final String? caption;
  final AssetTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      AssetTone.teal => (BaytiColors.tealSoft, BaytiColors.teal),
      AssetTone.blue => (BaytiColors.blueSoft, BaytiColors.blue),
      AssetTone.orange => (BaytiColors.orangeSoft, BaytiColors.orange),
      AssetTone.neutral => (BaytiColors.surfaceSoft, BaytiColors.ink),
    };
    return SizedBox(
      width: 140,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 96,
              width: double.infinity,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Stack(
                children: [
                  Center(child: Icon(icon, size: 40, color: foreground)),
                  if (room != null)
                    PositionedDirectional(
                      top: 8,
                      start: 8,
                      end: 8,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: BaytiColors.surface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            room!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            if (caption != null)
              Text(
                caption!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: BaytiColors.muted, fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}

/// The dark call to action («صوّر فاتورة») with an orange icon square.
class DarkActionCard extends StatelessWidget {
  const DarkActionCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: BaytiColors.ink,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: BaytiColors.orange,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        color: Color(0xFFCFCFCA),
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left, color: Colors.white),
          ],
        ),
      ),
    ),
  );
}

class DonutSegment {
  const DonutSegment({
    required this.value,
    required this.color,
    required this.label,
  });

  final double value;
  final Color color;
  final String label;
}

/// A ring that fills segment by segment. The segments' labels and values are
/// also written next to it, so the chart never carries meaning on its own.
class DonutChart extends StatelessWidget {
  const DonutChart({
    required this.segments,
    required this.center,
    this.size = 156,
    super.key,
  });

  final List<DonutSegment> segments;
  final Widget center;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Motion.of(context, Motion.emphasized),
    curve: Motion.emphasizedCurve,
    builder: (context, progress, child) => SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _DonutPainter(segments, progress),
        child: Center(child: child),
      ),
    ),
    child: center,
  );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.segments, this.progress);

  final List<DonutSegment> segments;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 22.0;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = BaytiColors.surfaceSoft;
    canvas.drawArc(arcRect, 0, math.pi * 2, false, track);
    final total = segments.fold<double>(0, (sum, s) => sum + s.value);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final segment in segments) {
      final sweep = (segment.value / total) * math.pi * 2 * progress;
      canvas.drawArc(
        arcRect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = segment.color,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.progress != progress || old.segments != segments;
}

/// One entry on the home's timeline: a ring on the line, when, what, and an
/// optional box with the detail and amount.
class TimelineEntry extends StatelessWidget {
  const TimelineEntry({
    required this.when,
    required this.title,
    this.detail,
    this.amount,
    this.color = BaytiColors.orange,
    this.last = false,
    super.key,
  });

  final String when;
  final String title;
  final String? detail;
  final String? amount;
  final Color color;
  final bool last;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 24,
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 5),
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: BaytiColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 3),
                ),
              ),
              if (!last)
                Expanded(child: Container(width: 2, color: BaytiColors.line)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  when,
                  style: const TextStyle(
                    color: BaytiColors.muted,
                    fontSize: 12,
                  ),
                ),
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
                if (detail != null || amount != null)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: BaytiColors.surfaceSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            detail ?? '',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        if (amount != null)
                          Text(
                            amount!,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
