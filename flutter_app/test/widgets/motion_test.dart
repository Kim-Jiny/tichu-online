import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tichu_online/theme/cartoon.dart';

double _opacity(WidgetTester t, String text) => t
    .widget<Opacity>(
      find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first,
    )
    .opacity;

Widget _app(Widget child, {bool still = false}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: Scaffold(body: child),
    ),
  ),
);

void main() {
  testWidgets('등장은 0.3초 안에 끝나고 넘치지 않는다', (t) async {
    await t.pumpWidget(_app(const CartoonEntrance(child: Text('a'))));
    var peak = 0.0;
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 16));
      final scale = t
          .widget<Transform>(
            find
                .ancestor(of: find.text('a'), matching: find.byType(Transform))
                .first,
          )
          .transform
          .getMaxScaleOnAxis();
      if (scale > peak) peak = scale;
    }
    expect(peak, lessThanOrEqualTo(1.0));
    expect(_opacity(t, 'a'), 1.0);
  });

  testWidgets('동작 줄이기를 켜면 처음부터 다 보인다', (t) async {
    await t.pumpWidget(
      _app(const CartoonEntrance(child: Text('a')), still: true),
    );
    expect(_opacity(t, 'a'), 1.0);
    await t.pumpAndSettle();
  });

  testWidgets('목록에서 밀려났다 돌아와도 다시 재생하지 않는다', (t) async {
    final scroll = ScrollController();
    await t.pumpWidget(
      _app(
        ListView.builder(
          controller: scroll,
          itemCount: 60,
          itemBuilder: (_, i) => CartoonEntrance(
            child: SizedBox(height: 80, child: Text('item $i')),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    scroll.jumpTo(3000);
    await t.pumpAndSettle();
    scroll.jumpTo(0);
    await t.pump();
    expect(_opacity(t, 'item 0'), 1.0);
  });
}
