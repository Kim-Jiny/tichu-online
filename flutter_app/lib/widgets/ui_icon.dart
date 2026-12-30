import 'package:flutter/material.dart';

/// One picture from the drawn icon set in assets/ui/ (192px square each).
class UiIcon extends StatelessWidget {
  const UiIcon(this.name, {super.key, this.size = 24});

  /// File name without the extension, e.g. `trophy`.
  final String name;
  final double size;

  static String assetFor(String name) => 'assets/ui/$name.webp';

  @override
  Widget build(BuildContext context) => Image.asset(
    assetFor(name),
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.medium,
    // A missing file must leave a gap, not a broken-image box.
    errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
  );
}
