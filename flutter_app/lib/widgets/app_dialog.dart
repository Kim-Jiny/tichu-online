import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import '../utils/desktop_web.dart';
import '../utils/keep_words.dart';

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
    this.stackActions = false,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final Widget? icon;
  final EdgeInsetsGeometry? contentPadding;
  final EdgeInsets? insetPadding;
  final bool scrollable;

  /// Puts two buttons one above the other, for a label too long to share the
  /// width that this cannot measure for itself.
  final bool stackActions;

  /// Paper the card is made of.
  static Color get paper => Cartoon.popupPaper;

  @override
  Widget build(BuildContext context) {
    final buttons = actions ?? const <Widget>[];
    // A list that asks for all the width there is must not get a monitor's.
    final inset = dialogInsets(
      context,
      insetPadding ??
          const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
    );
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
        insetPadding: inset,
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
                  child: Center(
                    heightFactor: 1,
                    child: title is Text
                        ? _keepWords(context, title! as Text)
                        : title,
                  ),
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
                      stacked:
                          stackActions ||
                          _tooWideToShare(context, buttons, label, inset),
                    ),
                  ),
                ),
              ],
      ),
    );
  }

  static Widget _keepWords(BuildContext context, Text text) {
    final data = text.data;
    if (data == null) return text;
    return Text(
      keepWords(context, data),
      style: text.style,
      textAlign: text.textAlign,
      maxLines: text.maxLines,
      overflow: text.overflow,
      semanticsLabel: text.semanticsLabel ?? data,
    );
  }

  /// Whether one of two labels would wrap inside half of the widest card: a
  /// long German word breaks in the middle there.
  bool _tooWideToShare(
    BuildContext context,
    List<Widget> buttons,
    TextStyle style,
    EdgeInsets inset,
  ) {
    if (buttons.length != 2) return false;
    // The card's own side padding, the gap, then each button's padding.
    final room = (MediaQuery.sizeOf(context).width - inset.horizontal - 32 - 10) / 2 - 16;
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
      // A button that asks for its own padding has that much less room.
      final own = (button as ButtonStyleButton).style?.padding?.resolve({});
      final extra = own == null ? 0 : own.horizontal - 16;
      if (width > room - extra) return true;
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

/// [base], widened on a computer screen until the popup is no wider than
/// [maxWidth]. For any [Dialog] that does not limit its own width.
EdgeInsets dialogInsets(
  BuildContext context,
  EdgeInsets base, {
  double maxWidth = 560,
}) {
  if (!isDesktopWeb) return base;
  final side = (MediaQuery.sizeOf(context).width - maxWidth) / 2;
  return side > base.left ? base.copyWith(left: side, right: side) : base;
}
