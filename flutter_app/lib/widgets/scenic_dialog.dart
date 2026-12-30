import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'scenic_lobby.dart';
import 'scenic_table.dart';

/// The decisions asked for over a game board: the same plum glass and gold as
/// the nameplates and the chat.
class ScenicCard extends StatelessWidget {
  const ScenicCard({
    super.key,
    required this.child,
    this.margin,
    this.padding = const EdgeInsets.fromLTRB(18, 18, 18, 16),
    this.maxWidth = 360,
  });

  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry padding;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      constraints: BoxConstraints(maxWidth: maxWidth),
      decoration: BoxDecoration(
        color: Cartoon.popupGlass(const Color(0xE6241832)),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scenicGlassEdge),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// The gold heading of a [ScenicCard].
class ScenicTitle extends StatelessWidget {
  const ScenicTitle(this.text, {super.key, this.size = TypeScale.headline});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: Cartoon.text(size: size, color: scenicGold, height: 1.3),
  );
}

/// The body line under a [ScenicTitle].
class ScenicMessage extends StatelessWidget {
  const ScenicMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: Cartoon.text(
      size: TypeScale.bodyLarge,
      color: scenicHudInk,
      height: 1.45,
    ),
  );
}

enum ScenicButtonKind {
  /// The thing you came to do.
  go,

  /// Backing out, or declining.
  plain,

  /// A card rank to name.
  rank,
}

class ScenicButton extends StatelessWidget {
  const ScenicButton({
    super.key,
    required this.label,
    required this.onTap,
    this.kind = ScenicButtonKind.go,
    this.height = 46,
  });

  final String label;

  /// Null dims the button and ignores taps.
  final VoidCallback? onTap;
  final ScenicButtonKind kind;
  final double height;

  @override
  Widget build(BuildContext context) {
    const plumInk = Color(0xFF3A2A40);
    final rank = kind == ScenicButtonKind.rank;
    final ink = switch (kind) {
      ScenicButtonKind.go => Colors.white,
      ScenicButtonKind.plain => scenicHudInk,
      ScenicButtonKind.rank => plumInk,
    };
    final button = Semantics(
      button: true,
      enabled: onTap != null,
      child: CartoonPressable(
        onTap: onTap,
        child: Container(
          height: height,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: rank ? 0 : 16),
          decoration: BoxDecoration(
            color: switch (kind) {
              ScenicButtonKind.go => null,
              ScenicButtonKind.plain => const Color(0x2EFFF4DF),
              ScenicButtonKind.rank => const Color(0xFFFFF4DF),
            },
            gradient: kind == ScenicButtonKind.go
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFF0743A), Color(0xFFD94A1E)],
                  )
                : null,
            borderRadius: BorderRadius.circular(rank ? 10 : height / 2),
            border: kind == ScenicButtonKind.plain
                ? Border.all(color: scenicGlassEdge)
                : null,
            boxShadow: kind == ScenicButtonKind.plain
                ? null
                : const [
                    BoxShadow(color: Color(0x55000000), offset: Offset(0, 3)),
                  ],
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: Cartoon.text(size: TypeScale.title, color: ink),
            ),
          ),
        ),
      ),
    );
    return onTap == null ? Opacity(opacity: 0.45, child: button) : button;
  }
}

/// A yes-or-no question, for [showDialog].
class ScenicConfirmDialog extends StatelessWidget {
  const ScenicConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.onConfirm,
  });

  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(32),
      child: ScenicCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScenicTitle(title),
            const SizedBox(height: 10),
            ScenicMessage(message),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: ScenicButton(
                    label: cancelLabel,
                    kind: ScenicButtonKind.plain,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ScenicButton(
                    label: confirmLabel,
                    onTap: () {
                      Navigator.of(context).pop();
                      onConfirm();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
