import 'package:flutter/widgets.dart';

/// Korean wraps between any two syllables, which leaves "사용할까 / 요?" in a
/// centred question. A word joiner between them moves the break to the space.
/// A word wider than its line still breaks, as it must.
String keepWords(BuildContext context, String text) {
  if (Localizations.localeOf(context).languageCode != 'ko') return text;
  return text.replaceAllMapped(_insideKoreanWord, (m) => '${m[0]}\u2060');
}

final _insideKoreanWord = RegExp(r'[가-힣](?=[가-힣?!.,~])');
