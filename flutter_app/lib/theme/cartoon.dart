import 'package:flutter/foundation.dart';
import 'type_scale.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 카툰 스타일 UI 의 공통 재료.
///
/// 규칙 세 가지만 지키면 어느 화면이든 같은 결이 난다.
///  1. 모든 면은 진한 [Cartoon.ink] 테두리(2.5~3px)로 둘러싼다.
///  2. 그림자는 번지지 않는 단색, 아래로만 어긋나게 (스티커처럼).
///  3. 제목·버튼 글자는 [Cartoon.font] 에 두꺼운 외곽선.
///
/// 화면은 이 파일의 위젯만 쓰고 색·그림자를 직접 정하지 않는다 — 스타일을
/// 바꾸고 싶을 때 여기 한 곳만 고치면 된다.
/// 바탕과 글자의 색 한 벌.
///
/// 어두운 테마를 지원하려고 만들었다. 앱이 OS 다크 모드를 따라가지는
/// 않는다 — 어두운 '테마' 를 장착했을 때만 어두운 한 벌로 갈아 끼운다.
///
/// 여기 들어가는 것은 "바탕이 밝은지 어두운지에 따라 반드시 뒤집혀야
/// 하는" 색뿐이다. 주황·파랑 같은 강조색은 뜻을 지닌 색이라 양쪽에서
/// 같은 값을 쓴다(Cartoon 의 상수로 둔다).
class CartoonPalette {
  const CartoonPalette({
    required this.dark,
    required this.ink,
    required this.cream,
    required this.paper,
    required this.skyTop,
    required this.skyBottom,
  });

  /// 어두운 바탕용 한 벌인가.
  ///
  /// 색을 하나하나 비교해 짐작하지 않는다. 팔레트를 만들 때 정해 두면
  /// 경계에 걸친 색이 생겨도 판정이 흔들리지 않는다.
  final bool dark;

  /// 글자·테두리·단색 그림자.
  final Color ink;

  /// 한 단계 낮은 바탕(카드 안쪽, 칩).
  final Color cream;

  /// 패널 바탕.
  final Color paper;

  /// 기본 배경 그라데이션의 위/아래.
  final Color skyTop;
  final Color skyBottom;
}

/// 지금까지 쓰던 색. 이 한 벌만 쓰는 동안 화면은 전과 똑같다.
const CartoonPalette cartoonLight = CartoonPalette(
  dark: false,
  ink: Color(0xFF3B2A20),
  cream: Color(0xFFFFF4DC),
  paper: Color(0xFFFFFBF2),
  skyTop: Color(0xFF9ADCFF),
  skyBottom: Color(0xFFFFF1D6),
);

/// 어두운 바탕용 한 벌.
///
/// 밝은 한 벌을 그대로 뒤집지 않았다. 완전한 검정·흰색은 이 앱의 두꺼운
/// 테두리와 단색 그림자에서 너무 날카롭게 보인다. 바탕은 푸른 기가 도는
/// 짙은 남색, 글자는 살짝 누런 흰색으로 둬서 원래의 따뜻한 결을 남긴다.
///
/// 대비는 글자(ink)와 패널(paper) 사이에서 가장 중요하다. 글자가 패널
/// 위에 놓이기 때문이다 — 그 둘의 대비는 테스트가 지킨다.
const CartoonPalette cartoonDark = CartoonPalette(
  dark: true,
  // 글자·테두리·그림자. 순백(#FFFFFF)이 아니라 살짝 따뜻한 쪽.
  ink: Color(0xFFF0EADC),
  // 한 단계 낮은 바탕(칩, 카드 안쪽). 패널보다 밝아야 층이 보인다.
  cream: Color(0xFF2B3550),
  // 패널 바탕.
  paper: Color(0xFF1E2740),
  // 기본 배경 그라데이션.
  //
  // 위가 더 어둡고 아래가 패널에 가깝다 — 밝은 한 벌도 같은 구조다
  // (하늘색 1.45 → 크림 1.08). 패널과 배경의 대비가 작은 것은 이 앱의
  // 원래 성질이고, 층은 두꺼운 테두리와 단색 그림자가 만든다.
  skyTop: Color(0xFF0C1120),
  skyBottom: Color(0xFF1B2440),
);

class Cartoon {
  Cartoon._();

  /// 앱의 글꼴은 Pretendard 하나다. main() 이 시작할 때 올린다(main.dart).
  /// 크기는 theme/type_scale.dart 의 단계만 쓴다.
  static const String font = 'Pretendard';

  /// 지금 쓰는 색 한 벌.
  ///
  /// 바탕과 글자 색만 여기 있다. 주황·파랑 같은 강조색은 아래에 상수로
  /// 둔다 — 밝은 바탕에서나 어두운 바탕에서나 같은 뜻으로 읽힌다.
  static CartoonPalette _palette = cartoonLight;

  static CartoonPalette get palette => _palette;

  /// 한 벌이 바뀌었음을 알린다.
  ///
  /// cartoonTheme() 이 만든 ThemeData 안에는 색이 '값' 으로 박힌다
  /// (다이얼로그 배경, 아이콘 색 등). 그래서 팔레트만 바꾸면 화면 글자는
  /// 따라오는데 다이얼로그는 옛 색 그대로 남는다 — 밝은 팝업에 밝은
  /// 글자가 얹혀 아무것도 안 보였다.
  ///
  /// MaterialApp 을 GameService 로 다시 그리게 하면 게임 상태가 바뀔
  /// 때마다 앱 전체가 다시 그려진다. 팔레트만 보는 신호를 따로 둔다.
  static final ValueNotifier<int> paletteRevision = ValueNotifier<int>(0);

  /// 색 한 벌을 통째로 갈아 끼운다. 테마를 바꿀 때 부른다.
  ///
  /// 돌려주는 값은 "바뀌었는가" 다. 안 바뀌었으면 화면을 다시 그릴 이유가
  /// 없다.
  static bool usePalette(CartoonPalette next) {
    if (identical(_palette, next)) return false;
    _palette = next;
    paletteRevision.value++;
    return true;
  }

  /// 모든 테두리와 단색 그림자의 색.
  static Color get ink => _palette.ink;

  /// The equipped theme's colours, or null. Popups and sheets wear them.
  static List<Color>? _tint;

  static void useTint(List<Color>? tint) {
    if (listEquals(_tint, tint)) return;
    _tint = tint;
    paletteRevision.value++;
  }

  /// The paper every popup and bottom sheet is made of.
  static Color get popupPaper => _tint == null
      ? surface(const Color(0xFFFFF5E4))
      : Color.lerp(_tint![0], _tint![1], 0.7)!;

  /// One step deeper: quiet buttons and unpicked chips on that paper.
  static Color get popupSoft => _tint == null
      ? surface(const Color(0xFFF4E4C8))
      : Color.alphaBlend(ink.withValues(alpha: 0.09), _tint![1]);

  /// A card or field lying on that paper.
  static Color get popupCard => _tint == null || _palette.dark
      ? paper
      : Color.lerp(_tint![0], Colors.white, 0.6)!;

  /// The theme's own colour, deep enough to carry white lettering: a popup's
  /// main button. Orange without a theme.
  static Color get popupAccent {
    if (_tint == null) return orange;
    final hsl = HSLColor.fromColor(_tint![1]);
    return hsl
        .withSaturation(hsl.saturation.clamp(0.4, 0.65))
        .withLightness(0.46)
        .toColor();
  }

  /// The dark glass of the popups shown over a game, turned to the theme's
  /// hue. It stays deep so the light lettering on it reads; [plain] is used
  /// as it is without a theme and lends its opacity either way.
  static Color popupGlass(Color plain) {
    if (_tint == null) return plain;
    final hsl = HSLColor.fromColor(_tint![1]);
    return hsl
        .withSaturation(hsl.saturation.clamp(0.3, 0.5))
        .withLightness(0.17)
        .toColor()
        .withValues(alpha: plain.a);
  }

  static Color get cream => _palette.cream;
  static Color get paper => _palette.paper;
  static Color get skyTop => _palette.skyTop;
  static Color get skyBottom => _palette.skyBottom;

  static const Color orange = Color(0xFFFF9A1F);
  static const Color orangeDeep = Color(0xFFE0720A);
  static const Color blue = Color(0xFF4DA3FF);
  static const Color green = Color(0xFF45C06A);
  static const Color red = Color(0xFFFF5A5F);
  static const Color yellow = Color(0xFFFFD43B);

  // 두껍고 큰 그림자가 화면을 번잡하게 해서 한 단계씩 줄였다 (3/5 → 2.2/3).
  static const double border = 2.2;
  static const double shadow = 3;

  /// 외곽선 + 채움을 겹쳐 그린 글자. 어떤 배경 위에서도 읽힌다.
  /// 외곽선을 두른 글자.
  ///
  /// [strokeWidth] 를 넘기지 않으면 글자 크기에 비례한다(0.2). 그 비율은
  /// 버튼·제목 크기(11~30)에 맞춰 둔 값이고, 더 큰 글자에서는 두꺼워진다 —
  /// 외곽선은 획 '가운데' 에 그려지므로 절반이 안쪽을 먹는다. 36~42 에서는
  /// 10~12px 이 되어 글자의 획보다 두꺼워지고, 속이 남지 않아 글자가
  /// 뭉개진다. 큰 글자를 쓸 때는 [strokeWidth] 로 직접 주면 된다.
  /// 밝은 바탕을 전제로 고른 연한 면.
  ///
  /// 화면 곳곳에 "연녹색 칩", "연주황 뱃지" 처럼 손으로 고른 색이 있다.
  /// 그 위에는 ink 로 글자를 쓰므로, 어두운 한 벌에서 면만 밝게 남으면
  /// 밝은 면에 밝은 글자가 된다.
  ///
  /// 강조색으로 환산해 다시 만들지 않는다. 보라·하늘색처럼 이 팔레트에
  /// 대응색이 없는 것들은 환산하면 밝은 한 벌에서도 색이 변한다. 대신
  /// 밝은 한 벌에서는 받은 값을 **그대로** 돌려주고, 어두울 때만 색조와
  /// 채도를 지킨 채 밝기를 낮춘다 — 지금 화면은 한 픽셀도 바뀌지 않는다.
  ///
  /// 브랜드 색(카카오 노랑 등)에는 쓰지 않는다. 그건 어두워지면 안 된다.
  static Color surface(Color light) {
    if (!_palette.dark) return light;
    final h = HSLColor.fromColor(light);
    // 아주 밝은 면일수록 더 낮춘다. 0.90 짜리 연한 칩은 0.16 쯤으로,
    // 0.78 짜리 진한 면은 0.24 쯤으로 — 원래의 층 순서가 남는다.
    final l = (0.34 - h.lightness * 0.20).clamp(0.12, 0.30);
    return h
        .withLightness(l.toDouble())
        .withSaturation((h.saturation * 0.55).clamp(0.0, 1.0))
        .toColor();
  }

  /// 내 차례임을 알리는 바탕.
  ///
  /// 네 게임이 각자 같은 노랑(#FFF1B8)을 손으로 적어 두고 있었다. 한
  /// 곳만 팔레트를 안 거치면 그 화면에서만 노란 바탕에 밝은 글자가
  /// 된다 — 실제로 여섯 곳 중 세 곳이 그랬다.
  ///
  /// 어두운 한 벌에서는 surface() 가 색조를 지킨 채 밝기를 낮추므로,
  /// '노란 기가 도는 어두운 면' 이 된다. 내 차례라는 신호는 남고 글자는
  /// 읽힌다.
  /// 못 누르는 버튼의 바탕. 한 벌마다 따로 정한다.
  ///
  /// 고정값을 쓰면 어두운 한 벌에서 이 베이지가 주변보다 가장 밝아져,
  /// 못 누르는 버튼이 화면에서 제일 눈에 띈다 — 비활성이라는 신호가
  /// 뒤집힌다. 그렇다고 [surface] 를 태우면 너무 어두워져서, 흰 글자에
  /// 두른 진한 테두리가 글자를 다 먹는다. 양쪽 다 틀렸다.
  ///
  /// 그래서 '주변보다 가라앉되 흰 글자는 버티는' 중간 톤을 한 벌마다
  /// 직접 둔다. 채도가 낮아 enabled 쪽의 주황·초록과 섞이지 않는다.
  static Color get disabledFill =>
      _palette.dark ? const Color(0xFF5A6072) : const Color(0xFFBDB5AE);

  /// 거절·패스처럼 '누를 수는 있지만 주인공이 아닌' 버튼의 바탕.
  ///
  /// [disabledFill] 과 같은 이유로 한 벌마다 따로 둔다. 밝은 한 벌의
  /// 값은 원래 쓰던 베이지 그대로다.
  static Color get neutralFill =>
      _palette.dark ? const Color(0xFF646A7C) : const Color(0xFFB9B1A8);

  static Color get myTurn => surface(const Color(0xFFFFF1B8));

  /// 시간이 얼마 안 남았을 때의 바탕.
  static Color get myTurnUrgent => surface(const Color(0xFFFFC9C4));

  /// 사진·그림 위에 덮는 어두운 막.
  ///
  /// ink 를 반투명으로 써서 막을 만들던 자리가 있었다(러브레터 탈락
  /// 표시). ink 는 어두운 한 벌에서 밝아지므로 막이 밝아지고, 그 위의
  /// 흰 글자가 사라진다. 막은 글자가 아니라 바탕이라 팔레트를 따라가면
  /// 안 된다.
  static Color scrim([double alpha = 0.75]) =>
      _outlineDark.withValues(alpha: alpha);

  /// 이 바탕 위에 올릴 글자색.
  ///
  /// 바탕이 '팔레트가 아닌 곳' 에서 올 때 쓴다 — 테마 그라데이션에서
  /// 뽑은 강조색, 상품마다 고정인 말풍선 바탕 같은 것들. 그런 자리에
  /// 진한 색을 박아 두면 어두운 테마에서 남색 바탕에 검정 글자가 된다.
  ///
  /// 팔레트를 보지 않고 바탕만 본다. 바탕이 밝으면 진한 잉크, 어두우면
  /// 밝은 종이색이다.
  static Color inkOn(Color background) {
    // 휘도 0.5 를 기준으로 가르던 때는 틀린 잉크를 골랐다. 두 잉크의
    // 휘도가 0.027 과 0.842 로 한쪽에 치우쳐 있어서, 실제 교차점은
    // 0.5 가 아니라 0.21 이다. 그 사이 구간 — 주황(0.445),
    // 초록(0.389), 빨강(0.237) — 이 전부 반대 잉크를 받았다.
    // 주황 위 아이콘이 6.43 대신 1.80 이 된 것이 그래서다.
    //
    // 기준값을 0.21 로 고쳐도 되지만, 두 잉크의 값이 바뀌면 다시
    // 틀린다. 그냥 둘 다 재서 나은 쪽을 고른다.
    final lum = background.computeLuminance();
    return _contrastWith(_outlineDark, lum) >= _contrastWith(_outlineLight, lum)
        ? _outlineDark
        : _outlineLight;
  }

  static double _contrastWith(Color ink, double backgroundLuminance) {
    final a = ink.computeLuminance();
    final b = backgroundLuminance;
    return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
  }

  /// 밝은 바탕을 전제로 고른 '진한 글자·아이콘' 색.
  ///
  /// [surface] 의 짝이다. 화면 곳곳에 "진한 초록 글씨", "진한 주황 숫자"
  /// 처럼 손으로 고른 색이 있는데, 어두운 한 벌에서 바탕만 어두워지면
  /// 그 글자는 그대로 진한 채 남아 묻힌다.
  ///
  /// 밝은 한 벌에서는 받은 값을 그대로 돌려준다 — 지금 화면은 바뀌지
  /// 않는다. 어두울 때만 색조와 채도를 지킨 채 밝기를 올린다.
  ///
  /// 밝은 면 위에 얹히는 글자에는 쓰지 않는다(주황 버튼 위 흰 글씨 등).
  /// 그 면은 어두워지지 않으므로 글자도 그대로여야 한다.
  static Color onSurface(Color light) {
    if (!_palette.dark) return light;
    final h = HSLColor.fromColor(light);
    // 진한 색일수록 더 올린다. 거의 검정(0.1)은 0.82 쯤으로, 중간 톤
    // (0.4)은 0.70 쯤으로 — 원래의 진하기 차이가 남는다.
    final l = (0.86 - h.lightness * 0.40).clamp(0.62, 0.88);
    return h
        .withLightness(l.toDouble())
        .withSaturation((h.saturation * 0.75).clamp(0.0, 1.0))
        .toColor();
  }

  /// 강조색을 바탕색 쪽으로 섞어 만든 연한 면.
  ///
  /// 탭 아이콘 바탕처럼 "주황을 옅게 깔아 둔" 자리에 쓴다. 전에는
  /// Colors.white 와 섞었는데, 어두운 한 벌에서도 흰색이라 그 자리만
  /// 환하게 남았다.
  ///
  /// 밝은 한 벌에서는 paper 가 거의 흰색(#FFFBF2)이라 눈에 띄는 차이가
  /// 없다 — 섞는 대상만 팔레트를 따라가게 바꾼 것이다.
  static Color tint(Color accent, double amount) =>
      Color.lerp(accent, paper, amount)!;

  /// 글자 외곽선의 색.
  ///
  /// 팔레트의 ink 를 쓰면 안 된다. 외곽선이 하는 일은 '바탕과 구분' 이
  /// 아니라 '채움색을 또렷하게 세우는 것' 이라, 채움색과 대비돼야 한다.
  /// 어두운 한 벌에서 ink 는 밝은색이 되는데, 채움은 대개 흰색이라 흰
  /// 글자에 밝은 테두리가 둘러져 회색 자국처럼 보였다.
  ///
  /// 그래서 채움색의 밝기로 정한다. 밝은 한 벌에서는 채움이 거의 항상
  /// 밝은색이라 지금까지와 같은 진한 갈색이 나온다 — 화면이 바뀌지 않는다.
  static Color _outlineFor(Color fill) =>
      fill.computeLuminance() > 0.5 ? _outlineDark : _outlineLight;

  static const Color _outlineDark = Color(0xFF3B2A20);
  static const Color _outlineLight = Color(0xFFF2ECE0);

  static Widget outlinedText(
    String text, {
    double size = TypeScale.score,
    Color fill = Colors.white,
    Color? stroke,
    double letterSpacing = 0,
    TextAlign align = TextAlign.center,
    int? maxLines,
    double? strokeWidth,
  }) {
    TextStyle style({required bool outline}) => TextStyle(
      fontFamily: font,
      fontWeight: FontWeight.w700,
      fontSize: size,
      letterSpacing: letterSpacing,
      height: 1.1,
      color: outline ? null : fill,
      foreground: outline
          ? (Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth ?? size * 0.2
              ..strokeJoin = StrokeJoin.round
              ..color = stroke ?? _outlineFor(fill))
          : null,
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        Text(
          text,
          textAlign: align,
          maxLines: maxLines,
          style: style(outline: true),
        ),
        Text(
          text,
          textAlign: align,
          maxLines: maxLines,
          style: style(outline: false),
        ),
      ],
    );
  }

  /// 본문용 글자: 진한 갈색.
  static TextStyle text({
    double size = TypeScale.bodyLarge,
    Color? color,
    FontWeight weight = FontWeight.w700,
    double? height,
  }) => TextStyle(
    fontFamily: font,
    fontWeight: weight,
    fontSize: size,
    // 안 넘기면 팔레트의 글자색. 기본값으로 박아 두면 앱을 켤 때의
    // 색이 굳어서, 한 벌을 갈아 끼워도 글자만 그대로 남는다.
    color: color ?? ink,
    height: height,
  );

  /// 사용자가 입력하거나 서버가 내려준 글자용: 굵기를 덜 준다, 같은 색.
  static TextStyle userText({
    double size = TypeScale.bodyLarge,
    Color? color,
    FontWeight weight = FontWeight.w700,
    double? height,
  }) => TextStyle(
    fontFamily: font,
    fontSize: size,
    color: color ?? ink,
    fontWeight: weight,
    height: height,
  );

  /// The sunset accent: buttons, focus rings, switches.
  static const accent = Color(0xFFE8562A);

  /// The faint edge that replaced the ink outline.
  static Color get hairline => ink.withValues(alpha: 0.10);

  /// The warm, blurred shadow that replaced the hard ink one.
  static const softShadow = [
    BoxShadow(color: Color(0x2E78461E), blurRadius: 10, offset: Offset(0, 3)),
  ];

  static BoxDecoration panelDecoration({
    Color? color,
    double radius = 24,
    double shadowOffset = shadow,
  }) => BoxDecoration(
    color: color ?? paper,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: hairline),
    boxShadow: shadowOffset <= 0 ? null : softShadow,
  );

  static InputDecoration inputDecoration({
    required String hint,
    IconData? icon,
    double radius = 16,
  }) {
    OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: text(size: 16, color: ink.withValues(alpha: 0.4)),
      prefixIcon: icon == null ? null : Icon(icon, color: ink),
      filled: true,
      fillColor: paper,
      enabledBorder: b(hairline, 1.4),
      focusedBorder: b(accent, 2),
      border: b(hairline, 1.4),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    );
  }
}

/// 하늘색 → 크림 그라데이션 위에 은은한 점 무늬. 화면 배경.
class CartoonBackground extends StatelessWidget {
  const CartoonBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Cartoon.skyTop, Cartoon.skyBottom],
        ),
      ),
      child: CustomPaint(painter: _DotsPainter(), child: child),
    );
  }
}

class _DotsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.28);
    const step = 46.0;
    var row = 0;
    for (var y = 12.0; y < size.height; y += step) {
      final shift = row.isEven ? 0.0 : step / 2;
      for (var x = shift; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 5, paint);
      }
      row++;
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => false;
}

/// 흰 종이 느낌의 둥근 패널: 두꺼운 테두리 + 단색 그림자.
class CartoonPanel extends StatelessWidget {
  const CartoonPanel({
    super.key,
    required this.child,
    this.color,
    this.radius = 24,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;

  /// 넘기지 않으면 팔레트의 패널색. 어두운 한 벌로 갈아 끼우면 같이
  /// 따라간다 — 기본값으로 박아 두면 앱을 켤 때의 색이 굳는다.
  final Color? color;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: Cartoon.panelDecoration(color: color, radius: radius),
      child: child,
    );
  }
}

/// 누르면 살짝 내려앉는 알약 버튼.
class CartoonButton extends StatefulWidget {
  const CartoonButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.color = Cartoon.orange,
    this.height = 56,
    this.radius = 18,
    this.expand = true,
  });

  /// null 이면 비활성(회색, 눌리지 않음).
  final VoidCallback? onPressed;
  final Widget child;
  final Color color;
  final double height;
  final double radius;
  final bool expand;

  /// 버튼 안에 넣을 기본 글자. 색은 버튼이 바탕에 맞춰 정한다.
  static Widget label(String text, {double size = TypeScale.headline}) =>
      Builder(
        builder: (context) => Text(
          text,
          maxLines: 1,
          style: TextStyle(
            color: DefaultTextStyle.of(context).style.color,
            fontFamily: Cartoon.font,
            fontWeight: FontWeight.w700,
            fontSize: size,
            height: 1.1,
          ),
        ),
      );

  @override
  State<CartoonButton> createState() => _CartoonButtonState();
}

class _CartoonButtonState extends State<CartoonButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final color = enabled ? widget.color : Cartoon.disabledFill;
    final depth = _down ? 1.0 : 3.0;
    // "Pass / not now" is a quiet cream pill, not a grey slab.
    final quiet = enabled && widget.color == Cartoon.neutralFill;
    // Pale fills take ink lettering, deep ones white.
    final light = quiet || color.computeLuminance() > 0.55;
    final (top, bottom) = quiet
        ? (
            Cartoon.surface(const Color(0xFFFFF7E8)),
            Cartoon.surface(const Color(0xFFFBECD2)),
          )
        : color == Cartoon.orange
        ? (const Color(0xFFF0743A), const Color(0xFFD94A1E))
        : light
        ? (color, color)
        : (
            Color.lerp(color, Colors.white, 0.10)!,
            Color.lerp(color, Colors.black, 0.16)!,
          );
    final radius = BorderRadius.circular(widget.height / 2);
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTap: widget.onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        height: widget.height,
        margin: EdgeInsets.only(top: 3 - depth),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [top, bottom],
          ),
          borderRadius: radius,
          border: light ? Border.all(color: Cartoon.hairline) : null,
          // A soft lift rather than a solid ledge under the button.
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF5A2A10).withValues(alpha: 0.22),
              blurRadius: depth * 2.5,
              offset: Offset(0, depth),
            ),
          ],
        ),
        // alignment 로 가운데에 두고 자식은 그대로 쓴다. 예전에는 Center 로 감쌌는데, Center 는
        // 폭이 정해진 자리(ListTile.trailing 처럼)에서 남는 폭을 전부 차지해 expand:false 버튼이
        // 줄 전체 폭으로 부풀었고, 우편함의 '받기' 버튼이 "Trailing widget consumes the entire
        // tile width" 로 레이아웃을 깨뜨려 보상이 든 우편이 아예 안 보였다.
        child: Stack(
          alignment: Alignment.center,
          children: [
            DefaultTextStyle.merge(
              style: TextStyle(
                // A button that cannot be pressed reads in ink: white on the
                // pale grey all but vanished.
                color: !enabled || quiet
                    ? Cartoon.ink
                    : light
                    ? Cartoon.inkOn(color)
                    : Colors.white,
              ),
              child: widget.child,
            ),
          ],
        ),
      ),
    );
    final padded = Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: button,
    );
    return widget.expand
        ? SizedBox(width: double.infinity, child: padded)
        : padded;
  }
}

/// 둥둥 떠다니는 장식(로고 등). 위아래로 천천히 흔들린다.
class CartoonFloat extends StatefulWidget {
  const CartoonFloat({super.key, required this.child, this.amplitude = 6});

  final Widget child;
  final double amplitude;

  @override
  State<CartoonFloat> createState() => _CartoonFloatState();
}

class _CartoonFloatState extends State<CartoonFloat>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value * 2 * math.pi;
        return Transform.translate(
          offset: Offset(0, math.sin(t) * widget.amplitude),
          child: Transform.rotate(angle: math.sin(t) * 0.03, child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// 처음 나타날 때 조금 아래에서 스며들듯 올라온다. [delay] 로 여러 개를 차례로
/// 띄울 수 있다. 튕기지 않는다. '동작 줄이기'를 켠 기기에서는 바로 보인다.
///
/// 목록 안에서도 한 번만 재생한다: 화면 밖으로 밀렸다가 돌아온 항목이 다시
/// 등장하지 않도록 상태를 살려 둔다.
class CartoonEntrance extends StatefulWidget {
  const CartoonEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.from = const Offset(0, 24),
    this.pop = true,
  });

  final Widget child;
  final Duration delay;

  /// 시작 위치(최종 위치 기준 px). 실제로는 절반만 움직인다.
  final Offset from;

  /// true 면 아주 살짝 커지며(튕김 없이), false 면 올라오기만.
  final bool pop;

  @override
  State<CartoonEntrance> createState() => _CartoonEntranceState();
}

class _CartoonEntranceState extends State<CartoonEntrance>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  Timer? _timer;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = still ? 1.0 : Curves.easeOutCubic.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: widget.from * (0.5 * (1 - t)),
            child: Transform.scale(
              scale: widget.pop ? 0.96 + 0.04 * t : 1.0,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// 누르는 동안 눌려 들어가고, 떼면 탄성 있게 되돌아온다.
class CartoonPressable extends StatefulWidget {
  const CartoonPressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.92,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<CartoonPressable> createState() => _CartoonPressableState();
}

class _CartoonPressableState extends State<CartoonPressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1.0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : Duration(milliseconds: _down ? 70 : 160),
        curve: _down ? Curves.easeOut : Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// 숨 쉬듯 아주 살짝 커졌다 작아진다 — "여기를 눌러" 라는 신호.
class CartoonPulse extends StatefulWidget {
  const CartoonPulse({super.key, required this.child, this.amount = 0.02});

  final Widget child;
  final double amount;

  @override
  State<CartoonPulse> createState() => _CartoonPulseState();
}

class _CartoonPulseState extends State<CartoonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        scale: 1 + widget.amount * Curves.easeInOut.transform(_c.value),
        child: child,
      ),
    );
  }
}

/// 카툰 테마: 다이얼로그·시트·버튼·입력창·스위치를 한 번에 같은 결로 만든다.
///
/// 화면 하나를 `Theme(data: cartoonTheme(...))` 로 감싸면, 그 화면에서 연
/// showDialog / showModalBottomSheet 도 이 테마를 물려받는다(Flutter 가
/// 호출한 context 의 테마를 캡처한다). 화면별로 대화상자를 일일이 고치지 않아도
/// 되고, 나중에 앱 전체 테마로 올리기도 쉽다.
ThemeData cartoonTheme(ThemeData base) {
  final ink = Cartoon.ink;
  TextStyle themed(double size, {Color? color}) =>
      TextStyle(fontFamily: Cartoon.font, fontSize: size, color: color ?? ink);
  final side = BorderSide(color: Cartoon.accent, width: 1.6);
  RoundedRectangleBorder shape(double r) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c, width: w),
  );
  return base.copyWith(
    dialogTheme: DialogThemeData(
      backgroundColor: Cartoon.popupPaper,
      surfaceTintColor: Colors.transparent,
      shape: shape(28),
      titleTextStyle: themed(
        TypeScale.headline,
      ).copyWith(fontWeight: FontWeight.w800),
      contentTextStyle: base.textTheme.bodyMedium?.copyWith(
        color: ink,
        fontSize: TypeScale.bodyLarge,
        height: 1.5,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Cartoon.popupPaper,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: Cartoon.accent,
        foregroundColor: Colors.white,
        elevation: 0,
        textStyle: themed(TypeScale.bodyLarge, color: Colors.white),
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: shape(22),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ink,
        textStyle: themed(TypeScale.bodyLarge),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Cartoon.accent,
        foregroundColor: Colors.white,
        elevation: 0,
        textStyle: themed(TypeScale.bodyLarge, color: Colors.white),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: shape(22),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Cartoon.paper,
      surfaceTintColor: Colors.transparent,
      shape: shape(16),
      textStyle: themed(TypeScale.bodyLarge),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        textStyle: themed(TypeScale.bodyLarge),
        side: side,
        shape: shape(22),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Cartoon.paper,
      hintStyle: TextStyle(color: ink.withValues(alpha: 0.4)),
      border: border(Cartoon.hairline, 1.4),
      enabledBorder: border(Cartoon.hairline, 1.4),
      focusedBorder: border(Cartoon.accent, 2),
      errorBorder: border(Cartoon.red, 1.6),
      focusedErrorBorder: border(Cartoon.red, 2),
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : Cartoon.paper,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Cartoon.accent
            : ink.withValues(alpha: 0.12),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Cartoon.paper,
      contentTextStyle: themed(TypeScale.bodyLarge),
      behavior: SnackBarBehavior.floating,
      elevation: 4,
      insetPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: shape(18),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: Cartoon.accent,
      thumbColor: Cartoon.accent,
    ),
    dividerTheme: DividerThemeData(
      color: ink.withValues(alpha: 0.12),
      thickness: 1.5,
    ),
  );
}

/// 한 번 터지는 색종이. 부모 가운데에서 위로 솟았다가 흩날리며 떨어진다.
/// 터치는 통과시킨다. 구매 완료 같은 축하 장면 뒤에 깐다.
class CartoonConfetti extends StatefulWidget {
  const CartoonConfetti({super.key, this.seed = 1, this.count = 54});

  final int seed;
  final int count;

  @override
  State<CartoonConfetti> createState() => _CartoonConfettiState();
}

class _CartoonConfettiState extends State<CartoonConfetti>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          painter: _ConfettiPainter(_c.value, widget.seed, widget.count),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.seed, this.count);

  final double t;
  final int seed;
  final int count;

  static const _colors = [
    Color(0xFFFFD43B),
    Color(0xFFFF8A65),
    Color(0xFF4DD0E1),
    Color(0xFFBA68C8),
    Color(0xFFFFFFFF),
    Color(0xFFAED581),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final rng = math.Random(seed * 7919 + 17);
    for (var i = 0; i < count; i++) {
      final ang = -math.pi / 2 + (rng.nextDouble() - 0.5) * 3.8;
      final speed = 160 + rng.nextDouble() * 260;
      final spin = (rng.nextDouble() - 0.5) * 18;
      final w = 6 + rng.nextDouble() * 6;
      final color = _colors[rng.nextInt(_colors.length)];
      final delay = rng.nextDouble() * 0.1;
      final tt = ((t - delay) / 0.9).clamp(0.0, 1.0);
      if (t < delay || tt >= 1) continue;
      final dist = speed * Curves.easeOut.transform(tt) * 1.1;
      final pos = Offset(
        c.dx + math.cos(ang) * dist,
        c.dy + math.sin(ang) * dist + 340 * tt * tt,
      );
      final alpha = 1 - ((tt - 0.7) / 0.3).clamp(0.0, 1.0);
      canvas
        ..save()
        ..translate(pos.dx, pos.dy)
        ..rotate(spin * tt)
        ..scale(1, math.cos(tt * 14 + i).abs() * 0.8 + 0.2);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.6),
        Paint()..color = color.withValues(alpha: alpha),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// 마스코트를 둘러 불빛이 도는 로딩 그림(assets/spinner.webp).
/// '동작 줄이기'를 켠 기기에는 멈춘 마스코트를 보여 준다.
class CartoonLoader extends StatelessWidget {
  const CartoonLoader({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    MediaQuery.disableAnimationsOf(context)
        ? 'assets/spinner_still.webp'
        : 'assets/spinner.webp',
    width: size,
    height: size,
    gaplessPlayback: true,
    excludeFromSemantics: true,
  );
}

/// "연결 중" 뒤에 점 세 개가 차례로 밝아진다.
class CartoonDotsText extends StatefulWidget {
  const CartoonDotsText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  State<CartoonDotsText> createState() => _CartoonDotsTextState();
}

class _CartoonDotsTextState extends State<CartoonDotsText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? Cartoon.text(size: TypeScale.title);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(
          child: Text(widget.text, style: style, textAlign: TextAlign.center),
        ),
        const SizedBox(width: 3),
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 3, bottom: 4),
                  child: Opacity(
                    opacity: MediaQuery.disableAnimationsOf(context)
                        ? 1
                        : 0.25 +
                              0.75 *
                                  math.max(
                                    0.0,
                                    math.sin(
                                      (_c.value * 2 * math.pi) - i * 0.9,
                                    ),
                                  ),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: style.color ?? Cartoon.ink,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 연결·로그인 중 화면에 올리는 안내 카드: 마스코트 로더 + 제목 + 부제.
class CartoonLoadingCard extends StatelessWidget {
  const CartoonLoadingCard({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return CartoonEntrance(
      from: const Offset(0, 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.symmetric(horizontal: 28),
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
        decoration: Cartoon.panelDecoration(radius: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CartoonLoader(size: 104),
            const SizedBox(height: 10),
            CartoonDotsText(title),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: Cartoon.userText(
                  size: TypeScale.body,
                  weight: FontWeight.w500,
                  color: Cartoon.ink.withValues(alpha: 0.78),
                  height: 1.4,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
