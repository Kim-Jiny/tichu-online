import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tichu_online/l10n/app_localizations.dart';
import 'package:tichu_online/widgets/tichu_call.dart';

void main() {
  test('no call is unmarked, and large takes priority', () {
    expect(TichuCall.fromFlags(small: false, large: false), isNull);
    expect(TichuCall.fromFlags(small: true, large: false), TichuCall.small);
    expect(TichuCall.fromFlags(small: true, large: true), TichuCall.large);
  });
  for (final locale in L10n.supportedLocales) {
    testWidgets('call labels and seat size in ${locale.languageCode}', (
      tester,
    ) async {
      final key = GlobalKey();
      var taps = 0;
      Widget host(bool pending) => MaterialApp(
        locale: locale,
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final call in TichuCall.values)
                  SizedBox(
                    width: 72,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          key: call == TichuCall.small ? key : null,
                          clipBehavior: Clip.none,
                          children: [
                            if (pending)
                              TichuCallHalo(call: call, diameter: 50),
                            GestureDetector(
                              onTap: () => taps++,
                              behavior: HitTestBehavior.opaque,
                              child: const SizedBox.square(dimension: 50),
                            ),
                          ],
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            children: [
                              TichuCallBadge(call: call),
                              if (!pending) const Text('#1'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpWidget(host(true));
      await tester.pumpAndSettle();
      final labels = L10n.of(key.currentContext!);
      expect(find.text(labels.gameBadgeSmall), findsOneWidget);
      expect(find.text(labels.gameBadgeLarge), findsOneWidget);
      expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_rounded), findsOneWidget);
      expect(tester.getSize(find.byKey(key)), const Size.square(50));
      await tester.tap(find.byKey(key));
      expect(taps, 1);
      await tester.pumpWidget(host(false));
      expect(find.byType(TichuCallHalo), findsNothing);
      expect(find.byType(TichuCallBadge), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }
}
