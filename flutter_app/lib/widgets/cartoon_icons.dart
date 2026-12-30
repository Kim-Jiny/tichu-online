import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'host_crown.dart';
import 'ui_icon.dart';

// 예전에 벡터로 직접 그리던 자리들. 이름은 그대로 두고 그림만 새 아이콘 세트를 쓴다.

/// The art is square, so it takes the longer side of the old box and may
/// spill past the shorter one without moving anything around it.
Widget _boxed(String art, double width, double height) {
  final side = math.max(width, height);
  return SizedBox(
    width: width,
    height: height,
    child: OverflowBox(
      minWidth: side,
      maxWidth: side,
      minHeight: side,
      maxHeight: side,
      child: UiIcon(art, size: side),
    ),
  );
}

/// 랭크전 표시: 트로피.
class RankedIcon extends StatelessWidget {
  const RankedIcon({super.key, this.width = 20, this.height = 18});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => _boxed('trophy', width, height);
}

/// 봇 교체 허용: 로봇.
class BotSwapIcon extends StatelessWidget {
  const BotSwapIcon({super.key, this.width = 20, this.height = 18});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => _boxed('robot', width, height);
}

/// 비공개 방: 자물쇠.
class LockIcon extends StatelessWidget {
  const LockIcon({super.key, this.width = 20, this.height = 20});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => _boxed('lock', width, height);
}

/// 관전: 눈.
class EyeIcon extends StatelessWidget {
  const EyeIcon({super.key, this.width = 24, this.height = 18});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => _boxed('eye', width, height);
}

/// 예전 이미지 경로로 부르던 곳을 위한 연결: 새로 그린 아이콘이 있으면 그것을 준다.
Widget? cartoonIconForAsset(String asset, {double? width, double? height}) {
  if (asset.endsWith('lankIcon.webp')) {
    return RankedIcon(width: width ?? 20, height: height ?? 18);
  }
  if (asset.endsWith('allowBotReplacement.webp')) {
    return BotSwapIcon(width: width ?? 20, height: height ?? 18);
  }
  if (asset.endsWith('private.webp')) {
    return LockIcon(width: width ?? 20, height: height ?? 20);
  }
  if (asset.endsWith('allowSpectators.webp')) {
    return EyeIcon(width: width ?? 24, height: height ?? 18);
  }
  if (asset.endsWith('crown.webp')) {
    return HostCrown(size: width ?? 34);
  }
  return null;
}

/// 룰북.
class RulebookIcon extends StatelessWidget {
  const RulebookIcon({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) => UiIcon('rulebook', size: size);
}

/// 룰북 섹션 제목 앞에 붙는 그림들. 이름이 곧 assets/ui/ 의 파일 이름이다.
enum RuleGlyphKind {
  goal,
  cards,
  megaphone,
  order,
  combos,
  bomb,
  score,
  trophy,
  eye,
  gavel,
  ban,
  people,
  swap,
  sparkle,
  target,
  star,
  puzzle,
  check,
}

class RuleGlyph extends StatelessWidget {
  const RuleGlyph(this.kind, {super.key, this.size = 28});

  final RuleGlyphKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => UiIcon(kind.name, size: size);
}
