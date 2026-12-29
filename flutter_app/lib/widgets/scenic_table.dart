import '../services/app_assets_service.dart';
import '../theme/type_scale.dart';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../theme/cartoon.dart';
import 'scenic_lobby.dart' show scenicHudInk;

/// Pieces of the game table: the room behind it, the table, and the controls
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

/// The lacquered wooden table the players sit around. Kept dark enough for the
/// gold and cream writing that goes on top of it.
class SobanTable extends StatelessWidget {
  const SobanTable({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // On a short, wide board (landscape) the oval flattens into a stripe
        // across the seats, so there is no table there.
        if (box.maxHeight < box.maxWidth * 0.45) return const SizedBox.shrink();
        return const RepaintBoundary(
          child: CustomPaint(painter: _SobanPainter(), size: Size.infinite),
        );
      },
    );
  }
}

class _SobanPainter extends CustomPainter {
  const _SobanPainter();

  /// How far the side of the table shows under its top.
  static const _depth = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    // Never much taller than it is wide: stretched over a phone's whole board
    // it reads as a chopping board rather than a table.
    final height = math.min(size.height - _depth, size.width * 1.3);
    final top = Rect.fromLTWH(
      0,
      (size.height - _depth - height) / 2,
      size.width,
      height,
    );
    Paint line(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;

    canvas.drawOval(
      top.shift(const Offset(0, _depth + 10)),
      Paint()
        ..color = const Color(0x8C000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    final side = Paint()..color = const Color(0xFF341710);
    for (var d = _depth; d > 0; d--) {
      canvas.drawOval(top.shift(Offset(0, d)), side);
    }
    canvas.drawOval(
      top,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF9C5732), Color(0xFF572617)],
        ).createShader(top),
    );

    final face = top.deflate(10);
    canvas.drawOval(
      face,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.25),
          radius: 0.8,
          colors: [Color(0xFFA2663A), Color(0xFF82482A), Color(0xFF5F2E1B)],
          stops: [0, 0.6, 1],
        ).createShader(face),
    );

    // The grain.
    canvas.save();
    canvas.clipPath(Path()..addOval(face));
    final planks = (face.width / 13).round();
    for (var i = 0; i < planks; i++) {
      final x = face.left + face.width * (i + 0.5) / planks;
      final grain = Path()..moveTo(x, face.top);
      for (var y = face.top; y <= face.bottom; y += 12) {
        grain.lineTo(
          x + math.sin(y / 37 + i * 1.7) * 4 + math.sin(y / 13 + i) * 1.2,
          y,
        );
      }
      canvas.drawPath(
        grain,
        line(
          i.isEven ? const Color(0x2A2A0E04) : const Color(0x12FFE0B0),
          i % 3 == 0 ? 2.4 : 1.1,
        ),
      );
    }
    canvas.restore();

    canvas.drawOval(face, line(const Color(0x73301004), 2));
    canvas.drawOval(face.deflate(11), line(const Color(0x80FFD98A), 1.3));
  }

  @override
  bool shouldRepaint(_SobanPainter oldDelegate) => false;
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
