import 'package:flutter_test/flutter_test.dart';
import 'package:tichu_online/widgets/legal_text_dialog.dart';

void main() {
  test('articles head the terms and their numbered lines stay items', () {
    final sections = splitLegalText(
      '티추 온라인 이용약관\n\n제 1 조 (목적)\n본 약관은 …\n\n제 2 조 (정의)\n'
      '1. "서비스"란 게임을 말합니다.\n  - 하위 항목\n\n부칙\n시행합니다.',
    );
    expect(sections.map((s) => s.heading), ['제 1 조 (목적)', '제 2 조 (정의)', '부칙']);
    expect(sections[1].lines, ['1. "서비스"란 게임을 말합니다.', '  - 하위 항목']);
  });

  test('a policy without articles is headed by its numbers', () {
    final sections = splitLegalText(
      '개인정보처리방침\n\n1. 수집하는 개인정보 항목\n- 필수: 아이디\n\n'
      '2. 개인정보의 수집 및 이용 목적\n- 회원 식별',
    );
    expect(sections.map((s) => s.heading), [
      '1. 수집하는 개인정보 항목',
      '2. 개인정보의 수집 및 이용 목적',
    ]);
  });
}
