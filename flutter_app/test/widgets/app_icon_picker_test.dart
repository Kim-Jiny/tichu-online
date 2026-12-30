import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tichu_online/l10n/app_localizations.dart';
import 'package:tichu_online/services/app_icon_service.dart';
import 'package:tichu_online/widgets/app_icon_picker.dart';

class _Fake implements AppIconService {
  _Fake({this.works = true});

  final bool works;
  final asked = <String>[];

  @override
  Future<String?> current() async => 'default';

  @override
  Future<bool> select(String icon) async {
    asked.add(icon);
    return works;
  }
}

Widget _app(AppIconService service) => MaterialApp(
  locale: const Locale('ko'),
  localizationsDelegates: L10n.localizationsDelegates,
  supportedLocales: L10n.supportedLocales,
  home: Scaffold(body: AppIconPicker(service: service)),
);

bool _selected(WidgetTester t, String name) => t
    .widget<Semantics>(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == name,
      ),
    )
    .properties
    .selected!;

void main() {
  testWidgets('지금 아이콘이 골라져 있고, 누르면 바뀐다', (t) async {
    final service = _Fake();
    await t.pumpWidget(_app(service));
    await t.pump();
    expect(_selected(t, '기본'), isTrue);

    await t.tap(find.bySemanticsLabel('골드'));
    await t.pumpAndSettle();
    expect(service.asked, ['gold']);
    expect(_selected(t, '골드'), isTrue);
    expect(_selected(t, '기본'), isFalse);

    // 이미 고른 것은 다시 묻지 않는다.
    await t.tap(find.bySemanticsLabel('골드'));
    await t.pumpAndSettle();
    expect(service.asked, ['gold']);
  });

  testWidgets('바꾸지 못하면 알리고 그대로 둔다', (t) async {
    await t.pumpWidget(_app(_Fake(works: false)));
    await t.pump();
    await t.tap(find.bySemanticsLabel('민트'));
    await t.pump();
    await t.pump();
    expect(find.text('아이콘을 바꾸지 못했어요'), findsOneWidget);
    expect(_selected(t, '기본'), isTrue);
  });
}
