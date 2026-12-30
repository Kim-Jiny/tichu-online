import 'package:flutter/material.dart';

import '../theme/cartoon.dart';

/// The app's on/off toggle: a filled pill in the theme's button colour with a
/// cream knob that stays the same size either way. A null [onChanged] dims it.
class GameSwitch extends StatelessWidget {
  const GameSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  static const _duration = Duration(milliseconds: 180);
  static const _width = 52.0;
  static const _height = 30.0;
  static const _knob = 24.0;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final accent = Cartoon.popupAccent;
    final off = Cartoon.ink.withValues(alpha: 0.16);
    return Semantics(
      toggled: value,
      enabled: change != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: change == null ? null : () => change(!value),
        child: Opacity(
          opacity: change == null ? 0.45 : 1,
          // Taller than the pill so a finger does not have to be exact.
          child: SizedBox(
            width: _width,
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: _duration,
                width: _width,
                height: _height,
                padding: const EdgeInsets.all((_height - _knob) / 2),
                decoration: BoxDecoration(
                  // Two stops either way, so turning it on fades smoothly.
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: value
                        ? [Color.lerp(accent, Colors.white, 0.22)!, accent]
                        : [off, off],
                  ),
                  borderRadius: BorderRadius.circular(_height / 2),
                ),
                child: AnimatedAlign(
                  duration: _duration,
                  curve: Curves.easeOutCubic,
                  alignment: value
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    width: _knob,
                    height: _knob,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFFCF5),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x403C1E10),
                          blurRadius: 4,
                          offset: Offset(0, 2),
                        ),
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
