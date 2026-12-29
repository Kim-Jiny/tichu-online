import '../services/app_assets_service.dart';
import '../theme/type_scale.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../theme/cartoon.dart';
import 'scenic_lobby.dart' show scenicHudInk;

/// Pieces of the game table: the room behind it, the felt, and the controls
/// that sit on top of them.

const scenicPlum = Color(0xF2241832);
const scenicPlumTurn = Color(0xF23A2348);
const scenicPlumUrgent = Color(0xF2681A2C);
const scenicGold = Color(0xFFFFD86B);
const scenicTeamUs = Color(0xFF8FCBFF);
const scenicTeamThem = Color(0xFFFF9D8F);
const scenicGlass = Color(0xC7201630);
const scenicGlassEdge = Color(0x59FFE6BE);

/// Behind the table. Without an equipped theme it is the operator's art,
/// blurred and dimmed; an equipped theme paints its own gradient.
class ScenicGameBackground extends StatelessWidget {
  const ScenicGameBackground({
    super.key,
    required this.image,
    required this.themeColors,
    required this.themed,
  });

  final ImageProvider image;
  final List<Color> themeColors;
  final bool themed;

  @override
  Widget build(BuildContext context) {
    if (themed) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: themeColors,
          ),
        ),
      );
    }
    Widget picture(ImageProvider provider) => Image(
      image: provider,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => provider is AssetImage
          ? const ColoredBox(color: Color(0xFF2B1D3B))
          : picture(AppAssetsService.bundledBackground()),
    );
    // Its own layer, so the blur is not redone when the table changes.
    return RepaintBoundary(
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: 7,
                sigmaY: 7,
                tileMode: TileMode.clamp,
              ),
              child: picture(image),
            ),
            const ColoredBox(color: Color(0x52160C26)),
          ],
        ),
      ),
    );
  }
}

/// The round table the players sit around.
class FeltTable extends StatelessWidget {
  const FeltTable({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // On a short, wide board (landscape) the oval flattens into a stripe
        // across the seats, so there is no table there.
        if (box.maxHeight < box.maxWidth * 0.45) return const SizedBox.shrink();
        BorderRadius oval(double inset) => BorderRadius.all(
          Radius.elliptical(
            box.maxWidth / 2 - inset,
            box.maxHeight / 2 - inset,
          ),
        );
        const rim = Color(0xFFDDAA55);
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: oval(0),
            color: const Color(0xFF7A4526),
            border: Border.all(color: rim, width: 3),
            boxShadow: const [
              BoxShadow(
                color: Color(0x73000000),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: oval(12),
              gradient: const RadialGradient(
                center: Alignment(0, -0.2),
                radius: 0.75,
                colors: [Color(0xFF2F8C6E), Color(0xFF14503F)],
              ),
              border: Border.all(color: rim, width: 2),
            ),
          ),
        );
      },
    );
  }
}

/// Seconds left as a ring that empties.
class TurnRing extends StatelessWidget {
  const TurnRing({
    super.key,
    required this.seconds,
    required this.limit,
    this.size = 42,
  });

  final int seconds;
  final int limit;
  final double size;

  @override
  Widget build(BuildContext context) {
    final urgent = seconds <= 10;
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Color(0xF2241832),
        shape: BoxShape.circle,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: const EdgeInsets.all(2),
            child: CircularProgressIndicator(
              value: limit <= 0 ? 1 : (seconds / limit).clamp(0.0, 1.0),
              strokeWidth: 3.5,
              color: urgent ? const Color(0xFFFF6B5E) : scenicGold,
              backgroundColor: const Color(0x33FFFFFF),
            ),
          ),
          Center(
            child: Text(
              '$seconds',
              style: Cartoon.text(size: size * 0.36, color: scenicHudInk),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pass, and the other quiet choices.
class ScenicGhostButton extends StatelessWidget {
  const ScenicGhostButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.ink,
  });

  final String label;
  final VoidCallback? onTap;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: CartoonPressable(
          scale: 0.95,
          onTap: onTap,
          child: Container(
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ink.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(25),
              border: Border.all(
                color: ink.withValues(alpha: 0.55),
                width: 1.8,
              ),
            ),
            child: Text(
              label,
              style: Cartoon.text(size: TypeScale.title, color: ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keeps light text readable where it falls off the felt onto a pale theme.
const scenicTextShadows = [
  Shadow(color: Color(0xCC201630), blurRadius: 4),
  Shadow(color: Color(0x99201630), offset: Offset(0, 1), blurRadius: 1),
];

/// The hand panel: plum without a theme, the theme's colour with one.
Color scenicHandColor(
  GameService game, {
  required bool myTurn,
  bool urgent = false,
}) {
  if (game.equippedTheme == null) {
    if (urgent) return scenicPlumUrgent;
    return myTurn ? scenicPlumTurn : scenicPlum;
  }
  if (urgent) return Cartoon.myTurnUrgent;
  return myTurn ? Cartoon.myTurn : game.themeGradient.last;
}

/// Text on [scenicHandColor].
Color scenicHandInk(GameService game) =>
    game.equippedTheme == null ? scenicHudInk : Cartoon.ink;

/// The hand panel's shape. Rounded corners allow only a single-colour border,
/// so there is just a top line.
BoxDecoration scenicHandDecoration(Color color, {required bool myTurn}) =>
    BoxDecoration(
      color: color,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      border: Border(
        top: BorderSide(
          color: myTurn ? scenicGold : scenicGlassEdge,
          width: myTurn ? 3 : 1.5,
        ),
      ),
    );

/// A seat's nickname on the felt: gold while it is their turn.
class ScenicNamePill extends StatelessWidget {
  const ScenicNamePill({
    super.key,
    required this.isTurn,
    required this.child,
    this.horizontal = 8,
    this.vertical = 2,
  });

  final bool isTurn;
  final Widget child;
  final double horizontal;
  final double vertical;

  static Color ink(bool isTurn) =>
      isTurn ? const Color(0xFF3A2410) : scenicHudInk;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical),
      decoration: BoxDecoration(
        color: isTurn ? scenicGold : scenicGlass,
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    );
  }
}
