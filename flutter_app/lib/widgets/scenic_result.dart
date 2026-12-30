import '../theme/type_scale.dart';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import 'scenic_lobby.dart' show scenicHudInk;
import 'scenic_table.dart';

/// One player's line on the result screen.
class ResultRow {
  const ResultRow({
    required this.name,
    required this.avatar,
    required this.mine,
    this.rankLabel,
    this.tichuLabel,
    this.tichuSucceeded = false,
    this.score,
    this.scoreIcon,
  });

  final String name;
  final Widget avatar;

  /// On the viewer's team.
  final bool mine;
  final String? rankLabel;
  final String? tichuLabel;
  final bool tichuSucceeded;

  /// Free-for-all games show each player's own score.
  final String? score;
  final IconData? scoreIcon;
}

/// Full-screen result of a round or a whole game, over the blurred table.
class ScenicResult extends StatelessWidget {
  const ScenicResult({
    super.key,
    required this.title,
    required this.footer,
    this.usLabel = '',
    this.themLabel = '',
    this.us,
    this.them,
    required this.rows,
    this.roundLabel,
    this.roundUs,
    this.roundThem,
    this.won = false,
    this.gameOver = false,
    this.headline,
    this.extra,
  });

  final String title;
  final String footer;
  final String usLabel;
  final String themLabel;

  /// Team totals. Null in free-for-all games.
  final int? us;
  final int? them;
  final List<ResultRow> rows;
  final String? roundLabel;
  final int? roundUs;
  final int? roundThem;

  /// The viewer's team won the game: the dragon and the rays come out.
  final bool won;
  final bool gameOver;
  final Widget? headline;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dragon = math.min(size.height * 0.24, 210.0);
    final still = MediaQuery.disableAnimationsOf(context);
    // The dim reaches past the safe area even when a screen places this
    // inside one; the content below stays within it.
    final view = View.of(context);
    final safe = EdgeInsets.fromViewPadding(
      view.padding,
      view.devicePixelRatio,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -safe.left,
          top: -safe.top,
          right: -safe.right,
          bottom: -safe.bottom,
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: ColoredBox(
                color: Cartoon.popupGlass(const Color(0xD11A0F2B)),
              ),
            ),
          ),
        ),
        if (won)
          Positioned.fill(
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: still ? 1 : 0, end: 1),
                duration: const Duration(milliseconds: 2800),
                curve: Curves.easeOutCubic,
                builder: (_, t, _) => CustomPaint(painter: _Rays(t)),
              ),
            ),
          ),
        Positioned.fill(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (headline == null && gameOver && won)
                        Image.asset(
                          'assets/dragon_full.webp',
                          height: dragon,
                          excludeFromSemantics: true,
                        ),
                      headline ?? _ribbon(),
                      const SizedBox(height: 14),
                      if (us != null && them != null) _scores(still),
                      if (roundLabel != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          '$roundLabel  $roundUs : $roundThem',
                          style: Cartoon.text(
                            size: TypeScale.bodyLarge,
                            color: scenicHudInk.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      for (final row in rows) _line(row),
                      if (extra != null) ...[const SizedBox(height: 4), extra!],
                      const SizedBox(height: 12),
                      Text(
                        footer,
                        textAlign: TextAlign.center,
                        style: Cartoon.text(
                          size: TypeScale.body,
                          color: scenicHudInk.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _ribbon() {
    final bright = won || !gameOver;
    return ClipPath(
      clipper: const _RibbonClipper(),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.fromLTRB(28, 10, 28, 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: bright
                ? const [Color(0xFFF0622E), Color(0xFFB92E14)]
                : const [Color(0xFF66598A), Color(0xFF40355F)],
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            title,
            maxLines: 1,
            style: Cartoon.text(size: TypeScale.display, color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _scores(bool still) {
    Widget side(String label, int score, Color color, double size) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: Cartoon.text(size: TypeScale.body, color: scenicHudInk),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(
              begin: still ? score.toDouble() : 0,
              end: score.toDouble(),
            ),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${v.round()}',
                style: Cartoon.text(size: size, color: color, height: 1.15),
              ),
            ),
          ),
        ],
      ),
    );
    final us = this.us!;
    final them = this.them!;
    final ahead = us >= them;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        side(
          usLabel,
          us,
          gameOver && ahead ? scenicGold : scenicTeamUs,
          ahead ? TypeScale.hero : TypeScale.score,
        ),
        side(
          themLabel,
          them,
          gameOver && !ahead ? scenicGold : scenicTeamThem,
          ahead ? TypeScale.score : TypeScale.hero,
        ),
      ],
    );
  }

  Widget _line(ResultRow row) {
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
      decoration: BoxDecoration(
        color: row.mine ? const Color(0x33FFD86B) : const Color(0x1FFFFFFF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: row.mine ? const Color(0x99FFD86B) : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          row.avatar,
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              row.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cartoon.userText(
                size: TypeScale.bodyLarge,
                color: scenicHudInk,
                weight: FontWeight.w800,
              ),
            ),
          ),
          if (row.tichuLabel != null) ...[
            Text(
              row.tichuLabel!,
              style: Cartoon.text(
                size: TypeScale.body,
                color: row.tichuSucceeded ? scenicGold : scenicTeamThem,
              ),
            ),
            Icon(
              row.tichuSucceeded ? Icons.check_rounded : Icons.close_rounded,
              size: 16,
              color: row.tichuSucceeded ? scenicGold : scenicTeamThem,
            ),
            const SizedBox(width: 8),
          ],
          if (row.rankLabel != null)
            Text(
              row.rankLabel!,
              style: Cartoon.text(
                size: TypeScale.bodyLarge,
                color: scenicHudInk,
              ),
            ),
          if (row.score != null) ...[
            const SizedBox(width: 12),
            if (row.scoreIcon != null) ...[
              Icon(row.scoreIcon, size: 16, color: scenicTeamThem),
              const SizedBox(width: 3),
            ],
            Text(
              row.score!,
              style: Cartoon.text(size: TypeScale.headline, color: scenicGold),
            ),
          ],
        ],
      ),
    );
  }
}

class _RibbonClipper extends CustomClipper<Path> {
  const _RibbonClipper();

  @override
  Path getClip(Size size) {
    const notch = 16.0;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width - notch, size.height / 2)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..lineTo(notch, size.height / 2)
      ..close();
  }

  @override
  bool shouldReclip(_RibbonClipper oldClipper) => false;
}

/// Light fanning out from behind the dragon; turns a little as it appears.
class _Rays extends CustomPainter {
  const _Rays(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.24);
    final radius = size.height;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          Color.fromRGBO(255, 216, 107, 0.34 * t),
          const Color(0x00FFD86B),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 0.6));
    const count = 14;
    const step = math.pi * 2 / count;
    for (var i = 0; i < count; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * step + t * 0.35,
        step / 2,
        true,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Rays oldDelegate) => oldDelegate.t != t;
}
