import 'package:flutter/widgets.dart';

/// Motion tokens (docs/BLUEPRINT.md §9). Every animation reads its duration
/// through [Motion.of], so the system "remove animations" setting turns all of
/// them off in one place.
abstract final class Motion {
  static const instant = Duration(milliseconds: 100);
  static const fast = Duration(milliseconds: 150);
  static const standard = Duration(milliseconds: 250);
  static const emphasized = Duration(milliseconds: 400);
  static const count = Duration(milliseconds: 700);

  static const fastCurve = Curves.easeOut;
  static const standardCurve = Curves.easeInOutCubic;
  static const emphasizedCurve = Curves.easeOutCubic;
  static const countCurve = Curves.easeOutQuart;

  /// [duration], or zero when the person asked the system for less motion.
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false
      ? Duration.zero
      : duration;
}
