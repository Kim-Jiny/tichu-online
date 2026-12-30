import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';

enum TichuCall {
  small,
  large;

  static TichuCall? fromFlags({required bool small, required bool large}) =>
      large
      ? TichuCall.large
      : small
      ? TichuCall.small
      : null;

  Color get light => this == large ? Cartoon.red : Cartoon.blue;
  Color get ink =>
      this == large ? const Color(0xFF981E31) : const Color(0xFF104993);
}

/// Behind the avatar only. Outside the layout so the hand and nickname keep
/// their full space, and the turn/viewing border can still be seen.
class TichuCallHalo extends StatelessWidget {
  const TichuCallHalo({super.key, required this.call, required this.diameter});
  final TichuCall call;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final inset = -diameter * .45;
    final color = call.light;
    return Positioned.fill(
      left: inset,
      top: inset,
      right: inset,
      bottom: inset,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              stops: const [.50, .55, .58, .66, 1],
              colors: [
                call.ink,
                Color.lerp(color, Colors.white, .6)!,
                color,
                color.withValues(alpha: .56),
                color.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TichuCallBadge extends StatelessWidget {
  const TichuCallBadge({
    super.key,
    required this.call,
    this.size = TypeScale.caption,
  });
  final TichuCall call;
  final double size;

  @override
  Widget build(BuildContext context) {
    final large = call == TichuCall.large;
    final l10n = L10n.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: call.ink,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white, width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 7, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              large ? Icons.local_fire_department_rounded : Icons.bolt_rounded,
              color: Cartoon.yellow,
              size: size + 2,
            ),
            const SizedBox(width: 1),
            Text(
              large ? l10n.gameBadgeLarge : l10n.gameBadgeSmall,
              style: Cartoon.text(size: size, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}
