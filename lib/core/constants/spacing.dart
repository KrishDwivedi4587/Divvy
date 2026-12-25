import 'package:flutter/widgets.dart';

/// The spacing scale. Every gap and padding in the app comes from here.
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// The horizontal gutter of every screen.
  static const double gutter = 20;

  /// The minimum tappable size: Material's 48 dp guideline, which is what a
  /// thumb needs on a phone like the Galaxy Note 9.
  static const double minTap = 48;
}

/// Corner radii. Surfaces are only gently rounded.
abstract final class Corners {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;

  static BorderRadius get card => BorderRadius.circular(lg);
  static BorderRadius get control => BorderRadius.circular(md);
}
