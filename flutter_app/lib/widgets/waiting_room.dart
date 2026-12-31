import 'dart:ui' show ImageFilter;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/app_assets_service.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'host_crown.dart';
import 'scenic_lobby.dart' show scenicHudInk;
import 'scenic_table.dart';
import 'seat_chat_bubble.dart';

/// Pieces of the waiting room: the table people gather round, the collapsed
/// chat line, the buttons under it and the sheets that open from a seat.
///
/// Everything here draws what it is told. Who may do what lives in the screen.

/// Behind the waiting room: the operator's art, sharp, under a light veil.
/// A theme colours the popups, not this.
class WaitingRoomBackground extends StatelessWidget {
  const WaitingRoomBackground({super.key, required this.image});

  final ImageProvider image;

  @override
  Widget build(BuildContext context) {
    Widget picture(ImageProvider provider) => Image(
      image: provider,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => provider is AssetImage
          ? const ColoredBox(color: Color(0xFF2B1D3B))
          : picture(AppAssetsService.bundledBackground()),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        picture(image),
        const ColoredBox(color: Color(0x57160C26)),
      ],
    );
  }
}

enum SeatSide { none, us, them }

/// One place at the table.
class WaitingSeatData {
  const WaitingSeatData({
    required this.id,
    required this.label,
    required this.onTap,
    this.empty = false,
    this.locked = false,
    this.side = SeatSide.none,
    this.avatar,
    this.corner,
    this.title,
    this.plate,
    this.plateInk,
    this.host = false,
    this.ready = false,
    this.disconnected = false,
    this.blockedUser = false,
    this.tag,
    this.rating,
    this.bubble,
    this.bubbleStyle,
  });

  /// Changes when someone else takes the seat, which replays the pop-in.
  final String id;
  final String label;
  final VoidCallback? onTap;
  final bool empty;
  final bool locked;
  final SeatSide side;

  /// Built at the size the table hands out.
  final Widget Function(double size)? avatar;

  /// On the avatar's top right corner: the level.
  final Widget? corner;
  final Widget? title;

  /// The equipped banner, painted on the name plate, and the ink that reads
  /// on it.
  final Gradient? plate;
  final Color? plateInk;
  final bool host;
  final bool ready;
  final bool disconnected;
  final bool blockedUser;
  final String? tag;
  final int? rating;
  final String? bubble;
  final String? bubbleStyle;
}

/// The seats round a ring of lantern light, the first one at the bottom and the rest in turn
/// order, the same way round as the game board.
class WaitingTable extends StatelessWidget {
  const WaitingTable({
    super.key,
    required this.seats,
    required this.center,
    this.readyLabel = '',
    this.chatOpen = false,
    this.enlarge = false,
  });

  final List<WaitingSeatData> seats;
  final Widget center;
  final String readyLabel;
  final bool chatOpen;

  /// Grow into the room a computer screen has, not only shrink to fit.
  final bool enlarge;

  @override
  Widget build(BuildContext context) {
    final count = seats.length;
    final crowded = count > 6;
    final avatar = crowded ? 52.0 : 64.0;
    // A computer has room for a whole nickname.
    // Larger text gets a wider nameplate along with it.
    final grown = enlarge
        ? MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3)
        : 1.0;
    final seatWidth = ((crowded ? 84.0 : 104.0) + (enlarge ? 44 : 0)) * grown;
    // Avatar, name plate and, at a roomy table, a title above the plate.
    final seatHeight = avatar + (crowded ? 28.0 : 46.0);
    // Below this the seats would run into each other, so the whole table is
    // scaled down instead.
    final minHeight = crowded ? 500.0 : 390.0;

    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth, enlarge ? 480.0 * grown : 420.0);
        // Capped so a tall phone keeps a round table, not a long one.
        final height = box.maxHeight.clamp(minHeight, crowded ? 540.0 : 450.0);
        final cx = width / 2;
        final rx = cx - seatWidth / 2 - 2;
        final top = avatar / 2 + 12;
        final bottom = height - (seatHeight - avatar / 2) - 4;
        final cy = (top + bottom) / 2;
        final ry = (bottom - top) / 2;

        Offset at(int i) {
          final angle = 2 * math.pi * i / count;
          final sin = math.sin(angle);
          // A crowded ring is squared off a little so neighbours at the top
          // and bottom do not sit on each other.
          final x = crowded
              ? sin.sign * math.pow(sin.abs(), 0.8).toDouble()
              : sin;
          return Offset(cx + rx * x, cy + ry * math.cos(angle));
        }

        return Center(
          child: SizedBox(
            width: enlarge ? math.min(box.maxWidth, width * 1.2) : null,
            height: enlarge ? math.min(box.maxHeight, height * 1.2) : null,
            child: FittedBox(
              fit: enlarge ? BoxFit.contain : BoxFit.scaleDown,
              child: SizedBox(
                width: width,
                height: height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: seatWidth / 2 + 4,
                      right: seatWidth / 2 + 4,
                      top: top + 4,
                      bottom: height - bottom + 4,
                      child: const CustomPaint(painter: _LanternRing()),
                    ),
                    Positioned(
                      left: seatWidth + 4,
                      right: seatWidth + 4,
                      top: top + avatar,
                      bottom: height - bottom + avatar / 2,
                      child: LayoutBuilder(
                        builder: (_, c) => Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            // The width is kept so that what is inside can
                            // wrap; only an overflow in height shrinks it.
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: c.maxWidth),
                              child: center,
                            ),
                          ),
                        ),
                      ),
                    ),
                    for (var i = 0; i < count; i++)
                      Positioned(
                        key: ValueKey('waiting-seat-$i'),
                        left: at(i).dx - seatWidth / 2,
                        top: at(i).dy - avatar / 2,
                        width: seatWidth,
                        child: _Seat(
                          key: ValueKey('${i}_${seats[i].id}'),
                          data: seats[i],
                          avatarSize: avatar,
                          readyLabel: readyLabel,
                          showTitle: !crowded,
                          chatOpen: chatOpen,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// No furniture in the waiting room, so the art stays in view: a pool of shade
/// for the writing and a thin gold ring to sit round.
class _LanternRing extends CustomPainter {
  const _LanternRing();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawOval(
      rect,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xB31E1234), Color(0x801E1234), Color(0x331E1234)],
          stops: [0, 0.7, 1],
        ).createShader(rect),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0xB3FFD98A);
    canvas.drawOval(rect, ring);
    canvas.drawOval(
      rect.deflate(8),
      ring
        ..strokeWidth = 1
        ..color = const Color(0x40FFD98A),
    );
  }

  @override
  bool shouldRepaint(_LanternRing oldDelegate) => false;
}

class _Seat extends StatelessWidget {
  const _Seat({
    super.key,
    required this.data,
    required this.avatarSize,
    required this.readyLabel,
    required this.showTitle,
    required this.chatOpen,
  });

  final WaitingSeatData data;
  final double avatarSize;
  final String readyLabel;
  final bool showTitle;
  final bool chatOpen;

  @override
  Widget build(BuildContext context) {
    final ring = switch (data.side) {
      SeatSide.us => scenicTeamUs,
      SeatSide.them => scenicTeamThem,
      SeatSide.none => Colors.white,
    };
    final radius = BorderRadius.circular(avatarSize * 0.34);
    final face = data.empty
        ? CustomPaint(
            foregroundPainter: _DashedBox(radius: avatarSize * 0.34),
            child: Container(
              width: avatarSize,
              height: avatarSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0x9E201630),
                borderRadius: radius,
              ),
              child: Icon(
                data.locked ? Icons.lock_rounded : Icons.add_rounded,
                size: avatarSize * (data.locked ? 0.38 : 0.5),
                color: scenicHudInk,
              ),
            ),
          )
        : Container(
            width: avatarSize,
            height: avatarSize,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: ring,
              borderRadius: radius,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 12,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(avatarSize * 0.3),
              child: ColoredBox(
                color: const Color(0xFFFFEBC8),
                child: data.avatar?.call(avatarSize - 6),
              ),
            ),
          );

    final ink = data.plateInk ?? scenicHudInk;
    final plate = Container(
      key: const ValueKey('waiting-seat-plate'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      decoration: BoxDecoration(
        color: data.plate == null ? const Color(0xD9201630) : null,
        gradient: data.plate,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (data.disconnected)
            const Padding(
              padding: EdgeInsets.only(right: 3),
              child: Icon(Icons.wifi_off, size: 12, color: Color(0xFFFF8A65)),
            ),
          if (data.blockedUser)
            const Padding(
              padding: EdgeInsets.only(right: 3),
              child: Icon(Icons.block, size: 12, color: Color(0xFFE57373)),
            ),
          Flexible(
            child: data.empty
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      data.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Cartoon.userText(
                        size: TypeScale.body,
                        weight: data.empty ? FontWeight.w700 : FontWeight.w900,
                        color: data.empty
                            ? const Color(0xFFD9CCE6)
                            : data.disconnected
                            ? const Color(0xFFBBAAAA)
                            : ink,
                      ),
                    ),
                  )
                : Text(
                    data.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cartoon.userText(
                      size: TypeScale.body,
                      weight: data.empty ? FontWeight.w700 : FontWeight.w900,
                      color: data.empty
                          ? const Color(0xFFD9CCE6)
                          : data.disconnected
                          ? const Color(0xFFBBAAAA)
                          : ink,
                    ),
                  ),
          ),
        ],
      ),
    );

    final badge = [
      if (data.tag != null) data.tag!,
      if (data.rating != null) '${data.rating}',
    ].join(' · ');

    final seat = Semantics(
      button: data.onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: data.onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                face,
                if (data.corner != null)
                  Positioned(right: -6, top: -6, child: data.corner!),
                if (data.host)
                  const Positioned(
                    left: -8,
                    top: -11,
                    child: HostCrown(size: 22),
                  ),
                if (data.ready)
                  Positioned(
                    right: -10,
                    bottom: -5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2C9D63),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Text(
                        readyLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: TypeScale.micro,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                if (badge.isNotEmpty)
                  Positioned(
                    left: -10,
                    bottom: -5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFE9B8),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        badge,
                        style: const TextStyle(
                          color: Color(0xFF8A4A08),
                          fontSize: TypeScale.micro,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (showTitle && data.title != null)
              SizedBox(
                height: 17,
                // Titles are drawn light here, so they get a dark ground of
                // their own over the art.
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: scenicGlass,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: FittedBox(fit: BoxFit.scaleDown, child: data.title),
                ),
              ),
            plate,
          ],
        ),
      ),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.92 + 0.08 * v, child: child),
      ),
      child: SeatBubbleAnchor(
        text: data.bubble,
        styleKey: data.bubbleStyle,
        suppressed: chatOpen,
        child: seat,
      ),
    );
  }
}

class _DashedBox extends CustomPainter {
  const _DashedBox({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = const Color(0xB3FFE6BE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBox old) => old.radius != radius;
}

/// A small dark pill for a line of text on the felt or under it.
class WaitingPill extends StatelessWidget {
  const WaitingPill({
    super.key,
    required this.label,
    this.color = scenicHudInk,
    this.icon,
    this.background = scenicGlass,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Cartoon.userText(
              size: TypeScale.caption,
              weight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Fixed or random teams. Null callbacks make it a read-only label.
class WaitingTeamToggle extends StatelessWidget {
  const WaitingTeamToggle({
    super.key,
    required this.fixedLabel,
    required this.randomLabel,
    required this.random,
    this.onChanged,
  });

  final String fixedLabel;
  final String randomLabel;
  final bool random;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    Widget segment(String label, bool value) {
      final on = random == value;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: on ? null : () => onChanged!(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: on ? const Color(0xFFFFF4DF) : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: Cartoon.userText(
                size: TypeScale.body,
                weight: FontWeight.w900,
                color: on ? const Color(0xFF3A2A40) : const Color(0xFFE9DFF2),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0x47000000),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        children: onChanged == null
            ? [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    random ? randomLabel : fixedLabel,
                    style: Cartoon.userText(
                      size: TypeScale.body,
                      weight: FontWeight.w900,
                      color: const Color(0xFFE9DFF2),
                    ),
                  ),
                ),
              ]
            : [segment(fixedLabel, false), segment(randomLabel, true)],
      ),
    );
  }
}

/// Both states of the waiting room chat are this see-through, so opening it
/// reads as one pane growing rather than a window appearing.
const waitingChatGlass = Color(0x8C201630);

/// The chat strip at rest, stretching upwards into the full chat when opened.
/// Its bottom edge stays where the strip was.
class WaitingChatDrawer extends StatelessWidget {
  const WaitingChatDrawer({
    super.key,
    required this.open,
    required this.openHeight,
    required this.strip,
    required this.panel,
  });

  /// The strip's height at rest, and where the panel starts growing from.
  static const double restHeight = 56;

  final bool open;
  final double openHeight;
  final Widget strip;
  final Widget panel;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: open ? 1 : 0),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        if (t == 0) return strip;
        return Container(
          height: restHeight + (openHeight - restHeight) * t,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: waitingChatGlass,
            borderRadius: BorderRadius.circular(20),
          ),
          // Frosted: the room stays visible, but its faces and numbers no
          // longer compete with the writing. Laid out at full height and
          // clipped, so nothing squashes while the pane is on its way up.
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
            child: OverflowBox(
              alignment: Alignment.bottomCenter,
              minHeight: openHeight,
              maxHeight: openHeight,
              child: panel,
            ),
          ),
        );
      },
    );
  }
}

/// The open chat: a header that folds it away, then the messages and input.
class WaitingChatPanel extends StatelessWidget {
  const WaitingChatPanel({
    super.key,
    required this.title,
    this.onClose,
    required this.body,
    this.banner,
  });

  final String title;

  /// Null when the panel stays open: no arrow to fold it.
  final VoidCallback? onClose;
  final Widget body;

  /// Pinned under the header: who is watching.
  final Widget? banner;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: scenicGlassEdge.withValues(alpha: 0.25),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: Cartoon.text(
                          size: TypeScale.bodyLarge,
                          color: scenicGold,
                        ),
                      ),
                    ),
                    if (onClose != null)
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: scenicHudInk,
                      ),
                  ],
                ),
              ),
            ),
          ),
          ?banner,
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// The last two chat lines. Tapping opens the full chat.
class WaitingChatStrip extends StatelessWidget {
  const WaitingChatStrip({
    super.key,
    required this.lines,
    required this.placeholder,
    required this.unread,
    required this.onTap,
  });

  /// Oldest first; an empty sender is a system line.
  final List<({String sender, String message})> lines;
  final String placeholder;
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = Cartoon.userText(
      size: TypeScale.body,
      weight: FontWeight.w600,
      color: scenicHudInk,
      height: 1.5,
    );
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: waitingChatGlass,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (lines.isEmpty)
                      Text(
                        placeholder,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style.copyWith(
                          color: scenicHudInk.withValues(alpha: 0.7),
                        ),
                      ),
                    for (final line in lines)
                      Text.rich(
                        TextSpan(
                          children: [
                            if (line.sender.isNotEmpty)
                              TextSpan(
                                text: '${line.sender}  ',
                                style: const TextStyle(
                                  color: scenicGold,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            TextSpan(text: line.message),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                  ],
                ),
              ),
              if (unread > 0)
                Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8562A),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: TypeScale.caption,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              const Icon(Icons.keyboard_arrow_up_rounded, color: scenicHudInk),
            ],
          ),
        ),
      ),
    );
  }
}

enum WaitingButtonKind { primary, plain, ready, waiting }

/// The buttons along the bottom of the room.
class WaitingButton extends StatelessWidget {
  const WaitingButton({
    super.key,
    required this.label,
    required this.onTap,
    this.kind = WaitingButtonKind.primary,
    this.icon,
  });

  final String label;
  final VoidCallback? onTap;
  final WaitingButtonKind kind;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (colors, ink, shadow) = switch (kind) {
      WaitingButtonKind.primary => (
        const [Color(0xFFFF8B4A), Color(0xFFE24A1F)],
        Colors.white,
        const Color(0x8C78280A),
      ),
      WaitingButtonKind.plain => (
        const [Color(0xFFFFF4DF), Color(0xFFFFF4DF)],
        const Color(0xFF3A2A40),
        const Color(0x59000000),
      ),
      WaitingButtonKind.ready => (
        const [Color(0xFF3FBF7B), Color(0xFF24915A)],
        Colors.white,
        const Color(0x8C0F4A2C),
      ),
      WaitingButtonKind.waiting => (
        const [Color(0xB3201630), Color(0xB3201630)],
        const Color(0xFFE9DFF2),
        Colors.transparent,
      ),
    };
    final button = Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
        boxShadow: [BoxShadow(color: shadow, offset: const Offset(0, 4))],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 22, color: ink),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: Cartoon.userText(
                size: kind == WaitingButtonKind.waiting
                    ? TypeScale.bodyLarge
                    : TypeScale.title,
                weight: FontWeight.w900,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: CartoonPressable(scale: 0.96, onTap: onTap, child: button),
    );
  }
}

/// The paper sheet that rises for a seat or for filling with bots.
class WaitingSheet extends StatelessWidget {
  const WaitingSheet({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Cartoon.popupPaper,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Cartoon.userText(
                        size: TypeScale.headline,
                        weight: FontWeight.w900,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: Cartoon.userText(
                          size: TypeScale.body,
                          color: Cartoon.ink.withValues(alpha: 0.7),
                        ),
                      ),
                  ],
                ),
              ),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// One choice in a [WaitingSheet].
class WaitingSheetRow extends StatelessWidget {
  const WaitingSheetRow({
    super.key,
    required this.title,
    this.hint,
    this.onTap,
    this.trailing,
    this.danger = false,
  });

  final String title;
  final String? hint;
  final VoidCallback? onTap;

  /// Sits under the text, for choices that need a second tap target.
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Cartoon.popupCard,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Cartoon.userText(
                          size: TypeScale.bodyLarge,
                          weight: FontWeight.w900,
                          color: danger
                              ? Cartoon.onSurface(const Color(0xFFC0392B))
                              : Cartoon.ink,
                        ),
                      ),
                      if (hint != null)
                        Text(
                          hint!,
                          style: Cartoon.userText(
                            size: TypeScale.caption,
                            color: Cartoon.ink.withValues(alpha: 0.7),
                          ),
                        ),
                      if (trailing != null) ...[
                        const SizedBox(height: 8),
                        trailing!,
                      ],
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Cartoon.ink.withValues(alpha: 0.4),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bot speed, in words.
class WaitingSpeedChoices extends StatelessWidget {
  const WaitingSpeedChoices({
    super.key,
    required this.labels,
    required this.onPick,
  });

  /// Speed key to its label, in the order shown.
  final Map<String, String> labels;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (index, entry) in labels.entries.indexed) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            child: Material(
              color: Cartoon.popupSoft,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onPick(entry.key),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    entry.value,
                    textAlign: TextAlign.center,
                    style: Cartoon.userText(
                      size: TypeScale.body,
                      weight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
