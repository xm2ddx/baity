import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The widest a page's content grows on tablets and desktops.
const maxContentWidth = 1008.0;

/// Centres page content at [maxContentWidth] through padding alone, so a
/// screen keeps one scroll view that still scrolls from its edges.
EdgeInsets pagePadding(
  BuildContext context, {
  double top = 16,
  double bottom = 16,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final side = math.max(16.0, (width - maxContentWidth) / 2);
  return EdgeInsets.fromLTRB(side, top, side, bottom);
}
