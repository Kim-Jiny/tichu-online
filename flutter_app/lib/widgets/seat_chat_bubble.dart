import '../utils/desktop_web.dart';
import '../theme/type_scale.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../theme/cartoon.dart';
import 'token_cosmetics.dart';

/// Keeps the last thing each player said, for a couple of seconds, so a chat
/// line is visible on the seat itself without opening the chat panel.
///
/// Lives outside the screens because four of them draw a waiting room (the
/// room view, the spectator room, and the Mighty/SK/LL boards before the deal)
/// and all four want the same behaviour.
///
/// Only lines that arrive live raise a bubble: [GameService.liveChatSeq] does
/// not move when history is replayed, so joining a room — or a spectator taking
/// a seat — no longer pops the whole backlog as if it had just been typed.
class SeatChatBubbles {
  SeatChatBubbles(this._onChanged);

  /// Called when a bubble appears or expires; wire it to setState.
  final VoidCallback _onChanged;

  static const duration = Duration(milliseconds: 2200);

  /// 긴 문장은 읽을 시간이 더 필요하다 — 글자 수에 따라 2.2초~5초.
  static Duration durationFor(String text) =>
      Duration(milliseconds: (2200 + text.runes.length * 70).clamp(2200, 5000));

  final Map<String, String> _texts = {};
  // 보낸 사람이 장착한 말풍선 모양의 키(토큰 상점). 없으면 기본 모양.
  final Map<String, String> _styleKeys = {};
  final Map<String, Timer> _timers = {};
  int _seq = -1;

  /// Call from build. Cheap when nothing new has arrived.
  void consume(GameService game) {
    final seq = game.liveChatSeq;
    if (_seq < 0 || seq < _seq) {
      // First sight of this screen (or the log was reset): everything already
      // in it was said before we got here.
      _seq = seq;
      return;
    }
    if (seq == _seq) return;
    final delta = seq - _seq;
    _seq = seq;
    final messages = game.chatMessages;
    final fresh = messages.length >= delta
        ? messages.sublist(messages.length - delta)
        : messages;
    var changed = false;
    for (final m in fresh) {
      final sender = (m['sender'] ?? '') as String;
      final text = (m['message'] ?? '') as String;
      // System lines carry no sender, and a chat-ban notice is for its
      // recipient alone — neither belongs on a seat.
      if (sender.isEmpty || text.isEmpty || text == 'chat_banned') continue;
      if (game.isBlocked(sender)) continue;
      _timers[sender]?.cancel();
      _texts[sender] = text;
      final bubble = m['bubble'];
      if (bubble is String && bubble.isNotEmpty) {
        _styleKeys[sender] = bubble;
      } else {
        _styleKeys.remove(sender);
      }
      _timers[sender] = Timer(durationFor(text), () {
        _texts.remove(sender);
        _styleKeys.remove(sender);
        _timers.remove(sender);
        _onChanged();
      });
      changed = true;
    }
    // Arrived mid-build, so the bubble goes up on the next frame.
    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onChanged());
    }
  }

  String? textFor(String nickname) => _texts[nickname];

  /// 그 사람이 지금 띄운 말풍선의 모양 키(기본 모양이면 null).
  String? styleFor(String nickname) => _styleKeys[nickname];

  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    _texts.clear();
    _styleKeys.clear();
  }
}

/// The bubble itself: translucent white over the seat, so the banner and the
/// nickname underneath still read as the same seat.
class SeatChatBubble extends StatelessWidget {
  const SeatChatBubble({
    super.key,
    required this.text,
    this.fontSize = TypeScale.body,
    this.textAlign = TextAlign.start,
    this.maxLines = 2,
    this.tail = false,
    this.opaque = false,
    this.styleKey,
  });

  final String text;
  final double fontSize;
  final TextAlign textAlign;
  final int maxLines;

  /// A little spike under the bubble, pointing at the seat it belongs to.
  /// Board seats sit close together, and without it a bubble floating between
  /// two of them could be read as either one's.
  final bool tail;

  // 종이색을 그대로 박아 두면 어두운 한 벌에서 밝은 말풍선 위에
  // 밝은 글자가 올라간다. 바탕도 팔레트를 거쳐야 한다.
  static Color get _fill => _fillOpaque.withValues(alpha: 0.90);
  static Color get _fillOpaque => Cartoon.surface(const Color(0xFFFFFBF2));
  // 팔레트가 바뀌면 같이 바뀌어야 하므로 getter 다. final 로 두면 앱을
  // 켤 때의 색이 그대로 굳는다.
  static Color get _border => Cartoon.ink;
  static const _borderWidth = 1.8;
  static const tailHeight = 7.0;

  /// Board bubbles sit over cards and seats, so translucency made them hard to
  /// read; waiting-room seats keep it so the banner underneath still shows.
  final bool opaque;

  /// 토큰 상점 말풍선 모양. null 이거나 모르는 키면 기본 모양.
  final String? styleKey;

  BubbleStyle? get _style => bubbleStyleFor(styleKey);

  Color get _bodyFill => _style?.tailFill ?? (opaque ? _fillOpaque : _fill);

  @override
  Widget build(BuildContext context) {
    final style = _style;
    final plainBody = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: style != null
          ? style.decoration(borderWidth: _borderWidth)
          : BoxDecoration(
              color: _bodyFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border, width: _borderWidth),
            ),
      child: Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        style: Cartoon.userText(
          size: fontSize,
          weight: FontWeight.w800,
          height: 1.2,
          color: style?.inkOn ?? Cartoon.ink,
        ),
      ),
    );
    final body = plainBody;
    // 나타날 때 꼬리 끝(말한 좌석)에서 통 튀어나온다.
    Widget pop(Widget child) => TweenAnimationBuilder<double>(
      key: ValueKey(text),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: 0.55 + 0.45 * t,
          alignment: Alignment.bottomCenter,
          child: child,
        ),
      ),
      child: child,
    );
    if (!tail) return IgnorePointer(child: pop(body));
    return IgnorePointer(
      child: pop(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            body,
            // Pulled up so its base paints over the body's bottom border —
            // otherwise a line runs across where the two meet.
            Transform.translate(
              offset: const Offset(0, -_borderWidth),
              child: CustomPaint(
                size: const Size(14, tailHeight),
                painter: _TailPainter(_bodyFill, _style?.border ?? _border),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hangs a board seat's chat bubble above the seat, drawn on the overlay so
/// nothing on the board can cover it.
///
/// The bubble used to live inside the seat's own [Stack]. That put it in the
/// seat's layer, so any sibling drawn later — the next seat, the played-card
/// layer, a profile card — painted straight over it and the line was lost.
/// Going through the overlay puts it above the whole board instead, and a
/// [LayerLink] keeps it glued to the seat as the layout moves.
class SeatBubbleAnchor extends StatefulWidget {
  const SeatBubbleAnchor({
    super.key,
    required this.child,
    required this.text,
    this.suppressed = false,
    this.maxWidth = 178,
    this.fontSize = TypeScale.caption,
    this.maxLines = 1,
    this.gap = 2,
    this.styleKey,
  });

  /// The seat the bubble belongs to.
  final Widget child;

  /// What that player just said, or null when nothing is showing.
  final String? text;

  /// Hides the bubble while the chat panel is open. The panel already shows
  /// the same line, and a bubble floating over the panel reads wrong — the
  /// overlay puts it above everything in the route, panel included.
  final bool suppressed;

  final double maxWidth;
  final double fontSize;
  final int maxLines;

  /// Space between the seat's top edge and the bubble's tail.
  final double gap;

  /// 말한 사람이 장착한 말풍선 모양의 키(없으면 기본 모양).
  final String? styleKey;

  @override
  State<SeatBubbleAnchor> createState() => _SeatBubbleAnchorState();
}

class _SeatBubbleAnchorState extends State<SeatBubbleAnchor> {
  final _link = LayerLink();
  final _portal = OverlayPortalController();

  /// 화면 안에 들어가도록 좁힌 최대폭. 좌석이 어디 앉았는지 알아야 정해지므로
  /// 레이아웃이 끝난 뒤에 계산한다.
  double? _fitWidth;

  /// 가장자리에서 이만큼은 띄운다.
  static const _edgeInset = 6.0;

  /// 아무리 좁혀도 이 아래로는 안 줄인다 — 그보다 좁으면 글자가 한 자도
  /// 안 남는다. 여기까지 왔다면 살짝 넘치더라도 읽히는 쪽이 낫다.
  static const _minWidth = 96.0;

  // ── 화면 폭에 따라 키우기 ──────────────────────────────────────────────
  //
  // 기본값(11pt · 한 줄 · 178)은 폰에 맞춰 잡은 것이다. 폰은 좌석 자체가
  // 작아서 더 키우면 옆자리를 덮는다. 반대로 웹이나 태블릿에서는 같은 11pt 가
  // 화면에 비해 작고, 한 줄로 자르면 대부분의 문장이 ... 로 끝난다.
  //
  // 그래서 폭을 기준으로 그 사이를 매운다 — 폰 크기에서는 지금 그대로,
  // 넓어질수록 글씨·최대폭이 커지고 두 줄까지 허용한다.
  static const _narrowWidth = 360.0;
  static const _wideWidth = 900.0;

  /// 넓은 화면 쪽으로 얼마나 왔는지 (0 = 폰, 1 = 데스크톱).
  double get _grow {
    final w = MediaQuery.sizeOf(context).width;
    return ((w - _narrowWidth) / (_wideWidth - _narrowWidth)).clamp(0.0, 1.0);
  }

  /// 이 화면에서 허용하는 최대폭. 좁힘(_fitWidth)은 이 값을 넘지 않는다.
  double get _grownMaxWidth => widget.maxWidth * (1 + 0.55 * _grow);

  /// 두 줄은 태블릿 폭(≈550)부터. 폰에서 두 줄이면 말풍선이 위 좌석까지
  /// 올라간다.
  int get _grownMaxLines =>
      _grow >= 0.35 ? math.max(widget.maxLines, 2) : widget.maxLines;

  double get _grownFontSize => widget.fontSize + 4 * _grow;

  @override
  void didUpdateWidget(covariant SeatBubbleAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.styleKey != widget.styleKey ||
        oldWidget.suppressed != widget.suppressed) {
      _scheduleSync();
    }
  }

  @override
  void initState() {
    super.initState();
    _scheduleSync();
  }

  /// 화면 크기가 바뀌면 폭도 글씨도 다시 정해야 한다 — 웹에서는 창을
  /// 끌어다 늘였다 줄였다 한다.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleSync();
  }

  /// Toggling the portal marks it dirty, and both entry points here run inside
  /// a build (initState / didUpdateWidget) — so it waits for the frame to end.
  /// The follower also needs one laid-out frame before it has a target.
  void _scheduleSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _sync() {
    if (!mounted) return;
    _measure();
    final wanted = widget.text != null && !widget.suppressed;
    if (wanted == _portal.isShowing) return;
    if (wanted) {
      _portal.show();
    } else {
      _portal.hide();
    }
  }

  /// 말풍선은 좌석 한가운데에 맞춰 걸린다. 그래서 좌석이 화면 가장자리에
  /// 앉으면 기본 폭(178)이 그대로 화면 밖으로 넘어간다 — 티츄 보드의 좌/우
  /// 좌석이 딱 그 자리라, 긴 문장의 앞글자가 잘려 나갔다.
  ///
  /// 옆으로 밀어서 피할 수는 없다. 꼬리가 좌석을 가리키는 게 이 말풍선의
  /// 존재 이유라(좌석이 다닥다닥 붙어 있어 누가 한 말인지 그걸로 구분한다),
  /// 대신 양쪽으로 펼칠 수 있는 만큼만 폭을 준다. 넘치는 글자는 원래대로
  /// ... 로 잘린다.
  void _measure() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final screenWidth = MediaQuery.sizeOf(context).width;
    // The desktop game board is drawn enlarged: bring the position back to
    // the board's own units before comparing it with the board's width.
    final scale = isDesktopWeb
        ? box.getTransformTo(null).getMaxScaleOnAxis()
        : 1.0;
    final centre =
        box.localToGlobal(Offset(box.size.width / 2, 0)).dx / scale;
    final room = 2 * (math.min(centre, screenWidth - centre) - _edgeInset);
    final fit = math.min(_grownMaxWidth, math.max(room, _minWidth));
    if (_fitWidth != null && (_fitWidth! - fit).abs() < 0.5) return;
    setState(() => _fitWidth = fit);
  }

  @override
  void dispose() {
    if (_portal.isShowing) _portal.hide();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) {
          final text = widget.text;
          if (text == null || widget.suppressed) return const SizedBox.shrink();
          // Positioned so the overlay hands down LOOSE constraints. Without it
          // the overlay's tight full-screen box wins over the maxWidth here,
          // the bubble inflates to screen size, and pinning its bottom-centre
          // to the seat throws it clean off the top of the screen — it builds
          // but never shows.
          return Positioned(
            left: 0,
            top: 0,
            child: CompositedTransformFollower(
              link: _link,
              // Bubble's bottom-centre pinned just above the seat's top-centre.
              targetAnchor: Alignment.topCenter,
              followerAnchor: Alignment.bottomCenter,
              offset: Offset(0, -widget.gap),
              child: IgnorePointer(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: _fitWidth ?? _grownMaxWidth,
                  ),
                  child: SeatChatBubble(
                    text: text,
                    fontSize: _grownFontSize,
                    maxLines: _grownMaxLines,
                    textAlign: TextAlign.center,
                    tail: true,
                    opaque: true,
                    styleKey: widget.styleKey,
                  ),
                ),
              ),
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  const _TailPainter(this.fill, this.edgeColor);

  final Color fill;
  final Color edgeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = fill);
    // 몸통 테두리가 꼬리와 만나는 자리를 덮는다.
    canvas.drawRect(
      Rect.fromLTWH(1, 0, size.width - 2, SeatChatBubble._borderWidth + 0.5),
      Paint()..color = fill,
    );
    final edge = Paint()
      ..color = edgeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = SeatChatBubble._borderWidth
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0),
      edge,
    );
  }

  @override
  bool shouldRepaint(covariant _TailPainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.edgeColor != edgeColor;
}
