/// The only text sizes the app uses. Pick the nearest step; do not write a
/// number at the call site (test/type_scale_test.dart fails if one appears).
///
/// Boards that grow with the device multiply a step by their own scale.
abstract final class TypeScale {
  /// Badges on top of a photo or a card.
  static const double micro = 10;

  /// Captions and secondary lines.
  static const double caption = 12;

  /// Default reading size.
  static const double body = 14;

  /// Names, list titles, small buttons.
  static const double bodyLarge = 16;

  /// Section titles and main buttons.
  static const double title = 18;

  /// Screen and dialog titles.
  static const double headline = 22;

  /// Result ribbons and big announcements.
  static const double display = 28;

  /// Totals on result screens.
  static const double score = 36;

  /// The single biggest number on a screen.
  static const double hero = 48;
}
