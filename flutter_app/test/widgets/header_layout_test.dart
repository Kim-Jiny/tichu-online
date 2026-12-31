import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tichu_online/widgets/header_layout.dart';

void main() {
  Future<void> pump(WidgetTester t, {required double actions}) => t.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 300,
          child: HeaderLayout(
            back: const SizedBox(width: 44, height: 44),
            title: const FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SizedBox(key: Key('title'), width: 120, height: 30),
            ),
            actions: SizedBox(key: const Key('a'), width: actions, height: 44),
          ),
        ),
      ),
    ),
  );

  testWidgets('the title stays beside the buttons while it can be read', (
    t,
  ) async {
    await pump(t, actions: 100);
    expect(t.getTopLeft(find.byKey(const Key('title'))).dx, 54);
    expect(t.getTopLeft(find.byKey(const Key('title'))).dy, lessThan(44));
    expect(t.getTopRight(find.byKey(const Key('a'))).dx, 300);
  });

  testWidgets('and takes its own line when they crowd it out', (t) async {
    await pump(t, actions: 200);
    expect(t.getTopLeft(find.byKey(const Key('title'))), const Offset(0, 52));
    expect(t.getSize(find.byType(HeaderLayout)).height, 82);
  });
}
