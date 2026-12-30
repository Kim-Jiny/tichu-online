import '../theme/type_scale.dart';
import '../widgets/tichu_special_art.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/game_service.dart';
import '../utils/desktop_web.dart';
import '../l10n/app_localizations.dart';
import '../theme/cartoon.dart';
import '../widgets/cartoon_icons.dart';
import '../widgets/playing_card.dart';
import '../widgets/scenic_page.dart';
import '../widgets/sk_number_card.dart';
import '../widgets/sk_pirate_ability_panel.dart';

/// Opens the rulebook. A page of its own on a phone; on a computer a window
/// over whatever is on screen, so that reading a rule does not leave the table.
Future<void> openRules(BuildContext context, {String? initialGame}) {
  if (!isDesktopWeb) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RulesScreen(initialGame: initialGame)),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: RulesScreen(initialGame: initialGame, inWindow: true),
      ),
    ),
  );
}

/// Rules / "게임설명" screen — accessible from the lobby header.
/// Shows Tichu and Skull King rules with exact card counts. The Skull King
/// tab also lists the optional expansions (Kraken / White Whale / Loot) with
/// their card counts so players understand what a room creator is enabling.
class RulesScreen extends StatefulWidget {
  const RulesScreen({super.key, this.initialGame, this.inWindow = false});

  /// Drawn as the window [openRules] puts up, not as a page.
  final bool inWindow;

  /// 'tichu' · 'skull_king' · 'love_letter' · 'mighty'
  final String? initialGame;

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  late String _selectedGame = _games.contains(widget.initialGame)
      ? widget.initialGame!
      : 'tichu';

  /// 이번 빌드에서 만들어진 섹션들 — 목차 칩이 여기서 만들어진다.
  /// 본문을 먼저 빌드한 뒤 목차를 그리므로, 섹션이 스스로를 등록한다.
  final List<({String title, GlobalKey key})> _toc = [];
  final Map<String, GlobalKey> _sectionKeys = {};
  final Map<String, GlobalKey> _chipKeys = {};
  final GlobalKey _bodyKey = GlobalKey();

  /// Index in [_toc] of the section at the top of the page.
  int _active = 0;

  GlobalKey _chipKey(String title) =>
      _chipKeys.putIfAbsent('$_selectedGame/$title', () => GlobalKey());

  bool _onScroll(ScrollNotification note) {
    if (note.metrics.axis != Axis.vertical) return false;
    final body = _bodyKey.currentContext?.findRenderObject() as RenderBox?;
    if (body == null) return false;
    var active = 0;
    for (final (i, e) in _toc.indexed) {
      final box = e.key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      if (box.localToGlobal(Offset.zero, ancestor: body).dy <= 80) active = i;
    }
    // The last sections are too short to ever reach the top.
    if (note.metrics.pixels >= note.metrics.maxScrollExtent - 4) {
      active = _toc.length - 1;
    }
    if (active != _active) {
      setState(() => _active = active);
      final chip = _chipKey(_toc[active].title).currentContext;
      if (chip != null) {
        Scrollable.ensureVisible(
          chip,
          duration: const Duration(milliseconds: 200),
          alignment: 0.5,
        );
      }
    }
    return false;
  }

  int _sectionIndex = 0;

  void _jumpTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: 0.02,
    );
  }

  @override
  Widget build(BuildContext context) {
    // 본문부터 빌드해서 섹션 목록(목차)을 모은다.
    _toc.clear();
    _sectionIndex = 0;
    final body = switch (_selectedGame) {
      'tichu' => _buildTichuRules(),
      'skull_king' => _buildSkullKingRules(),
      'love_letter' => _buildLoveLetterRules(),
      'mighty' => _buildMightyRules(),
      _ => _buildTichuRules(),
    };
    final content = Column(
      children: [
        // 게임 선택: 드롭다운 대신 네 게임을 한눈에 — 한 번 눌러 바로 전환.
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: ScenicSegment(
            labels: [for (final g in _games) _gameLabel(g)],
            selected: _games.indexOf(_selectedGame),
            onSelect: (i) => setState(() {
              _selectedGame = _games[i];
              _active = 0;
            }),
          ),
        ),
        // 목차: 이 게임의 섹션으로 바로 점프.
        SizedBox(
          height: 40,
          child: SingleChildScrollView(
            key: ValueKey('toc-$_selectedGame'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, e) in _toc.indexed)
                  Padding(
                    key: _chipKey(e.title),
                    padding: const EdgeInsets.only(right: 8),
                    child: CartoonPressable(
                      scale: 0.92,
                      onTap: () => _jumpTo(e.key),
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: i == _active
                              ? Cartoon.popupAccent
                              : Cartoon.ink.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          e.title,
                          style: Cartoon.text(
                            size: TypeScale.caption,
                            color: i == _active ? Colors.white : Cartoon.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          key: _bodyKey,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: SingleChildScrollView(
              // 게임을 바꾸면 새 스크롤로 시작해서 항상 맨 위부터 보여 준다.
              key: ValueKey(_selectedGame),
              padding: EdgeInsets.fromLTRB(
                14,
                6,
                14,
                24 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              child: body,
            ),
          ),
        ),
      ],
    );
    if (!widget.inWindow) {
      return ScenicPage(
        title: L10n.of(context).rulesTitle,
        bottom: const SizedBox.shrink(),
        child: content,
      );
    }
    return Theme(
      data: cartoonTheme(Theme.of(context)),
      child: ScenicSheet(
        colors: scenicPanelColors(context.watch<GameService>()),
        floating: true,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 10, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      L10n.of(context).rulesTitle,
                      style: Cartoon.text(
                        size: TypeScale.headline,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: Cartoon.ink),
                  ),
                ],
              ),
            ),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }

  // ─── Game picker helpers ───────────────────────────────────────────────────

  static const _games = ['tichu', 'skull_king', 'love_letter', 'mighty'];

  String _gameLabel(String key) => switch (key) {
    'tichu' => L10n.of(context).rulesTabTichu,
    'skull_king' => L10n.of(context).rulesTabSkullKing,
    'love_letter' => L10n.of(context).rulesTabLoveLetter,
    'mighty' => L10n.of(context).rulesTabMighty,
    _ => '',
  };

  // ─── TICHU ─────────────────────────────────────────────────────────────────

  Widget _buildTichuRules() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section(
          title: L10n.of(context).rulesTichuGoalTitle,
          child: _RuleText(L10n.of(context).rulesTichuGoalBody),
        ),
        _section(
          title: L10n.of(context).rulesTichuCardGuideTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CardGuide(
                leading: const _GuideNumberFan(),
                name: L10n.of(context).rulesTichuNumberCards,
                sub: L10n.of(context).rulesTichuNumberCardsSub,
                count: 52,
                lines: [],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('special_bird'),
                name: L10n.of(context).rulesTichuMahjong,
                sub: L10n.of(context).rulesTichuMahjongSub,
                count: 1,
                lines: [
                  L10n.of(context).rulesTichuSpecialMahjongLine1,
                  L10n.of(context).rulesTichuSpecialMahjongLine2,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('special_dog'),
                name: L10n.of(context).rulesTichuDog,
                sub: L10n.of(context).rulesTichuDogSub,
                count: 1,
                lines: [
                  L10n.of(context).rulesTichuSpecialDogLine1,
                  L10n.of(context).rulesTichuSpecialDogLine2,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('special_phoenix'),
                name: L10n.of(context).rulesTichuPhoenix,
                sub: L10n.of(context).rulesTichuPhoenixSub,
                count: 1,
                lines: [
                  L10n.of(context).rulesTichuSpecialPhoenixLine1,
                  L10n.of(context).rulesTichuSpecialPhoenixLine2,
                  L10n.of(context).rulesTichuSpecialPhoenixLine3,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('special_dragon'),
                name: L10n.of(context).rulesTichuDragon,
                sub: L10n.of(context).rulesTichuDragonSub,
                count: 1,
                lines: [
                  L10n.of(context).rulesTichuSpecialDragonLine1,
                  L10n.of(context).rulesTichuSpecialDragonLine2,
                ],
              ),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesTichuDeclarationTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RuleText(L10n.of(context).rulesTichuDeclarationBody),
              const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _TichuDeclarationRow(
                        title: L10n.of(context).rulesTichuLargeTichu,
                        when: L10n.of(context).rulesTichuLargeTichuWhen,
                        success: '+200',
                        fail: '-200',
                        accent: Cartoon.onSurface(const Color(0xFFD32F2F)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _TichuDeclarationRow(
                        title: L10n.of(context).rulesTichuSmallTichu,
                        when: L10n.of(context).rulesTichuSmallTichuWhen,
                        success: '+100',
                        fail: '-100',
                        accent: Cartoon.onSurface(const Color(0xFFB35B00)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesTichuFlowTitle,
          child: _RuleText(L10n.of(context).rulesTichuFlowBody),
        ),
        _section(
          title: L10n.of(context).rulesTichuPlayTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RuleText(L10n.of(context).rulesTichuPlayBody),
              const SizedBox(height: 14),
              _ComboRow(
                label: L10n.of(context).rulesTichuComboSingle,
                cards: const ['heart_K'],
              ),
              _ComboRow(
                label: L10n.of(context).rulesTichuComboPair,
                cards: const ['spade_9', 'heart_9'],
              ),
              _ComboRow(
                label: L10n.of(context).rulesTichuComboTriple,
                cards: const ['spade_6', 'heart_6', 'club_6'],
              ),
              _ComboRow(
                label: L10n.of(context).rulesTichuComboFullHouse,
                cards: const [
                  'spade_J',
                  'heart_J',
                  'club_J',
                  'spade_4',
                  'heart_4',
                ],
              ),
              _ComboRow(
                label: L10n.of(context).rulesTichuComboStraight,
                cards: const [
                  'spade_5',
                  'heart_6',
                  'club_7',
                  'diamond_8',
                  'spade_9',
                ],
              ),
              _ComboRow(
                label: L10n.of(context).rulesTichuComboPairSeq,
                cards: const ['spade_7', 'heart_7', 'spade_8', 'club_8'],
              ),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesTichuBombTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ComboRow(
                label: L10n.of(context).rulesTichuComboBombFour,
                cards: const ['spade_10', 'heart_10', 'diamond_10', 'club_10'],
                accent: Cartoon.onSurface(const Color(0xFFE53935)),
              ),
              _ComboRow(
                label: L10n.of(context).rulesTichuComboBombStraightFlush,
                cards: const [
                  'spade_5',
                  'spade_6',
                  'spade_7',
                  'spade_8',
                  'spade_9',
                ],
                accent: Cartoon.onSurface(const Color(0xFFE53935)),
              ),
              const SizedBox(height: 4),
              _RuleText(L10n.of(context).rulesTichuBombBody),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesTichuScoringTitle,
          child: _RuleText(L10n.of(context).rulesTichuScoringBody),
        ),
        _section(
          title: L10n.of(context).rulesTichuWinTitle,
          child: _RuleText(L10n.of(context).rulesTichuWinBody),
        ),
      ],
    );
  }

  // ─── SKULL KING ────────────────────────────────────────────────────────────

  Widget _buildSkullKingRules() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section(
          title: L10n.of(context).rulesSkGoalTitle,
          child: _RuleText(L10n.of(context).rulesSkGoalBody),
        ),
        _section(
          title: L10n.of(context).rulesSkCardGuideTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CardGuide(
                leading: const _GuideSkNumbers(),
                name: L10n.of(context).rulesSkNumberCards,
                sub: L10n.of(context).rulesSkNumberCardsSub,
                count: 52,
                lines: [],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/sk_escape.webp'),
                name: L10n.of(context).rulesSkEscape,
                sub: L10n.of(context).rulesSkEscapeSub,
                count: 5,
                lines: [
                  L10n.of(context).rulesSkSpecialEscapeLine1,
                  L10n.of(context).rulesSkSpecialEscapeLine2,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/sk_pirate1.webp'),
                name: L10n.of(context).rulesSkPirate,
                sub: L10n.of(context).rulesSkPirateSub,
                count: 5,
                lines: [
                  L10n.of(context).rulesSkSpecialPirateLine1,
                  L10n.of(context).rulesSkSpecialPirateLine2,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/sk_mermaid.webp'),
                name: L10n.of(context).rulesSkMermaid,
                sub: L10n.of(context).rulesSkMermaidSub,
                count: 2,
                lines: [
                  L10n.of(context).rulesSkSpecialMermaidLine1,
                  L10n.of(context).rulesSkSpecialMermaidLine2,
                  L10n.of(context).rulesSkSpecialMermaidLine3,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/sk_skull_king.webp'),
                name: L10n.of(context).rulesSkSkullKing,
                sub: L10n.of(context).rulesSkSkullKingSub,
                count: 1,
                lines: [
                  L10n.of(context).rulesSkSpecialSkullKingLine1,
                  L10n.of(context).rulesSkSpecialSkullKingLine2,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/sk_tigress.webp'),
                name: L10n.of(context).rulesSkTigress,
                sub: L10n.of(context).rulesSkTigressSub,
                count: 1,
                highlight: true,
                lines: [
                  L10n.of(context).rulesSkSpecialTigressLine1,
                  L10n.of(context).rulesSkSpecialTigressLine2,
                  L10n.of(context).rulesSkSpecialTigressLine3,
                  L10n.of(context).rulesSkSpecialTigressLine4,
                ],
                extra: const _TigressDisplayPreview(),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const RuleGlyph(RuleGlyphKind.puzzle, size: 24),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      L10n.of(context).rulesSkExpansionTitle,
                      style: Cartoon.text(size: TypeScale.bodyLarge),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _RuleText(L10n.of(context).rulesSkExpansionBody),
              const SizedBox(height: 10),
              _CardGuide(
                leading: const _GuideCardImage('assets/cards/sk_kraken.webp'),
                name: L10n.of(context).rulesSkExpKraken,
                sub: '',
                count: 1,
                lines: [
                  L10n.of(context).rulesSkExpKrakenDesc,
                  L10n.of(context).rulesSkExpCreatureOrder,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: const _GuideCardImage(
                  'assets/cards/sk_white_whale.webp',
                ),
                name: L10n.of(context).rulesSkExpWhiteWhale,
                sub: '',
                count: 1,
                lines: [
                  L10n.of(context).rulesSkExpWhiteWhaleDesc,
                  L10n.of(context).rulesSkExpCreatureOrder,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: const _GuideCardImage('assets/cards/sk_loot.webp'),
                name: L10n.of(context).rulesSkExpLoot,
                sub: '',
                count: 2,
                lines: [L10n.of(context).rulesSkExpLootDesc],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: const _GuideCardImage('assets/cards/sk_pirate2.webp'),
                name: L10n.of(context).rulesSkExpPirate,
                sub: '',
                count: 5,
                lines: [L10n.of(context).rulesSkExpPirateDesc],
              ),
              for (final (i, pirate) in const [
                'rascal',
                'rosie',
                'bendt',
                'harry',
                'juanita',
              ].indexed) ...[
                const SizedBox(height: 10),
                _CardGuide(
                  leading: _GuideCardImage(
                    'assets/cards/sk_pirate${i + 1}.webp',
                  ),
                  name: skPirateName(L10n.of(context), pirate),
                  sub: '',
                  count: 1,
                  lines: [skPirateAbilityDesc(L10n.of(context), pirate)],
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Cartoon.onSurface(
                    const Color(0xFF212121),
                  ).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Cartoon.onSurface(
                      const Color(0xFF212121),
                    ).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const RuleGlyph(RuleGlyphKind.bomb, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: Cartoon.userText(
                            size: TypeScale.body,
                            weight: FontWeight.w500,
                            height: 1.5,
                          ),
                          children: [
                            TextSpan(
                              text: '${L10n.of(context).rulesSkTrumpTitle}\n',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Cartoon.onSurface(
                                  const Color(0xFF212121),
                                ),
                              ),
                            ),
                            TextSpan(text: L10n.of(context).rulesSkTrumpBody),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesSkFlowTitle,
          child: _RuleText(L10n.of(context).rulesSkFlowBody),
        ),
        _section(
          title: L10n.of(context).rulesSkLeadDemoTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _FlowDemo(
                cards: const [
                  _SkMini.special('escape'),
                  _SkMini.number('purple', '5'),
                  _SkMini.next(),
                ],
                caption: L10n.of(context).rulesSkLeadDemoEscape,
                tag: L10n.of(context).rulesSkLeadDemoEscapeTag,
                tagColor: Cartoon.onSurface(const Color(0xFF6A1B9A)),
              ),
              const SizedBox(height: 10),
              _FlowDemo(
                cards: const [
                  _SkMini.special('pirate'),
                  _SkMini.number('purple', '5'),
                  _SkMini.next(),
                ],
                caption: L10n.of(context).rulesSkLeadDemoPirate,
                tag: L10n.of(context).rulesSkLeadDemoPirateTag,
                tagColor: Cartoon.onSurface(const Color(0xFF455A64)),
              ),
              const SizedBox(height: 10),
              _FlowDemo(
                cards: const [
                  _SkMini.special('loot'),
                  _SkMini.number('purple', '9'),
                ],
                caption: L10n.of(context).rulesSkLootDemo,
                tag: L10n.of(context).rulesSkLootDemoTag,
                tagColor: Cartoon.onSurface(const Color(0xFF2E7D32)),
              ),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesSkScoringTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RuleText(L10n.of(context).rulesSkScoringBody),
              const SizedBox(height: 12),
              _ExampleBlock(
                title: L10n.of(context).rulesSkExample1Title,
                setup: L10n.of(context).rulesSkExample1Setup,
                calc: L10n.of(context).rulesSkExample1Calc,
                result: L10n.of(context).rulesSkExample1Result,
                positive: true,
              ),
              const SizedBox(height: 8),
              _ExampleBlock(
                title: L10n.of(context).rulesSkExample2Title,
                setup: L10n.of(context).rulesSkExample2Setup,
                calc: L10n.of(context).rulesSkExample2Calc,
                result: L10n.of(context).rulesSkExample2Result,
                positive: true,
              ),
              const SizedBox(height: 8),
              _ExampleBlock(
                title: L10n.of(context).rulesSkExample3Title,
                setup: L10n.of(context).rulesSkExample3Setup,
                calc: L10n.of(context).rulesSkExample3Calc,
                result: L10n.of(context).rulesSkExample3Result,
                positive: false,
              ),
              const SizedBox(height: 8),
              _ExampleBlock(
                title: L10n.of(context).rulesSkExample4Title,
                setup: L10n.of(context).rulesSkExample4Setup,
                calc: L10n.of(context).rulesSkExample4Calc,
                result: L10n.of(context).rulesSkExample4Result,
                positive: true,
              ),
              const SizedBox(height: 8),
              _ExampleBlock(
                title: L10n.of(context).rulesSkExample5Title,
                setup: L10n.of(context).rulesSkExample5Setup,
                calc: L10n.of(context).rulesSkExample5Calc,
                result: L10n.of(context).rulesSkExample5Result,
                positive: true,
              ),
              const SizedBox(height: 8),
              _ExampleBlock(
                title: L10n.of(context).rulesSkExample6Title,
                setup: L10n.of(context).rulesSkExample6Setup,
                calc: L10n.of(context).rulesSkExample6Calc,
                result: L10n.of(context).rulesSkExample6Result,
                positive: false,
              ),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesSkWinTitle,
          child: _RuleText(L10n.of(context).rulesSkWinBody),
        ),
      ],
    );
  }

  // ─── LOVE LETTER ──────────────────────────────────────────────────────────

  Widget _buildLoveLetterRules() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section(
          title: L10n.of(context).rulesLlGoalTitle,
          child: _RuleText(L10n.of(context).rulesLlGoalBody),
        ),
        _section(
          title: L10n.of(context).rulesLlCardGuideTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CardGuide(
                leading: _GuideCardImage('assets/cards/ll_Guard.webp'),
                name: L10n.of(context).rulesLlGuard,
                sub: L10n.of(context).rulesLlGuardSub,
                count: 5,
                lines: [
                  L10n.of(context).rulesLlEffectGuardLine1,
                  L10n.of(context).rulesLlEffectGuardLine2,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/ll_Spy.webp'),
                name: L10n.of(context).rulesLlSpy,
                sub: L10n.of(context).rulesLlSpySub,
                count: 2,
                lines: [L10n.of(context).rulesLlEffectSpyLine1],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/ll_Baron.webp'),
                name: L10n.of(context).rulesLlBaron,
                sub: L10n.of(context).rulesLlBaronSub,
                count: 2,
                lines: [
                  L10n.of(context).rulesLlEffectBaronLine1,
                  L10n.of(context).rulesLlEffectBaronLine2,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/ll_Handmaid.webp'),
                name: L10n.of(context).rulesLlHandmaid,
                sub: L10n.of(context).rulesLlHandmaidSub,
                count: 2,
                lines: [L10n.of(context).rulesLlEffectHandmaidLine1],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/ll_Prince.webp'),
                name: L10n.of(context).rulesLlPrince,
                sub: L10n.of(context).rulesLlPrinceSub,
                count: 2,
                lines: [
                  L10n.of(context).rulesLlEffectPrinceLine1,
                  L10n.of(context).rulesLlEffectPrinceLine2,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/ll_King.webp'),
                name: L10n.of(context).rulesLlKing,
                sub: L10n.of(context).rulesLlKingSub,
                count: 1,
                lines: [L10n.of(context).rulesLlEffectKingLine1],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/ll_Countess.webp'),
                name: L10n.of(context).rulesLlCountess,
                sub: L10n.of(context).rulesLlCountessSub,
                count: 1,
                lines: [
                  L10n.of(context).rulesLlEffectCountessLine1,
                  L10n.of(context).rulesLlEffectCountessLine2,
                ],
              ),
              const SizedBox(height: 10),
              _CardGuide(
                leading: _GuideCardImage('assets/cards/ll_Princess.webp'),
                name: L10n.of(context).rulesLlPrincess,
                sub: L10n.of(context).rulesLlPrincessSub,
                count: 1,
                lines: [L10n.of(context).rulesLlEffectPrincessLine1],
              ),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesLlFlowTitle,
          child: _RuleText(L10n.of(context).rulesLlFlowBody),
        ),
        _section(
          title: L10n.of(context).rulesLlWinTitle,
          child: _RuleText(L10n.of(context).rulesLlWinBody),
        ),
      ],
    );
  }

  // ─── MIGHTY ──────────────────────────────────────────────────────────────

  Widget _buildMightyRules() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section(
          title: L10n.of(context).rulesMtGoalTitle,
          child: _RuleText(L10n.of(context).rulesMtGoalBody),
        ),
        _section(
          title: L10n.of(context).rulesMtCardCompositionTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _MightyDeckPreview(),
              const SizedBox(height: 8),
              _RuleText(L10n.of(context).rulesMtCardCompositionBody),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesMtSpecialTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SpecialRule(
                emoji: '\u{1F451}',
                title: L10n.of(context).rulesMtSpecialMightyTitle,
                lines: [
                  L10n.of(context).rulesMtSpecialMightyLine1,
                  L10n.of(context).rulesMtSpecialMightyLine2,
                ],
                cardId: 'mighty_spade_A',
                altCardId: 'mighty_diamond_A',
                altCardLabel: L10n.of(context).rulesMtSpecialMightyAltLabel,
                // Matches the yellow star badge used on the mighty card in play.
                badgeIcon: Icons.star,
                badgeColor: const Color(0xFFFFB300),
              ),
              const SizedBox(height: 10),
              _SpecialRule(
                emoji: '\u{1F0CF}',
                title: L10n.of(context).rulesMtSpecialJokerTitle,
                lines: [
                  L10n.of(context).rulesMtSpecialJokerLine1,
                  L10n.of(context).rulesMtSpecialJokerLine2,
                ],
                cardId: 'mighty_joker',
                // The joker doesn't carry an in-game corner badge, but a
                // small purple mark here helps readers match the rule to
                // the joker artwork.
                badgeIcon: Icons.auto_awesome,
                badgeColor: Cartoon.onSurface(const Color(0xFF7B1FA2)),
              ),
              const SizedBox(height: 10),
              _SpecialRule(
                emoji: '\u{1F4E2}',
                title: L10n.of(context).rulesMtSpecialJokerCallTitle,
                lines: [
                  L10n.of(context).rulesMtSpecialJokerCallLine1,
                  L10n.of(context).rulesMtSpecialJokerCallLine2,
                ],
                cardId: 'mighty_club_3',
                // Matches the red gps_fixed badge on the joker-call card in play.
                badgeIcon: Icons.gps_fixed,
                badgeColor: Cartoon.onSurface(const Color(0xFFE53935)),
              ),
            ],
          ),
        ),
        _section(
          title: L10n.of(context).rulesMtBiddingTitle,
          child: _RuleText(L10n.of(context).rulesMtBiddingBody),
        ),
        _section(
          title: L10n.of(context).rulesMtDealMissTitle,
          child: _RuleText(L10n.of(context).rulesMtDealMissBody),
        ),
        _section(
          title: L10n.of(context).rulesMtKillTitle,
          child: _RuleText(L10n.of(context).rulesMtKillBody),
        ),
        _section(
          title: L10n.of(context).rulesMtFriendTitle,
          child: _RuleText(L10n.of(context).rulesMtFriendBody),
        ),
        _section(
          title: L10n.of(context).rulesMtKittyTitle,
          child: _RuleText(L10n.of(context).rulesMtKittyBody),
        ),
        _section(
          title: L10n.of(context).rulesMtTrickTitle,
          child: _RuleText(L10n.of(context).rulesMtTrickBody),
        ),
        _section(
          title: L10n.of(context).rulesMtScoringTitle,
          child: _RuleText(L10n.of(context).rulesMtScoringBody),
        ),
        _section(
          title: L10n.of(context).rulesMtWinTitle,
          child: _RuleText(L10n.of(context).rulesMtWinBody),
        ),
      ],
    );
  }

  // ─── Shared section helper ─────────────────────────────────────────────────

  Widget _section({required String title, required Widget child}) {
    final key = _sectionKeys.putIfAbsent(
      '$_selectedGame/$title',
      () => GlobalKey(),
    );
    _toc.add((title: title, key: key));
    final index = _sectionIndex++;
    return CartoonEntrance(
      key: ValueKey('rules-$_selectedGame-$title'),
      delay: Duration(milliseconds: 45 * index.clamp(0, 6)),
      from: const Offset(0, 18),
      pop: false,
      child: Padding(
        key: key,
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: scenicCard(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Cartoon.text(
                  size: TypeScale.title,
                  color: Cartoon.onSurface(scenicAccentInk),
                ),
              ),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      ),
    );
  }

  static TextStyle get _bodyStyle => Cartoon.userText(
    size: TypeScale.bodyLarge,
    weight: FontWeight.w500,
    height: 1.6,
  );
}

// ─── Special card rule block (used in Tichu rules) ───────────────────────────

class _SpecialRule extends StatelessWidget {
  final String emoji;
  final String title;
  final List<String> lines;

  /// Optional card ID rendered as a small [PlayingCard] thumbnail at the
  /// right of the rule. When provided, takes visual priority over the
  /// [emoji] badge on the left (the emoji still shows for flavour).
  /// Accepts both Tichu ("spade_A") and Mighty ("mighty_spade_A") card
  /// IDs — the Mighty prefix is stripped before passing to [PlayingCard]
  /// so the correct artwork renders.
  final String? cardId;

  /// Alternate card shown side-by-side with [cardId] — used for the
  /// Mighty rule to show both the default ♠A and the ♦A fallback when
  /// spade is the chosen trump.
  final String? altCardId;

  /// Short caption rendered under the [altCardId] preview (e.g. a
  /// "when trump = ♠" footnote).
  final String? altCardLabel;

  /// Optional in-game corner badge (top-right of the card preview) so
  /// readers can tell at a glance that the Mighty / joker-call badge
  /// they see in play corresponds to this rule.
  final IconData? badgeIcon;
  final Color? badgeColor;

  const _SpecialRule({
    required this.emoji,
    required this.title,
    required this.lines,
    this.cardId,
    this.altCardId,
    this.altCardLabel,
    this.badgeIcon,
    this.badgeColor,
  });

  /// Convert `mighty_spade_A` → `spade_A` and `mighty_joker` → `joker` so
  /// [PlayingCard] renders the actual in-game artwork instead of treating
  /// `mighty` as the suit.
  String _displayCardId(String id) {
    if (id == 'mighty_joker') return 'joker';
    return id.startsWith('mighty_') ? id.substring(7) : id;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Cartoon.ink.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      emoji,
                      style: TextStyle(
                        fontSize: TypeScale.bodyLarge,
                        color: Cartoon.ink,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        title,
                        style: Cartoon.text(size: TypeScale.bodyLarge),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
                    child: Text(
                      '• $line',
                      style: Cartoon.userText(
                        size: TypeScale.body,
                        weight: FontWeight.w500,
                        height: 1.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (cardId != null) ...[
            const SizedBox(width: 10),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PlayingCard(
                  cardId: _displayCardId(cardId!),
                  width: 44,
                  height: 62,
                  isInteractive: false,
                  badgeIcon: badgeIcon,
                  badgeColor: badgeColor,
                ),
                if (altCardId != null) ...[
                  const SizedBox(height: 6),
                  PlayingCard(
                    cardId: _displayCardId(altCardId!),
                    width: 44,
                    height: 62,
                    isInteractive: false,
                    badgeIcon: badgeIcon,
                    badgeColor: badgeColor,
                  ),
                  if (altCardLabel != null) ...[
                    const SizedBox(height: 2),
                    SizedBox(
                      width: 56,
                      child: Text(
                        altCardLabel!,
                        textAlign: TextAlign.center,
                        style: Cartoon.userText(
                          size: TypeScale.caption,
                          weight: FontWeight.w500,
                          color: Cartoon.ink.withValues(alpha: 0.78),
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TigressDisplayPreview extends StatelessWidget {
  const _TigressDisplayPreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Cartoon.onSurface(
          const Color(0xFF5E35B1),
        ).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Cartoon.onSurface(
            const Color(0xFF5E35B1),
          ).withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            L10n.of(context).rulesSkTigressPreviewTitle,
            style: Cartoon.text(size: TypeScale.body),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _TigressChoiceCard(
                  assetPath: 'assets/cards/sk_escape.webp',
                  label: L10n.of(context).rulesSkTigressChoiceEscape,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TigressChoiceCard(
                  assetPath: 'assets/cards/sk_pirate1.webp',
                  label: L10n.of(context).rulesSkTigressChoicePirate,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TigressChoiceCard extends StatelessWidget {
  final String assetPath;
  final String label;

  const _TigressChoiceCard({required this.assetPath, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.asset(
                assetPath,
                width: 36,
                height: 50,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 36,
                  height: 50,
                  color: Cartoon.surface(const Color(0xFFEDE7F6)),
                ),
              ),
            ),
            Positioned(
              left: -4,
              top: -4,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: Cartoon.onSurface(const Color(0xFF5E35B1)),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Cartoon.surface(Colors.white),
                    width: 1.2,
                  ),
                ),
                child: Icon(
                  Icons.check,
                  size: 10,
                  color: Cartoon.surface(Colors.white),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: Cartoon.text(size: TypeScale.body),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

// ─── Tichu declaration row (used in Tichu rules) ─────────────────────────────

// ─── Scoring example block (used in Skull King rules) ───────────────────────

class _ExampleBlock extends StatelessWidget {
  final String title;
  final String setup;
  final String calc;
  final String result;
  final bool positive;

  const _ExampleBlock({
    required this.title,
    required this.setup,
    required this.calc,
    required this.result,
    required this.positive,
  });

  @override
  Widget build(BuildContext context) {
    final accent = positive ? Cartoon.green : Cartoon.red;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: Cartoon.text(size: TypeScale.body)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  result,
                  style: Cartoon.text(
                    size: TypeScale.body,
                    color: Cartoon.surface(Colors.white),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            setup,
            style: Cartoon.userText(
              size: TypeScale.body,
              weight: FontWeight.w500,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '→ $calc',
            style: TextStyle(
              fontSize: TypeScale.body,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: Cartoon.onSurface(const Color(0xFF6D615B)),
            ),
          ),
        ],
      ),
    );
  }
}

class _TichuDeclarationRow extends StatelessWidget {
  final String title;
  final String when;
  final String success;
  final String fail;
  final Color? accent;

  const _TichuDeclarationRow({
    required this.title,
    required this.when,
    required this.success,
    required this.fail,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(String text, Color color) => Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: Cartoon.text(
          size: TypeScale.caption,
          color: Cartoon.surface(Colors.white),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: (accent ?? Cartoon.ink).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: Cartoon.text(size: TypeScale.bodyLarge, color: accent),
          ),
          const SizedBox(height: 4),
          Text(
            when,
            textAlign: TextAlign.center,
            style: Cartoon.userText(
              size: TypeScale.caption,
              weight: FontWeight.w500,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 4),
          chip(
            L10n.of(context).rulesTichuDeclSuccess(success),
            Cartoon.onSurface(const Color(0xFF2E7D32)),
          ),
          chip(
            L10n.of(context).rulesTichuDeclFail(fail),
            Cartoon.onSurface(const Color(0xFFC62828)),
          ),
        ],
      ),
    );
  }
}

// ─── Bottom-sheet game picker tile ────────────────────────────────────────────

/// Small horizontal strip showing a sample of the Mighty deck: one Ace per
/// suit plus the joker. Purely decorative — helps the rulebook reader
/// visualise what "52 suited + joker" looks like.
class _MightyDeckPreview extends StatelessWidget {
  const _MightyDeckPreview();

  @override
  Widget build(BuildContext context) {
    // PlayingCard expects Tichu-style IDs ("spade_A", "joker"); the Mighty
    // prefix would otherwise be parsed as the suit.
    const cardIds = ['spade_A', 'heart_A', 'diamond_A', 'club_A', 'joker'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Cartoon.ink.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (final id in cardIds)
            PlayingCard(
              cardId: id,
              width: 40,
              height: 56,
              isInteractive: false,
            ),
        ],
      ),
    );
  }
}

// ─── Readable body text ──────────────────────────────────────────────────────

/// 줄글 규칙 본문을 보기 좋게 풀어 그린다. 문자열은 그대로 두고 모양만 바꾼다:
/// 번호 줄은 동그란 번호 뱃지, "•"/"-" 줄은 들여쓴 글머리표, ":" 로 끝나는 줄은
/// 소제목, 빈 줄은 문단 간격.
class _RuleText extends StatelessWidget {
  const _RuleText(this.text);

  final String text;

  static Color get _ink => Cartoon.onSurface(const Color(0xFF5A4038));
  static Color get _strong => Cartoon.onSurface(const Color(0xFF3E312A));

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        rows.add(const SizedBox(height: 8));
        continue;
      }
      final indent = line.length - line.trimLeft().length;
      final t = line.trim();
      final num = RegExp(r'^(\d+)\.\s+(.*)$').firstMatch(t);
      if (num != null) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  margin: const EdgeInsets.only(top: 1, right: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Cartoon.surface(const Color(0xFFEDE7F6)),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    num.group(1)!,
                    style: Cartoon.text(size: TypeScale.body),
                  ),
                ),
                Expanded(
                  child: Text(
                    num.group(2)!,
                    style: _RulesScreenState._bodyStyle,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }
      final bullet = RegExp(r'^[•\-]\s*(.*)$').firstMatch(t);
      if (bullet != null) {
        final deep = indent >= 2;
        rows.add(
          Padding(
            padding: EdgeInsets.only(left: deep ? 22 : 4, top: 3, bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 9, right: 10),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: deep
                          ? const Color(0xFFB8A9A2)
                          : Cartoon.onSurface(const Color(0xFF8A7A72)),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    bullet.group(1)!,
                    style: _RulesScreenState._bodyStyle,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }
      if (t.endsWith(':') || t.endsWith('：')) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 2),
            child: Text(
              t,
              style: Cartoon.text(
                size: TypeScale.bodyLarge,
                color: _strong,
                height: 1.5,
              ),
            ),
          ),
        );
        continue;
      }
      rows.add(
        Padding(
          padding: EdgeInsets.only(
            left: indent >= 2 ? 22 : 0,
            top: 2,
            bottom: 2,
          ),
          child: Text(
            t,
            style: Cartoon.userText(
              size: TypeScale.bodyLarge,
              weight: FontWeight.w500,
              color: _ink,
              height: 1.6,
            ),
          ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

// ─── Visual examples ─────────────────────────────────────────────────────────

/// 조합 이름 + 실제 카드 그림.
class _ComboRow extends StatelessWidget {
  const _ComboRow({required this.label, required this.cards, this.accent});

  final String label;
  final List<String> cards;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: (accent ?? Cartoon.ink).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (accent ?? Cartoon.ink).withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Cartoon.text(size: TypeScale.body, color: accent),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final c in cards)
                PlayingCard(
                  cardId: c,
                  width: 44,
                  height: 62,
                  isInteractive: false,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 스컬킹 예시용 작은 카드. 숫자 카드는 문양 색 + 숫자, 특수 카드는 실제 그림.
class _SkMini extends StatelessWidget {
  const _SkMini.number(this.suit, this.rank) : special = null, next = false;
  const _SkMini.special(this.special) : suit = null, rank = null, next = false;
  const _SkMini.next() : suit = null, rank = null, special = null, next = true;

  final String? suit;
  final String? rank;
  final String? special;
  final bool next;

  @override
  Widget build(BuildContext context) {
    const w = 52.0, h = 73.0;
    if (special != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.asset(
          'assets/cards/sk_$special.webp',
          width: w,
          height: h,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox(width: w, height: h),
        ),
      );
    }
    if (next) {
      return Container(
        width: w,
        height: h,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFB8A9A2), width: 1.5),
        ),
        child: Text(
          '?',
          style: Cartoon.text(
            size: TypeScale.headline,
            color: Cartoon.ink.withValues(alpha: 0.45),
          ),
        ),
      );
    }
    return SkNumberCard(suit: suit!, rank: rank!, size: h);
  }
}

/// 카드 몇 장이 순서대로 나오는 장면 + 설명 + 결과 태그.
class _FlowDemo extends StatelessWidget {
  const _FlowDemo({
    required this.cards,
    required this.caption,
    required this.tag,
    required this.tagColor,
  });

  final List<Widget> cards;
  final String caption;
  final String tag;
  final Color tagColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Cartoon.ink.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 20,
                      color: Color(0xFFB8A9A2),
                    ),
                  ),
                cards[i],
              ],
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: tagColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              tag,
              style: Cartoon.text(
                size: TypeScale.body,
                color: Cartoon.surface(Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            caption,
            style: Cartoon.userText(
              size: TypeScale.body,
              weight: FontWeight.w500,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

/// 섹션 제목 앞의 그림: 그 게임의 실제 카드(또는 게임 심볼·왕관).
// ─── Card guide (구성 + 효과를 카드 단위로) ──────────────────────────────────

class _GuideCardImage extends StatelessWidget {
  const _GuideCardImage(this.asset);

  /// 'special_*' 는 직접 그린 티츄 특수 카드, 그 외는 그림 파일 경로.
  final String asset;

  @override
  Widget build(BuildContext context) {
    if (asset.startsWith('special_')) {
      return Container(
        width: 84,
        height: 118,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Cartoon.hairline),
          boxShadow: Cartoon.softShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: TichuSpecialArt(asset),
      );
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.asset(
          asset,
          width: 84,
          height: 118,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox(width: 84, height: 118),
        ),
      ),
    );
  }
}

/// 티츄 숫자 카드: 실제 카드 두 장을 겹쳐서.
class _GuideNumberFan extends StatelessWidget {
  const _GuideNumberFan();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      height: 118,
      child: Stack(
        children: const [
          Positioned(
            left: 0,
            top: 14,
            child: PlayingCard(
              cardId: 'heart_K',
              width: 56,
              height: 80,
              isInteractive: false,
            ),
          ),
          Positioned(
            left: 26,
            top: 0,
            child: PlayingCard(
              cardId: 'spade_A',
              width: 56,
              height: 80,
              isInteractive: false,
            ),
          ),
        ],
      ),
    );
  }
}

/// 스컬킹 숫자 카드: 네 문양 색으로 겹쳐서.
class _GuideSkNumbers extends StatelessWidget {
  const _GuideSkNumbers();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 84,
      height: 118,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 14,
            child: SkNumberCard(suit: 'yellow', rank: '7', size: 100),
          ),
          Positioned(
            left: 5,
            top: 9,
            child: SkNumberCard(suit: 'green', rank: '3', size: 100),
          ),
          Positioned(
            left: 10,
            top: 4,
            child: SkNumberCard(suit: 'purple', rank: '9', size: 100),
          ),
          Positioned(
            left: 14,
            top: 0,
            child: SkNumberCard(suit: 'black', rank: '13', size: 100),
          ),
        ],
      ),
    );
  }
}

/// 카드 한 장의 구성과 효과를 한 덩어리로: 큰 카드 그림 + 이름·장수 + 효과 목록.
class _CardGuide extends StatelessWidget {
  const _CardGuide({
    required this.leading,
    required this.name,
    required this.sub,
    required this.count,
    required this.lines,
    this.extra,
    this.highlight = false,
  });

  final Widget leading;
  final String name;
  final String sub;
  final int count;
  final List<String> lines;
  final Widget? extra;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Cartoon.ink.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              leading,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: Cartoon.text(
                        size: TypeScale.title,
                        color: highlight
                            ? Cartoon.onSurface(const Color(0xFFE65100))
                            : Cartoon.onSurface(const Color(0xFF3E312A)),
                        height: 1.25,
                      ),
                    ),
                    if (highlight) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Cartoon.surface(const Color(0xFFFFE0B2)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          L10n.of(context).rulesSkIncludedByDefault,
                          style: Cartoon.text(
                            size: TypeScale.caption,
                            color: Cartoon.onSurface(const Color(0xFFE65100)),
                          ),
                        ),
                      ),
                    ],
                    if (sub.isNotEmpty) const SizedBox(height: 4),
                    if (sub.isNotEmpty)
                      Text(
                        sub,
                        style: Cartoon.userText(
                          size: TypeScale.body,
                          weight: FontWeight.w600,
                          color: Cartoon.ink.withValues(alpha: 0.78),
                          height: 1.4,
                        ),
                      ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Cartoon.paper,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE0D8D4)),
                      ),
                      child: Text(
                        L10n.of(context).rulesSkCardCount(count),
                        style: Cartoon.text(size: TypeScale.body),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (lines.isNotEmpty) const SizedBox(height: 8),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 9, right: 8),
                    child: CircleAvatar(
                      radius: 3,
                      backgroundColor: Color(0xFF8A7A72),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      l,
                      style: Cartoon.userText(
                        size: TypeScale.body,
                        weight: FontWeight.w500,
                        height: 1.55,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (extra != null) ...[const SizedBox(height: 8), extra!],
        ],
      ),
    );
  }
}
