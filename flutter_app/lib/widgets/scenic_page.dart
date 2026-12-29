import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_assets_service.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'scenic_lobby.dart';
import 'scenic_table.dart';

/// Pieces shared by the screens outside the game: the operator's art on top,
/// a header over it, and a panel that holds what is read and pressed.

const scenicAccent = Color(0xFFE8562A);
const scenicAccentInk = Color(0xFFC23F17);

/// An equipped theme colours the panel; without one it is plain paper.
List<Color> scenicPanelColors(GameService game) =>
    game.equippedTheme == null ? scenicPaper : game.themeGradient;

/// A card lying on the panel. Colours come from the palette so that the dark
/// themes keep working.
BoxDecoration scenicCard({Color? color, Color? edge, double radius = 18}) =>
    BoxDecoration(
      color: color ?? Cartoon.paper,
      borderRadius: BorderRadius.circular(radius),
      border: edge == null ? null : Border.all(color: edge, width: 2),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1F78461E),
          blurRadius: 10,
          offset: Offset(0, 3),
        ),
      ],
    );

class ScenicPage extends StatelessWidget {
  const ScenicPage({
    super.key,
    required this.title,
    required this.child,
    this.trailing = const [],
    this.hero,
    this.bottom,
    this.onBack,
    this.resizeToAvoidBottomInset,
  });

  final String title;

  /// What goes in the panel.
  final Widget child;

  /// Buttons and chips at the right of the header.
  final List<Widget> trailing;

  /// Shown over the art, between the header and the panel.
  final Widget? hero;

  /// Pinned under the panel, edge to edge. It handles no safe area itself.
  final Widget? bottom;

  final VoidCallback? onBack;
  final bool? resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    final panel = scenicPanelColors(context.watch<GameService>());
    final image =
        context.watch<AppAssetsService?>()?.backgroundImage ??
        const AssetImage('assets/background.webp');
    final top = MediaQuery.paddingOf(context).top;
    final short = MediaQuery.sizeOf(context).height < 500;
    final theme = cartoonTheme(Theme.of(context));
    return Theme(
      data: theme.copyWith(
        // Flat switches: no ink outline on this side of the app.
        switchTheme: SwitchThemeData(
          thumbColor: const WidgetStatePropertyAll(Colors.white),
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? const Color(0xFF2FBF7A)
                : Cartoon.ink.withValues(alpha: 0.22),
          ),
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: resizeToAvoidBottomInset,
        backgroundColor: panel.last,
        body: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: ScenicBackdrop(
                image: image,
                // Tall enough to reach under the panel's rounded corners.
                height: top + (hero == null || short ? 100 : 390),
                fadeTo: panel.first,
                // A short strip shows the sky, not half of the dragon.
                alignment: hero == null || short
                    ? const Alignment(0, -0.3)
                    : null,
              ),
            ),
            Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: ScenicHeader(
                    title: title,
                    trailing: trailing,
                    onBack: onBack ?? () => Navigator.maybePop(context),
                  ),
                ),
                ?hero,
                Expanded(
                  child: ScenicSheet(colors: panel, child: child),
                ),
                if (bottom != null)
                  bottom!
                else
                  ColoredBox(
                    color: panel.last,
                    child: SizedBox(
                      width: double.infinity,
                      height: MediaQuery.viewPaddingOf(context).bottom,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The rounded panel the content sits in.
class ScenicSheet extends StatelessWidget {
  const ScenicSheet({super.key, required this.colors, required this.child});

  final List<Color> colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x593C141E),
            blurRadius: 22,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        // Ink ripples need a Material above the gradient.
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

class ScenicHeader extends StatelessWidget {
  const ScenicHeader({
    super.key,
    required this.title,
    required this.onBack,
    this.trailing = const [],
    this.backIcon = Icons.arrow_back_rounded,
  });

  final IconData backIcon;

  final String title;
  final VoidCallback onBack;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: [
          ScenicRoundButton(
            icon: backIcon,
            onTap: onBack,
            label: MaterialLocalizations.of(context).backButtonTooltip,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                title,
                maxLines: 1,
                style: Cartoon.text(
                  size: TypeScale.headline,
                  color: scenicHudInk,
                ).copyWith(shadows: scenicTextShadows),
              ),
            ),
          ),
          for (final widget in trailing) ...[const SizedBox(width: 8), widget],
        ],
      ),
    );
  }
}

/// A round glass button over the art.
class ScenicRoundButton extends StatelessWidget {
  const ScenicRoundButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.label,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => ScenicHudChip(
    onTap: onTap,
    width: 44,
    semanticLabel: label,
    child: Icon(icon, color: scenicHudInk, size: 22),
  );
}

/// Pill tabs inside the panel.
class ScenicSegment extends StatelessWidget {
  const ScenicSegment({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.badges = const [],
  });

  /// Unread counts beside the labels; missing or zero shows nothing.
  final List<int> badges;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Cartoon.ink.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          for (final (i, label) in labels.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: i == selected
                        ? scenicCard(radius: 14)
                        : const BoxDecoration(),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              maxLines: 1,
                              style: Cartoon.text(
                                size: TypeScale.body,
                                color: i == selected
                                    ? Cartoon.onSurface(scenicAccentInk)
                                    : Cartoon.ink.withValues(alpha: 0.78),
                              ),
                            ),
                          ),
                        ),
                        if (i < badges.length && badges[i] > 0) ...[
                          const SizedBox(width: 5),
                          ScenicBadge(count: badges[i]),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small button on a card: filled for the one thing to do, outlined for the
/// rest. A null [onTap] greys it out.
class ScenicPill extends StatelessWidget {
  const ScenicPill({
    super.key,
    required this.label,
    required this.onTap,
    this.outlined = false,
    this.icon,
    this.leading,
    this.compact = false,
  });

  /// Thin sides, for two pills sharing a narrow card.
  final bool compact;

  /// A picture before the label, such as a coin.
  final Widget? leading;

  final String label;
  final VoidCallback? onTap;
  final bool outlined;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ink = outlined ? Cartoon.onSurface(scenicAccentInk) : Colors.white;
    final button = Container(
      constraints: const BoxConstraints(minHeight: 34),
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 14, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: outlined ? Border.all(color: scenicAccent, width: 1.5) : null,
        gradient: outlined
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFF8B4A), Color(0xFFE24A1F)],
              ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 5)],
          if (icon != null) ...[
            Icon(icon, size: 16, color: ink),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cartoon.text(size: TypeScale.body, color: ink),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: onTap == null
          ? Opacity(opacity: 0.4, child: button)
          : CartoonPressable(scale: 0.94, onTap: onTap, child: button),
    );
  }
}

/// A red unread count.
class ScenicBadge extends StatelessWidget {
  const ScenicBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 18),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: const Color(0xFFD8431F),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      textAlign: TextAlign.center,
      style: Cartoon.text(size: TypeScale.micro, color: Colors.white),
    ),
  );
}

/// A borderless rounded text field, for search boxes and message inputs.
InputDecoration scenicField({required String hint, IconData? icon}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(22),
    borderSide: BorderSide(color: Cartoon.ink.withValues(alpha: 0.14)),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: Cartoon.userText(
      size: TypeScale.body,
      color: Cartoon.ink.withValues(alpha: 0.4),
    ),
    prefixIcon: icon == null
        ? null
        : Icon(icon, color: Cartoon.ink.withValues(alpha: 0.5)),
    filled: true,
    fillColor: Cartoon.paper,
    isDense: true,
    counterText: '',
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: const BorderSide(color: scenicAccent, width: 1.5),
    ),
  );
}
