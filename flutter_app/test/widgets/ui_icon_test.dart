import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tichu_online/widgets/cartoon_icons.dart';
import 'package:tichu_online/widgets/host_crown.dart';

void main() {
  // The icons keep the old boxes and draw a square inside them. In a parent
  // that forces a bigger size that once produced min > max and drew nothing.
  testWidgets('icons still draw inside a larger fixed box', (t) async {
    for (final icon in const <Widget>[
      RankedIcon(),
      BotSwapIcon(),
      LockIcon(),
      EyeIcon(),
      HostCrown(),
    ]) {
      await t.pumpWidget(
        MaterialApp(
          home: Center(child: SizedBox(width: 28, height: 28, child: icon)),
        ),
      );
      expect(t.takeException(), isNull, reason: '${icon.runtimeType}');
      expect(t.getSize(find.byType(Image)).width, greaterThan(0));
    }
  });
}
