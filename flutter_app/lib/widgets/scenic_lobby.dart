import '../theme/type_scale.dart';
import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../utils/level_curve.dart';

/// Pieces of the portrait lobby: the operator's image on top, and a panel in
/// the player's theme colour that slides over it.

const scenicDock = Color(0xFF2B1D3B);
const scenicDockInk = Color(0xFFF1E3CC);
const _glass = Color(0xB8201630);
const _glassEdge = Color(0x59FFE6BE);
const scenicHudInk = Color(0xFFFFF4DF);

/// The panel without an equipped theme.
const scenicPaper = [Color(0xFFFFF7E8), Color(0xFFFBECD2)];

/// Art behind the top of the lobby, fading into the panel colour.
class ScenicBackdrop extends StatelessWidget {
  const ScenicBackdrop({
    super.key,
    required this.image,
    required this.height,
    required this.fadeTo,
    this.alignment,
  });

  /// Which part of the art shows; null picks one from the shape.
  final Alignment? alignment;

  final ImageProvider image;
  final double height;
  final Color fadeTo;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // Top-aligned, so a tall image and the square bundled one both show their
    // upper part. A very wide window has to look lower or it is all sky.
    final alignment =
        this.alignment ??
        (width > height * 1.2 ? const Alignment(0, 0.4) : Alignment.topCenter);
    Widget picture(ImageProvider provider) => Image(
      image: provider,
      fit: BoxFit.cover,
      alignment: alignment,
      width: double.infinity,
      height: height,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => provider is AssetImage
          ? const SizedBox.shrink()
          : picture(const AssetImage('assets/splash.webp')),
    );
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          picture(image),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.7, 1],
                colors: [fadeTo.withValues(alpha: 0), fadeTo],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A translucent dark chip that stays readable over any image.
class ScenicHudChip extends StatelessWidget {
  const ScenicHudChip({
    super.key,
    required this.onTap,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.width,
    this.semanticLabel,
  });

  final VoidCallback onTap;
  final Widget child;
  final EdgeInsets padding;
  final double? width;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: CartoonPressable(
        scale: 0.92,
        onTap: onTap,
        child: Container(
          width: width,
          height: 44,
          padding: padding,
          decoration: BoxDecoration(
            color: _glass,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _glassEdge),
          ),
          child: Center(widthFactor: 1, child: child),
        ),
      ),
    );
  }
}

/// Nickname, with level and experience under it once the server has sent them.
class ScenicNameAndLevel extends StatelessWidget {
  const ScenicNameAndLevel({
    super.key,
    required this.name,
    required this.level,
    required this.expTotal,
  });

  final String name;
  final int? level;
  final int expTotal;

  @override
  Widget build(BuildContext context) {
    final nickname = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Cartoon.userText(
        size: level == null ? TypeScale.bodyLarge : TypeScale.body,
        color: scenicHudInk,
        weight: FontWeight.w800,
        height: 1.15,
      ),
    );
    final lv = level;
    if (lv == null) return nickname;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        nickname,
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Lv.$lv',
              style: Cartoon.text(
                size: TypeScale.caption,
                color: const Color(0xFFFFD86B),
              ),
            ),
            const SizedBox(width: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                width: 44,
                height: 5,
                child: LinearProgressIndicator(
                  value: LevelCurve.progress(lv, expTotal).fraction,
                  backgroundColor: const Color(0x40FFFFFF),
                  color: const Color(0xFFFFC233),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A round art button that filters the room list to one game.
class GameMedal extends StatelessWidget {
  const GameMedal({
    super.key,
    required this.asset,
    required this.label,
    required this.selected,
    required this.onTap,
    this.zoom = 1,
    this.focus = Alignment.center,
  });

  final String asset;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Card art has wide margins; this crops in on the subject.
  final double zoom;
  final Alignment focus;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: CartoonPressable(
        scale: 0.9,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 58,
              height: 58,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? Cartoon.orange : Cartoon.paper,
                boxShadow: [
                  BoxShadow(
                    color: selected
                        ? const Color(0x73E8562A)
                        : const Color(0x4046301E),
                    blurRadius: selected ? 14 : 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipOval(
                child: ColoredBox(
                  color: const Color(0xFFFFF4DC),
                  child: Transform.scale(
                    scale: zoom,
                    alignment: focus,
                    child: Image.asset(
                      asset,
                      fit: BoxFit.cover,
                      alignment: focus,
                      cacheWidth: 240,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cartoon.text(
                size: TypeScale.caption,
                color: selected
                    ? Cartoon.onSurface(const Color(0xFFC23F17))
                    : Cartoon.ink.withValues(alpha: 0.72),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The one thing to press on the lobby.
class ScenicPrimaryButton extends StatelessWidget {
  const ScenicPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final button = Semantics(
      button: true,
      enabled: onTap != null,
      child: CartoonPressable(
        scale: 0.96,
        onTap: onTap,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFF8B4A), Color(0xFFE24A1F)],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66E24A1F),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Text(
            label,
            style: Cartoon.text(size: TypeScale.title, color: Colors.white),
          ),
        ),
      ),
    );
    return onTap == null ? Opacity(opacity: 0.4, child: button) : button;
  }
}
