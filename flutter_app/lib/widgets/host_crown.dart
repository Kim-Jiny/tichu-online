import 'package:flutter/material.dart';

import 'ui_icon.dart';

/// 방장 왕관.
class HostCrown extends StatelessWidget {
  /// 그려지는 너비. 높이는 너비의 0.8배.
  final double size;

  const HostCrown({super.key, this.size = 22});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.8,
      child: OverflowBox(
        minWidth: size,
        maxWidth: size,
        minHeight: size,
        maxHeight: size,
        child: UiIcon('crown', size: size),
      ),
    );
  }
}
