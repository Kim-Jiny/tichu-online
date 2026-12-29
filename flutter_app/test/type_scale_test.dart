import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Sizes come from theme/type_scale.dart, never from a number at the call site.
void main() {
  test('no hard-coded font sizes in lib/', () {
    final literal = RegExp(
      r'(fontSize:\s*|Cartoon\.(text|userText|outlinedText)\(\s*(\S+,\s*)?size:\s*)\d',
    );
    final offenders = <String>[
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          for (final m in literal.allMatches(file.readAsStringSync()))
            '${file.path}: ${m[0]}',
    ];
    expect(offenders, isEmpty, reason: 'use a TypeScale step');
  });

  test('Jua is gone', () {
    expect(File('pubspec.yaml').readAsStringSync().contains('Jua'), isFalse);
  });
}
