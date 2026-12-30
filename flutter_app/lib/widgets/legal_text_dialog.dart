import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'app_sheet.dart';
import 'notice_body.dart';
import 'option_list.dart';
import 'scenic_page.dart';

/// 이용약관 / 개인정보처리방침 화면.
///
/// 긴 글이고 "그중 한 조항"을 찾으러 여는 일이 많아서, 창이 아니라 화면 전체를
/// 쓰고 오른쪽 위의 목차에서 바로 건너뛴다. 서버에서 받은 글자는 고치지 않고,
/// 제목과 목록만 알아보고 모양을 준다.
void showLegalText(
  BuildContext context, {
  required String title,
  required bool isTermsOfService,
}) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) =>
          LegalTextPage(title: title, isTermsOfService: isTermsOfService),
    ),
  );
}

/// One heading and the lines under it. The text before the first heading has
/// none.
class LegalSection {
  LegalSection(this.heading, this.lines);
  final String? heading;
  final List<String> lines;
}

/// 제N조 · Article N · § N · 마크다운 제목.
final _articleRe = RegExp(
  r'^(?:#{1,3}\s+.+|제\s*\d+\s*조.*|Article\s+\d+.*|Artikel\s+\d+.*|§\s*\d+.*)$',
);

/// "3. 개인정보의 보유 및 이용 기간": short, not indented, not a sentence.
final _numberedRe = RegExp(r'^\d{1,2}\.\s+\S.{0,60}(?<![.:다])$');

final _titleRe = RegExp(
  r'약관|방침|Terms|Privacy|Datenschutz|Nutzungs',
  caseSensitive: false,
);

/// Splits a plain document into its headed parts.
///
/// A document with 제N조 style headings uses those, and its numbered lines stay
/// list items. One without them (the privacy policy) is headed by its numbers.
List<LegalSection> splitLegalText(String text) {
  final lines = text.replaceAll('\r\n', '\n').split('\n');

  // The first line usually repeats the name already at the top of the page.
  final first = lines.indexWhere((l) => l.trim().isNotEmpty);
  if (first >= 0) {
    final line = lines[first].trim();
    if (line.length <= 40 &&
        _titleRe.hasMatch(line) &&
        !_articleRe.hasMatch(line)) {
      lines.removeAt(first);
    }
  }

  final hasArticles = lines.any((l) => _articleRe.hasMatch(l.trim()));
  bool isHeading(String line) {
    final t = line.trim();
    if (hasArticles) return _articleRe.hasMatch(t) || t == '부칙';
    return _numberedRe.hasMatch(line.trimRight());
  }

  final sections = <LegalSection>[];
  String? heading;
  var body = <String>[];
  void flush() {
    while (body.isNotEmpty && body.first.trim().isEmpty) {
      body.removeAt(0);
    }
    while (body.isNotEmpty && body.last.trim().isEmpty) {
      body.removeLast();
    }
    if (heading != null || body.isNotEmpty) {
      sections.add(LegalSection(heading, body));
    }
    body = <String>[];
  }

  for (final line in lines) {
    if (isHeading(line)) {
      flush();
      heading = line.trim().replaceFirst(RegExp(r'^#{1,3}\s+'), '');
    } else {
      body.add(line);
    }
  }
  flush();
  return sections;
}

class LegalTextPage extends StatefulWidget {
  const LegalTextPage({
    super.key,
    required this.title,
    required this.isTermsOfService,
  });

  final String title;
  final bool isTermsOfService;

  @override
  State<LegalTextPage> createState() => _LegalTextPageState();
}

class _LegalTextPageState extends State<LegalTextPage> {
  String? _splitFor;
  List<LegalSection> _sections = const [];
  List<GlobalKey> _keys = const [];

  void _showContents() {
    final headed = [
      for (var i = 0; i < _sections.length; i++)
        if (_sections[i].heading != null) i,
    ];
    showAppSheet<void>(
      context,
      builder: (sheet) => AppSheet(
        title: L10n.of(context).legalContents,
        child: OptionList(
          options: [
            for (final i in headed)
              OptionRow(
                label: _sections[i].heading!,
                selected: false,
                onTap: () {
                  Navigator.pop(sheet);
                  final target = _keys[i].currentContext;
                  if (target == null) return;
                  Scrollable.ensureVisible(
                    target,
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final game = context.watch<GameService>();
    final text = widget.isTermsOfService
        ? game.eulaContent
        : game.privacyPolicy;
    if (text != null && text.isNotEmpty && text != _splitFor) {
      _splitFor = text;
      _sections = splitLegalText(text);
      _keys = [for (final _ in _sections) GlobalKey()];
    }
    final headings = _sections.where((s) => s.heading != null).length;

    Widget body;
    if (text == null) {
      body = Center(
        child: CircularProgressIndicator(color: Cartoon.popupAccent),
      );
    } else if (text.isEmpty) {
      body = Center(
        child: Text(
          l10n.textViewLoadFailed,
          style: Cartoon.userText(
            size: TypeScale.bodyLarge,
            color: Cartoon.ink.withValues(alpha: 0.78),
          ),
        ),
      );
    } else {
      body = SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < _sections.length; i++)
              _section(_sections[i], _keys[i]),
          ],
        ),
      );
    }

    return ScenicPage(
      title: widget.title,
      trailing: [
        if (headings >= 3)
          ScenicRoundButton(
            icon: Icons.format_list_bulleted_rounded,
            onTap: _showContents,
            label: l10n.legalContents,
          ),
      ],
      child: body,
    );
  }

  Widget _section(LegalSection section, Key key) => Padding(
    key: key,
    padding: const EdgeInsets.only(bottom: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (section.heading != null) ...[
          Text(
            section.heading!,
            style: Cartoon.userText(
              size: TypeScale.title,
              weight: FontWeight.w900,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: 28,
            height: 3,
            decoration: BoxDecoration(
              color: Cartoon.popupAccent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),
        ],
        for (final line in section.lines) _line(line),
      ],
    ),
  );

  /// A line keeps the number or dash it was written with, and its indent.
  Widget _line(String raw) {
    final line = raw.trim();
    if (line.isEmpty) return const SizedBox(height: 10);
    final item = RegExp(r'^([-*•]|\d{1,2}[.)])\s+(.*)$').firstMatch(line);
    final indent = raw.length - raw.trimLeft().length;
    if (item == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: NoticeBody(content: line),
      );
    }
    final mark = item.group(1)!;
    final bullet = !RegExp(r'\d').hasMatch(mark);
    return Padding(
      padding: EdgeInsets.only(left: indent > 0 ? 22 : 0, bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: bullet ? 16 : 24,
            child: Text(
              bullet ? '•' : mark,
              style: Cartoon.userText(
                size: TypeScale.bodyLarge,
                height: 1.7,
                color: Cartoon.ink.withValues(alpha: 0.7),
              ),
            ),
          ),
          Expanded(child: NoticeBody(content: item.group(2)!)),
        ],
      ),
    );
  }
}
