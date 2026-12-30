import 'package:flutter_test/flutter_test.dart';
import 'package:tichu_online/l10n/app_localizations_ko.dart';
import 'package:tichu_online/models/tichu_fx_detector.dart';
import 'package:tichu_online/widgets/tichu_effects.dart';
import 'package:tichu_online/widgets/tichu_fx_events.dart';

void main() {
  test('네 명의 티츄 결과는 1등 안내보다 우선한다', () {
    var id = 0;
    final active = <TichuFxEvent>[];
    appendTichuFx(
      active,
      buildTichuFxEvents(
        [
          TichuFxSignal(TichuFxKind.finished, 'A', rank: 1),
          TichuFxSignal(TichuFxKind.tichuSuccess, 'A', large: true),
          for (final name in ['B', 'C', 'D'])
            TichuFxSignal(TichuFxKind.tichuFail, name, large: name == 'D'),
        ],
        L10nKo(),
        () => ++id,
      ),
    );
    expect(
      {for (final e in active) e.subtitle: e.score},
      {'A': '+200', 'B': '−100', 'C': '−100', 'D': '−200'},
    );
  });

  test('1등만 띄우고 2~4등은 띄우지 않는다', () {
    var seq = 0;
    final events = buildTichuFxEvents(
      [
        for (var r = 1; r <= 4; r++)
          TichuFxSignal(TichuFxKind.finished, '홍길동', rank: r),
      ],
      L10nKo(),
      () => ++seq,
    );
    expect(events.length, 1);
    expect(events.first.title, '홍길동 1등!');
  });
}
