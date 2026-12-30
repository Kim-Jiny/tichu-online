import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../theme/type_scale.dart';

/// The one shape every question and notice in the app is asked in: a warm
/// paper card, its heading in the middle, and equal-width pill buttons along
/// the bottom — quiet for backing out, filled for going ahead.
///
/// Takes what an [AlertDialog] takes, so a popup is written the same way; the
/// look is decided here and nowhere else.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.icon,
    this.contentPadding,
    this.insetPadding,
    this.scrollable = false,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final Widget? icon;
  final EdgeInsetsGeometry? contentPadding;
  final EdgeInsets? insetPadding;
  final bool scrollable;

  /// Paper the card is made of.
  static Color get paper => Cartoon.popupPaper;

  @override
  Widget build(BuildContext context) {
    final buttons = actions ?? const <Widget>[];
    final base = Theme.of(context);
    final pill = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
    );
    const size = Size(0, 46);
    const padding = EdgeInsets.symmetric(horizontal: 8, vertical: 10);
    final label = TextStyle(
      fontFamily: Cartoon.font,
      fontSize: TypeScale.title,
      color: Cartoon.ink,
      fontWeight: FontWeight.w800,
    );
    final filled = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(size),
      padding: const WidgetStatePropertyAll(padding),
      shape: WidgetStatePropertyAll(pill),
      textStyle: WidgetStatePropertyAll(label),
      elevation: const WidgetStatePropertyAll(0),
    );

    return Theme(
      data: base.copyWith(
        // A text button in a popup is its "not now": a quiet paper pill.
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: Cartoon.ink,
            backgroundColor: Cartoon.popupSoft,
            minimumSize: size,
            padding: padding,
            shape: pill,
            textStyle: label,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: filled.merge(base.elevatedButtonTheme.style),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: filled.merge(base.filledButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: filled.merge(base.outlinedButtonTheme.style),
        ),
      ),
      child: AlertDialog(
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding:
            insetPadding ??
            const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        icon: icon,
        iconPadding: const EdgeInsets.only(top: 22),
        title: title == null
            ? null
            // Headings are often a row of icon and words; either way it sits
            // in the middle.
            : MediaQuery.withClampedTextScaling(
                // Headings and buttons are already large; scaled further,
                // one long German word breaks in the middle.
                maxScaleFactor: 1.1,
                child: DefaultTextStyle.merge(
                  textAlign: TextAlign.center,
                  child: Center(heightFactor: 1, child: title),
                ),
              ),
        titleTextStyle: Cartoon.text(
          size: TypeScale.headline,
          weight: FontWeight.w800,
        ),
        titlePadding: EdgeInsets.fromLTRB(22, icon == null ? 22 : 10, 22, 0),
        // A plain sentence sits under its heading; forms and lists keep their
        // own alignment.
        content: content is Text
            ? DefaultTextStyle.merge(
                textAlign: TextAlign.center,
                child: _keepWords(context, content! as Text),
              )
            : content,
        contentPadding:
            contentPadding ?? const EdgeInsets.fromLTRB(22, 12, 22, 6),
        scrollable: scrollable,
        actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        actions: buttons.isEmpty
            ? null
            : [
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.1,
                  child: Builder(
                    builder: (context) => _actionBar(
                      buttons,
                      stacked: _tooWideToShare(context, buttons, label),
                    ),
                  ),
                ),
              ],
      ),
    );
  }

  /// Korean wraps between any two syllables, which leaves "사용할까 / 요?" in a
  /// centred question. A word joiner between them moves the break to the space.
  /// A word wider than the card still breaks, as it must.
  static Widget _keepWords(BuildContext context, Text text) {
    final data = text.data;
    if (data == null ||
        Localizations.localeOf(context).languageCode != 'ko') {
      return text;
    }
    return Text(
      data.replaceAllMapped(_insideKoreanWord, (m) => '${m[0]}\u2060'),
      style: text.style,
      textAlign: text.textAlign,
      maxLines: text.maxLines,
      overflow: text.overflow,
      semanticsLabel: text.semanticsLabel ?? data,
    );
  }

  static final _insideKoreanWord = RegExp(r'[가-힣](?=[가-힣?!.,~])');

  /// Whether one of two labels would wrap inside half of the widest card: a
  /// long German word breaks in the middle there.
  bool _tooWideToShare(
    BuildContext context,
    List<Widget> buttons,
    TextStyle style,
  ) {
    if (buttons.length != 2) return false;
    final inset = insetPadding?.horizontal ?? 56;
    // The card's own side padding, the gap, then each button's padding.
    final room = (MediaQuery.sizeOf(context).width - inset - 32 - 10) / 2 - 16;
    for (final button in buttons) {
      final child = button is ButtonStyleButton ? button.child : null;
      if (child is! Text || child.data == null) continue;
      final painter = TextPainter(
        text: TextSpan(text: child.data, style: style.merge(child.style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      if (width > room) return true;
    }
    return false;
  }

  /// Two buttons share the width; three or more stack, the main one on top.
  Widget _actionBar(List<Widget> buttons, {bool stacked = false}) {
    if (buttons.length <= 2 && !stacked) {
      return Row(
        children: [
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              // CartoonButton keeps 3pt under itself for its shadow. The
              // theme's buttons do not, so without this they sit lower.
              child: buttons[i] is ButtonStyleButton
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: buttons[i],
                    )
                  : buttons[i],
            ),
          ],
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = buttons.length - 1; i >= 0; i--) ...[
          if (i < buttons.length - 1) const SizedBox(height: 8),
          buttons[i],
        ],
      ],
    );
  }
}
