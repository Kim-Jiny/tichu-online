import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'scenic_lobby.dart' show scenicDock;
import 'scenic_table.dart' show scenicGold, scenicTeamUs, scenicTeamThem;

enum TichuFxKind {
  /// 스몰·라지 티츄 선언
  declareSmall,
  declareLarge,

  /// 선언한 사람이 1등으로 털었다
  tichuSuccess,

  /// 선언했는데 다른 사람이 먼저 털었다
  tichuFail,

  /// 한 팀이 1·2등을 차지했다
  oneTwo,

  /// 누군가 패를 다 털었다
  finished,
}

class TichuFxEvent {
  TichuFxEvent({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle,
    this.score,
    this.large = false,
  });

  /// 라지 티츄 성공·실패 — 연출을 한 단계 더 크게.
  final bool large;
  final int id;
  final TichuFxKind kind;
  final String title;
  final String? subtitle;
  final String? score;
}

extension _Cue on TichuFxKind {
  int get milliseconds => switch (this) {
    TichuFxKind.declareSmall => 1550,
    TichuFxKind.declareLarge => 1850,
    TichuFxKind.tichuSuccess || TichuFxKind.oneTwo => 2350,
    TichuFxKind.tichuFail => 2100,
    TichuFxKind.finished => 1350,
  };

  Color get accent => switch (this) {
    TichuFxKind.declareSmall => Cartoon.blue,
    TichuFxKind.declareLarge => Cartoon.orange,
    TichuFxKind.tichuFail => scenicTeamThem,
    TichuFxKind.oneTwo => Cartoon.green,
    TichuFxKind.tichuSuccess => scenicGold,
    TichuFxKind.finished => scenicTeamUs,
  };
}

/// One keyed timeline per event. Scale the whole group to the available space
/// so simultaneous calls can't paint their titles over one another.
class TichuFxLayer extends StatelessWidget {
  const TichuFxLayer({super.key, required this.events, required this.onDone});
  final List<TichuFxEvent> events;
  final ValueChanged<int> onDone;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const SizedBox.shrink();
    final compact = events.length > 2;
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: Align(
          alignment: const Alignment(0, -0.34),
          child: FractionallySizedBox(
            heightFactor: .72,
            widthFactor: 1,
            child: FittedBox(
              alignment: const Alignment(0, -.34),
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final event in events)
                    _Timeline(
                      key: ValueKey(event.id),
                      event: event,
                      compact: compact,
                      onDone: onDone,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Timeline extends StatefulWidget {
  const _Timeline({
    super.key,
    required this.event,
    required this.compact,
    required this.onDone,
  });
  final TichuFxEvent event;
  final bool compact;
  final ValueChanged<int> onDone;
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline>
    with SingleTickerProviderStateMixin {
  late final AnimationController clock;
  @override
  void initState() {
    super.initState();
    // Reduced motion still needs the full reading time.
    clock =
        AnimationController(
            vsync: this,
            animationBehavior: AnimationBehavior.preserve,
            duration: Duration(milliseconds: widget.event.kind.milliseconds),
          )
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed) {
              widget.onDone(widget.event.id);
            }
          })
          ..forward();
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final still = MediaQuery.disableAnimationsOf(context);
    Widget frame(double t) => _Frame(event: e, t: t, compact: widget.compact);
    return RepaintBoundary(
      child: still
          ? frame(.6)
          : AnimatedBuilder(
              animation: clock,
              builder: (_, _) => frame(clock.value),
            ),
    );
  }
}

/// Persistent match headline. The score panel stays still during the impact.
class TichuMatchHeadline extends StatelessWidget {
  const TichuMatchHeadline({super.key, required this.won, required this.title});
  final bool won;
  final String title;
  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final event = TichuFxEvent(
      id: 0,
      kind: won ? TichuFxKind.tichuSuccess : TichuFxKind.tichuFail,
      title: title,
      large: true,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(won),
        tween: Tween(begin: still ? 1.0 : 0.0, end: 1.0),
        duration: const Duration(milliseconds: 1350),
        builder: (_, t, _) =>
            _Frame(event: event, t: still ? 1 : t, permanent: true),
      ),
    );
  }
}

double _phase(double t, double start, double end) =>
    ((t - start) / (end - start)).clamp(0.0, 1.0);

class _Frame extends StatelessWidget {
  const _Frame({
    required this.event,
    required this.t,
    this.compact = false,
    this.permanent = false,
  });
  final TichuFxEvent event;
  final double t;
  final bool compact, permanent;
  @override
  Widget build(BuildContext context) {
    final kind = event.kind;
    final fail = kind == TichuFxKind.tichuFail;
    final small = kind == TichuFxKind.declareSmall;
    final large = kind == TichuFxKind.declareLarge || event.large;
    final finish = kind == TichuFxKind.finished;
    final enter = Curves.easeOutCubic.transform(_phase(t, 0, .17));
    final leave = permanent
        ? 0.0
        : Curves.easeInCubic.transform(_phase(t, .80, 1));
    final kick = math.sin(math.pi * _phase(t, .065, .24));
    final scale = small
        ? 1.0
        : 0.82 + .18 * enter + kick * (large ? .09 : .045);
    final size = finish
        ? TypeScale.headline
        : large
        ? 40.0
        : TypeScale.score;
    final h = finish
        ? 54.0
        : compact
        ? 86.0
        : 118.0;
    final accent = kind.accent;
    final shadow = BoxShadow(color: Cartoon.ink, offset: const Offset(0, 1));
    final title = Cartoon.outlinedText(
      event.title,
      size: size,
      strokeWidth: size * 0.06,
      stroke: scenicDock,
      fill: kind == TichuFxKind.tichuSuccess ? scenicGold : Colors.white,
      maxLines: 1,
    );
    return SizedBox(
      width: 390,
      height: h,
      child: Opacity(
        opacity: _phase(t, 0, .055) * (1 - leave),
        child: CustomPaint(
          painter: _Impact(kind, t, large, compact || finish),
          child: Center(
            child: Transform.translate(
              offset: Offset(
                small ? -65 * (1 - enter) : 0,
                fail ? -22 * (1 - enter) + 6 * kick + 14 * leave : -12 * leave,
              ),
              child: Transform.scale(
                scale: scale,
                child: SizedBox(
                  width: 310,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        title,
                        if (event.subtitle != null || event.score != null) ...[
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (event.subtitle != null)
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 214,
                                  ),
                                  child: Text(
                                    event.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Cartoon.userText(
                                      size: TypeScale.title,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              if (event.score != null)
                                Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent,
                                    borderRadius: BorderRadius.circular(7),
                                    boxShadow: [shadow],
                                  ),
                                  child: Text(
                                    event.score!,
                                    style: Cartoon.text(
                                      size: TypeScale.title,
                                      color: scenicDock,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draw at a fixed logical width. Center stays dark for the localized type;
/// motion lives on the edges, outside the name and score.
class _Impact extends CustomPainter {
  const _Impact(this.kind, this.t, this.large, this.compact);
  final TichuFxKind kind;
  final double t;
  final bool large, compact;
  @override
  void paint(Canvas c, Size size) {
    final w = size.width / 2;
    final h = size.height / 2;
    c.translate(w, h);
    final p = Paint();
    final accent = kind.accent;
    final fail = kind == TichuFxKind.tichuFail;
    final flame = kind == TichuFxKind.declareLarge;
    final small = kind == TichuFxKind.declareSmall;
    final finished = kind == TichuFxKind.finished;
    final edge = flame ? Cartoon.red : accent;
    final night = Color.lerp(scenicDock, Colors.black, .55)!;
    final base = Color.lerp(night, edge, fail ? .18 : .44)!;
    final half = h * (compact ? .88 : .75);
    final spread = Curves.easeOutCubic.transform(_phase(t, 0, .16));
    final bounds = Rect.fromLTRB(-w, -half, w, half);
    c.save();
    c.scale(spread.clamp(.01, 1.0), 1);
    p.shader = LinearGradient(
      colors: [
        base.withValues(alpha: 0),
        base.withValues(alpha: .97),
        night,
        base.withValues(alpha: .97),
        base.withValues(alpha: 0),
      ],
      stops: const [0, .18, .5, .82, 1],
    ).createShader(bounds);
    c.drawRect(bounds, p);
    p.shader = null;
    for (final side in [-1.0, 1.0]) {
      final y = side * half;
      final line = Rect.fromLTRB(-w, y - 1, w, y + 1);
      p.shader = LinearGradient(
        colors: [
          edge.withValues(alpha: 0),
          edge,
          Colors.white,
          edge,
          edge.withValues(alpha: 0),
        ],
      ).createShader(line);
      c.drawRect(line, p);
      p.shader = null;
      _diamond(c, p, Offset(side * 153, 0), 5, accent);
      _diamond(c, p, Offset(side * 164, 0), 2, Colors.white);
    }
    c.restore();
    if (finished) return;
    if (compact) c.clipRect(Rect.fromLTRB(-w, -h, w, h));
    final impact = _phase(t, .055, .91);
    if (impact <= 0 || impact >= 1) return;
    final fade = _phase(impact, 0, .08) * (1 - _phase(impact, .54, 1));
    if (fail) {
      _fracture(c, p, impact, half, fade);
    } else if (small) {
      // Two opposing blue streaks sweep along the top and bottom cuts.
      for (final side in [-1.0, 1.0]) {
        final x = side * (360 * impact - 180);
        final arc = Paint()
          ..shader = LinearGradient(
            colors: [
              accent.withValues(alpha: 0),
              accent.withValues(alpha: fade),
              scenicTeamUs.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(x - 140, -half, 280, half * 2));
        c.drawPath(
          Path()
            ..moveTo(-w, side * half)
            ..quadraticBezierTo(x, side * (half + 38), w, side * half)
            ..quadraticBezierTo(x, side * (half + 28), -w, side * half),
          arc,
        );
        final y = side * half;
        final trail = Path()
          ..moveTo(x, y - 2)
          ..lineTo(x - side * 110, y + side * 8)
          ..lineTo(x, y + 2)
          ..close();
        p.shader = LinearGradient(
          begin: Alignment(-side, 0),
          end: Alignment(side, 0),
          colors: [
            accent.withValues(alpha: 0),
            Colors.white.withValues(alpha: fade),
          ],
        ).createShader(trail.getBounds());
        c.drawPath(trail, p);
        p.shader = null;
        _diamond(c, p, Offset(x, y), 9 * fade, Colors.white);
      }
    } else {
      final wave = Curves.easeOutCubic.transform(_phase(impact, 0, .55));
      if (wave < 1) {
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1 - wave) * 5
          ..color = accent.withValues(alpha: (1 - wave) * .8);
        c.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: 140 + 260 * wave,
            height: 2 * half + wave * 90,
          ),
          p,
        );
        p.style = PaintingStyle.fill;
      }
      if (!flame) {
        // Alternating shafts of light open away from the text.
        for (final side in [-1.0, 1.0]) {
          c.save();
          c.scale(1, side);
          c.translate(0, half);
          final light = Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                accent.withValues(alpha: .72 * fade),
                accent.withValues(alpha: 0),
              ],
            ).createShader(const Rect.fromLTWH(-195, 0, 390, 68));
          for (int i = -9; i <= 9; i++) {
            final x = i * 15.0;
            final reach = (36 + 30 * math.cos(i * 5 + t * 3)) * wave;
            final dx = x * (1 + reach / 115);
            c.drawPath(
              Path()
                ..moveTo(x - 1, 0)
                ..lineTo(dx - 7, reach)
                ..lineTo(dx + 7, reach)
                ..lineTo(x + 1, 0)
                ..close(),
              light,
            );
          }
          c.restore();
        }
      } else {
        p.color = Colors.white;
        for (int i = 0; i < 16; i++) {
          final x = (i - 7.5) * 21;
          final height = (31 + 17 * math.sin(i * 4 + t * 21)) * fade;
          final y = -half;
          final flamePath = Path()
            ..moveTo(x - 14, y)
            ..cubicTo(
              x - 13,
              y - height * .45,
              x + 4,
              y - height * .46,
              x - 8,
              y - height,
            )
            ..cubicTo(
              x + 12,
              y - height * .63,
              x + 3,
              y - height * .3,
              x + 14,
              y,
            )
            ..close();
          p.shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              scenicGold.withValues(alpha: fade),
              Cartoon.orange.withValues(alpha: .95 * fade),
              Cartoon.red.withValues(alpha: .45 * fade),
            ],
          ).createShader(flamePath.getBounds());
          c.drawPath(flamePath, p);
        }
        p.shader = null;
      }
    }

    // Deterministic stagger keeps particles on the same path between frames.
    final count = small
        ? 14
        : large
        ? 42
        : 28;
    for (int i = 0; i < count; i++) {
      final u = _phase(impact, (i * 13 % 17) * .018, 1);
      if (u <= 0) continue;
      final side = i.isEven ? -1.0 : 1.0;
      final spread = 1 - math.pow(1 - u, 3).toDouble();
      final x = side * (22 + (i * 73 % 153)) * (.65 + .35 * spread);
      final distance = (12 + i * 37 % 56) * (large ? 1.1 : .76);
      final y = fail
          ? half + distance * u * u
          : flame
          ? -half - distance * u
          : ((i ~/ 2).isEven ? -1 : 1) * (half + distance * spread);
      final r = (flame ? 2.5 : 3 + i % 5) * math.sin(math.pi * u);
      final color = (i % 3 == 0 ? Colors.white : accent).withValues(
        alpha: fade,
      );
      if (fail) {
        c.save();
        c.translate(x, y);
        c.rotate(i + u * 4);
        p.color = color;
        c.drawPath(
          Path()
            ..moveTo(-r, 0)
            ..lineTo(0, -1.8 * r)
            ..lineTo(.7 * r, r)
            ..close(),
          p,
        );
        c.restore();
      } else {
        _diamond(c, p, Offset(x, y), r, color);
      }
    }
  }

  void _fracture(Canvas c, Paint p, double u, double half, double fade) {
    final length = Curves.easeOut.transform(_phase(u, 0, .18));
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side * length, side * length);
      c.translate(134, half);
      p
        ..color = scenicTeamThem.withValues(alpha: fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;
      c.drawPath(
        Path()
          ..moveTo(-18, 0)
          ..lineTo(9, -9)
          ..lineTo(0, -17)
          ..lineTo(30, -31)
          ..lineTo(19, -39)
          ..lineTo(42, -65)
          ..moveTo(30, -31)
          ..lineTo(44, -27)
          ..lineTo(51, -32)
          ..moveTo(0, -17)
          ..lineTo(-10, -22)
          ..lineTo(-8, -27)
          ..moveTo(9, -9)
          ..lineTo(27, 10)
          ..lineTo(26, 17)
          ..lineTo(50, 30),
        p,
      );
      p.style = PaintingStyle.fill;
      c.restore();
    }
  }

  void _diamond(Canvas c, Paint p, Offset point, double r, Color color) {
    final x = point.dx, y = point.dy;
    p.color = color;
    c.drawPath(
      Path()
        ..moveTo(x, y - r * 1.45)
        ..quadraticBezierTo(x, y, x + r, y)
        ..quadraticBezierTo(x, y, x, y + r * 1.45)
        ..quadraticBezierTo(x, y, x - r, y)
        ..quadraticBezierTo(x, y, x, y - r * 1.45)
        ..close(),
      p,
    );
  }

  @override
  bool shouldRepaint(_Impact old) =>
      old.t != t ||
      old.kind != kind ||
      old.large != large ||
      old.compact != compact;
}
