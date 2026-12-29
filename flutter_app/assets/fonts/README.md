# fonts

앱의 글꼴은 Pretendard 하나다 (SIL OFL 1.1, `OFL.txt`).

- 앱(네이티브): 여기의 TTF 두 벌. `web/fonts` 의 woff2 를 fontTools 로 풀기만 한 것
- 웹: `web/fonts` 의 woff2

둘 다 `lib/main.dart` 의 `_loadFonts` 가 `Pretendard` 라는 이름으로 올린다.
pubspec 의 `fonts:` 에 넣지 않는 이유는 웹이 TTF 까지 받지 않게 하기 위해서다.

글씨 크기는 `lib/theme/type_scale.dart` 의 단계만 쓴다.
