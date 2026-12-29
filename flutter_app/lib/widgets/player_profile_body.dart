import 'scenic_page.dart';
import '../theme/type_scale.dart';
import 'dart:async';
import '../theme/cartoon.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/game_service.dart';
import 'player_profile_header.dart';
import 'game_type_icon.dart';

/// The pseudo game type that means "all four at once".
///
/// Not a game the server knows about — it only ever reaches [PlayerProfileBody]
/// and the selector — so it is deliberately not a value any payload uses.
const String kProfileAllGamesTab = 'all';

/// How a match ended for the person whose profile this is.
enum _MatchOutcome { win, loss, draw, desertion, midLeave }

/// The player whose profile this is, and whoever was on their side.
///
/// Dark enough to read at 13px on white — a paler sky blue is the colour of a
/// disabled control, which is the opposite of what this marks.
// 팔레트가 바뀌면 같이 바뀌어야 하므로 getter 다. 최상위 변수는
// 처음 읽힐 때 한 번 계산되고 그대로 굳는다.
Color get _kMineColor => Cartoon.onSurface(const Color(0xFF0288D1));

/// One game's line: the all-time record, and the ranked season where the game
/// has one.
class _GameRecord {
  final String key;
  final String label;
  final int games;
  final int wins;
  final int losses;
  final _Season? season;

  const _GameRecord({
    required this.key,
    required this.label,
    required this.games,
    required this.wins,
    required this.losses,
    this.season,
  });
}

class _Season {
  final int rating;
  final int games;
  final int wins;
  final int losses;
  final int winRate;

  const _Season({
    required this.rating,
    required this.games,
    required this.wins,
    required this.losses,
    required this.winRate,
  });
}

/// Body of the player-profile popup: manner/desertion, a game selector, that
/// game's season and overall records, and recent matches.
///
/// One implementation for all six popups — lobby, the four game screens and the
/// spectator screen. They had drifted badly: Skull King showed a bare "Lv.N" box
/// where the others showed a level/exp strip, Tichu's body hard-coded Tichu's
/// stats with no way to see another game's, and Love Letter's and Mighty's each
/// had their own subset. The same person's profile looked like a different
/// feature depending on which screen you opened it from.
///
/// This is the lobby's version, which was the only complete one: all four games,
/// recent matches filtered by the selected game, and both the team-based (Tichu)
/// and rank-based (Skull King / Love Letter / Mighty) match layouts.
class PlayerProfileBody extends StatefulWidget {
  final Map<String, dynamic> data;
  final GameService game;

  /// Which game's records to show first. The screen the popup was opened from —
  /// looking someone up mid-game and being shown a different game's record was
  /// the old Tichu-only behaviour in reverse.
  final String initialGame;

  /// True when the popup gives this a fixed height: the summary and the tabs
  /// stay put and only the records scroll. False lays everything out at its own
  /// height for the caller to scroll.
  final bool fill;

  const PlayerProfileBody({
    super.key,
    required this.data,
    required this.game,
    this.initialGame = 'tichu',
    this.fill = false,
  });

  @override
  State<PlayerProfileBody> createState() => _PlayerProfileBodyState();
}

// Stateful, not stateless, for two reasons: which game is opened out and which
// tab is showing live here so no caller has to thread them through, and the
// helpers below use `context` the way they did as State methods in the lobby.
class _PlayerProfileBodyState extends State<PlayerProfileBody> {
  /// The game card that is opened out, or null. The screen the popup was opened
  /// from starts with its own game open.
  late String? _open = widget.initialGame == kProfileAllGamesTab
      ? null
      : widget.initialGame;

  /// 0 전적, 1 최근 경기.
  int _view = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final profile = widget.data['profile'] as Map<String, dynamic>?;
    if (profile == null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          l10n.lobbyProfileNotFound,
          style: Cartoon.userText(size: TypeScale.body),
        ),
      );
    }

    // Privacy pass: the server sends identity and nothing that counts as a
    // record, so there is nothing here to lay out. Say why the numbers are
    // missing — an empty stats panel reads as a bug.
    if (profile['isPrivate'] == true) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
        child: _buildPrivateNotice(l10n),
      );
    }

    final nickname = widget.data['nickname']?.toString() ?? '';
    final game = widget.game;
    final isMe = nickname == game.playerName;
    final records = Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isMe && profile['hasProfilePrivate'] == true) ...[
            _buildPrivateOwnerPanel(l10n, game),
            const SizedBox(height: 10),
          ],
          if (_view == 1)
            _buildRecentMatches(
              widget.data['recentMatches'] as List<dynamic>? ?? [],
              nickname,
            )
          else
            for (final record in _records(l10n, profile))
              _buildGameCard(l10n, record),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSummary(l10n, profile),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: ScenicSegment(
            labels: [l10n.lobbyStatRecord, l10n.profileTabMatches],
            selected: _view,
            onSelect: (i) => setState(() => _view = i),
          ),
        ),
        if (widget.fill)
          Expanded(
            child: SingleChildScrollView(
              // Each tab keeps its own place.
              key: PageStorageKey('profile-view-$_view'),
              child: records,
            ),
          )
        else
          records,
      ],
    );
  }

  /// The four games, in the order the lobby lists them.
  List<_GameRecord> _records(L10n l10n, Map<String, dynamic> profile) {
    int n(String key) => (profile[key] ?? 0) as int;
    _Season season(String prefix) {
      String k(String name) => prefix.isEmpty
          ? name
          : '$prefix${name[0].toUpperCase()}${name.substring(1)}';
      return _Season(
        rating: (profile[k('seasonRating')] ?? 1000) as int,
        games: n(k('seasonGames')),
        wins: n(k('seasonWins')),
        losses: n(k('seasonLosses')),
        winRate: n(k('seasonWinRate')),
      );
    }

    return [
      _GameRecord(
        key: 'tichu',
        label: l10n.lobbyTichu,
        games: n('totalGames'),
        wins: n('wins'),
        losses: n('losses'),
        season: season(''),
      ),
      _GameRecord(
        key: 'mighty',
        label: l10n.rankingMighty,
        games: n('mightyTotalGames'),
        wins: n('mightyWins'),
        losses: n('mightyLosses'),
        season: season('mighty'),
      ),
      _GameRecord(
        key: 'skull_king',
        label: l10n.lobbySkullKing,
        games: n('skTotalGames'),
        wins: n('skWins'),
        losses: n('skLosses'),
        season: season('sk'),
      ),
      _GameRecord(
        key: 'love_letter',
        label: l10n.lobbyLoveLetter,
        games: n('llTotalGames'),
        wins: n('llWins'),
        losses: n('llLosses'),
      ),
    ];
  }

  /// 한 줄 요약: 전체 전적과 승률, 그리고 매너.
  Widget _buildSummary(L10n l10n, Map<String, dynamic> profile) {
    int n(String key) => (profile[key] ?? 0) as int;
    final games =
        n('totalGames') +
        n('skTotalGames') +
        n('mightyTotalGames') +
        n('llTotalGames');
    final wins = n('wins') + n('skWins') + n('mightyWins') + n('llWins');
    final losses =
        n('losses') + n('skLosses') + n('mightyLosses') + n('llLosses');
    final leaveCount = n('leaveCount');
    final manner = _calcMannerScore(games, leaveCount, n('reportCount'));
    final mannerColor = _mannerColor(manner);
    final record = l10n.lobbyRecordFormat(games, wins, losses);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 9, 14, 9),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Cartoon.ink.withValues(alpha: 0.1)),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            games == 0
                ? record
                : '$record · ${l10n.lobbyStatWinRate} ${_rate(games, wins)}%',
            style: Cartoon.text(size: TypeScale.body),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: mannerColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${l10n.profileManner} $manner · '
              '${l10n.lobbyDesertions(leaveCount)}',
              style: Cartoon.text(
                size: TypeScale.caption,
                color: Color.lerp(mannerColor, Cartoon.ink, 0.45)!,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Rounded the same way the server rounds each game's own rate, so the
  /// combined figure cannot disagree with the per-game ones by a decimal.
  static int _rate(int games, int wins) =>
      games == 0 ? 0 : ((wins * 100) / games).round();

  /// One game: record, win rate and season score on the face; the ranked record
  /// opens underneath. A game never played is still listed — "no record" is the
  /// answer to "do they play Skull King".
  Widget _buildGameCard(L10n l10n, _GameRecord r) {
    final played = r.games > 0;
    final season = r.season;
    final expandable = played && season != null;
    final open = expandable && _open == r.key;
    final muted = Cartoon.ink.withValues(alpha: 0.78);
    final rate = _rate(r.games, r.wins);

    final face = Row(
      children: [
        Opacity(
          opacity: played ? 1 : 0.4,
          child: gameTypeSymbol(r.key, size: 44),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.label,
                style: Cartoon.text(
                  size: TypeScale.bodyLarge,
                  color: played ? Cartoon.ink : muted,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                played
                    ? l10n.lobbyRecordFormat(r.games, r.wins, r.losses)
                    : l10n.profileNoRecordYet,
                style: Cartoon.userText(
                  size: TypeScale.caption,
                  weight: FontWeight.w600,
                  color: muted,
                ),
              ),
              if (played) ...[
                const SizedBox(height: 5),
                _winBar(rate, gameTypeColor(r.key)),
              ],
            ],
          ),
        ),
        if (played) ...[
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 62),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$rate%', style: Cartoon.text(size: TypeScale.headline)),
                if (season != null && season.games > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Cartoon.surface(const Color(0xFFFFEFC2)),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      l10n.profileSeasonBadge(season.rating),
                      style: Cartoon.text(
                        size: TypeScale.micro,
                        color: Cartoon.onSurface(const Color(0xFF7A4E00)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );

    final card = Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: scenicCard(),
      child: AnimatedSize(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            face,
            if (open) ...[
              const SizedBox(height: 9),
              Divider(height: 1, color: Cartoon.ink.withValues(alpha: 0.12)),
              const SizedBox(height: 9),
              Row(
                spacing: 8,
                children: [
                  _seasonTile(
                    l10n.profileSeasonRanked,
                    l10n.profileSeasonPoints(season.rating),
                  ),
                  _seasonTile(
                    l10n.profileRankedRecord,
                    season.games == 0
                        ? '-'
                        : '${l10n.profileWinLoss(season.wins, season.losses)}'
                              ' · ${season.winRate}%',
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );

    if (!expandable) return card;
    return Semantics(
      button: true,
      expanded: open,
      child: GestureDetector(
        key: ValueKey('profile-game-${r.key}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _open = open ? null : r.key),
        child: card,
      ),
    );
  }

  /// 승률 막대: 승률만큼 게임 색이 차오른다.
  Widget _winBar(int rate, Color color) {
    return Container(
      height: 5,
      decoration: BoxDecoration(
        color: Cartoon.ink.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(3),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: (rate / 100).clamp(0.0, 1.0).toDouble()),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => FractionallySizedBox(
          widthFactor: v,
          child: Container(color: color),
        ),
      ),
    );
  }

  Widget _seasonTile(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Cartoon.cream,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cartoon.userText(
                size: TypeScale.micro,
                weight: FontWeight.w600,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: Cartoon.text(size: TypeScale.bodyLarge),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static int _calcMannerScore(int totalGames, int leaveCount, int reportCount) {
    int score = 1000;
    score -= leaveCount * 5;
    score -= reportCount * 3;
    score += (totalGames ~/ 10) * 5;
    return score.clamp(0, 1000);
  }

  static Color _mannerColor(int score) {
    if (score >= 800) return Cartoon.onSurface(const Color(0xFF4CAF50));
    if (score >= 500) return const Color(0xFFFF9800);
    return Cartoon.onSurface(const Color(0xFFE53935));
  }

  /// How many matches the popup itself lists before "더보기" takes over.
  static const int _recentMatchesShown = 10;

  Widget _buildRecentMatches(
    List<dynamic> recentMatches,
    String profileNickname,
  ) {
    final l10n = L10n.of(context);
    if (recentMatches.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          l10n.lobbyNoRecentMatches,
          style: Cartoon.userText(
            size: TypeScale.body,
            color: Cartoon.ink.withValues(alpha: 0.78),
          ),
        ),
      );
    }
    return Column(
      children: [
        for (final match in recentMatches.take(_recentMatchesShown))
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(11, 9, 11, 3),
            decoration: scenicCard(),
            child: _buildMatchRow(match, profileNickname),
          ),
        if (recentMatches.length > _recentMatchesShown)
          TextButton(
            onPressed: () =>
                _showRecentMatchesDialog(recentMatches, profileNickname),
            child: Text(l10n.lobbySeeMore),
          ),
      ],
    );
  }

  /// The whole history behind "더보기".
  ///
  /// The popup's five rows are a glance; this is the list you actually read, so
  /// it gets the width and the height the screen can give it, one card per
  /// match, and the rest of the history as you scroll.
  void _showRecentMatchesDialog(
    List<dynamic> recentMatches,
    String profileNickname,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => _MatchHistoryDialog(
        nickname: profileNickname,
        gameType: kProfileAllGamesTab,
        game: widget.game,
        initial: recentMatches,
        cardBuilder: (match) => _buildMatchCard(match, profileNickname),
      ),
    );
  }

  /// One match as a card, tinted by how it went.
  ///
  /// The result used to be a 4px stripe down the left edge — a mark you had to
  /// look for. The whole card carries it now, so a page of history sorts itself
  /// into wins and losses before you read a word of it. Kept pale: the outcome
  /// pill inside is the same colour further up, and it has to stay legible
  /// against this.
  Widget _buildMatchCard(dynamic match, String profileNickname) {
    final outcome = _outcomeOf(match, profileNickname);
    // 카드 상자 대신 한 줄: 왼쪽 가는 막대가 결과 색을 알려 주고, 줄 사이는 호출한
    // 목록이 구분선으로 나눈다. 경기마다 상자를 두르면 한 쪽 가득 상자뿐이라 번잡했다.
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 4, 9),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: _outcomeColor(outcome), width: 5),
        ),
      ),
      child: _buildMatchRow(match, profileNickname, padded: false),
    );
  }

  /// How a match ended, from this profile's side.
  ///
  /// One reading of the payload for everyone who needs it — the badge on a row
  /// and the tally over the list. They used to be two separate readings waiting
  /// to disagree, and "3승 2패" over five rows that showed something else is
  /// the kind of wrong nobody reports.
  static _MatchOutcome _outcomeOf(dynamic match, String profileNickname) {
    // A walk-out from a match that kept running. It has no score and no final
    // roster — the match may not even be over — so it is an event in the
    // history, not a result. Checked before the win/loss cases because those
    // would otherwise label it a plain loss.
    if (match['isMidGameLeave'] == true) return _MatchOutcome.midLeave;
    final deserter = match['deserterNickname']?.toString();
    if (match['isDesertionLoss'] == true ||
        (deserter != null &&
            deserter.isNotEmpty &&
            deserter == profileNickname)) {
      return _MatchOutcome.desertion;
    }
    if (match['isDraw'] == true) return _MatchOutcome.draw;
    return match['won'] == true ? _MatchOutcome.win : _MatchOutcome.loss;
  }

  static Color _outcomeColor(_MatchOutcome outcome) {
    switch (outcome) {
      // Same glyph as a desertion — it IS one — with orange standing in for the
      // difference. The badge is a small circle, so the distinction has to be
      // carried by colour; the word itself is on the detail line.
      case _MatchOutcome.midLeave:
        return const Color(0xFFFF8A65);
      case _MatchOutcome.desertion:
        return const Color(0xFFFFB74D);
      case _MatchOutcome.draw:
        return const Color(0xFFBDBDBD);
      case _MatchOutcome.win:
        return const Color(0xFF81C784);
      case _MatchOutcome.loss:
        return Cartoon.onSurface(const Color(0xFFE57373));
    }
  }

  /// What happened, in a word.
  ///
  /// Single glyphs ("승", "탈") were what fitted in the round badge the rows
  /// used to open with. That badge is now the game's symbol, so the result has
  /// the space to say itself — and the two kinds of walk-out stop sharing one
  /// character.
  static String _outcomeLabel(L10n l10n, _MatchOutcome outcome) {
    switch (outcome) {
      case _MatchOutcome.midLeave:
        return l10n.profileOutcomeMidLeave;
      case _MatchOutcome.desertion:
        return l10n.profileOutcomeDesertion;
      case _MatchOutcome.draw:
        return l10n.profileOutcomeDraw;
      case _MatchOutcome.win:
        return l10n.profileOutcomeWin;
      case _MatchOutcome.loss:
        return l10n.profileOutcomeLoss;
    }
  }

  /// The outcome colour, dark enough to be read as text on its own tint.
  ///
  /// 0.5 towards black is what it takes: the pale ones (the grey of a draw, the
  /// amber of a desertion) sat at 3.6:1 against their own pill at 0.38, under
  /// the 4.5:1 that 12px text needs. This clears 4.8:1 for all five.
  static Color _outcomeInk(_MatchOutcome outcome) =>
      Color.lerp(_outcomeColor(outcome), Cartoon.ink, 0.5)!;

  /// The outcome colour washed towards white. Two strengths are in use: a pale
  /// one for a whole card, a stronger one for the pill sitting on it.
  static Color _outcomeTint(_MatchOutcome outcome, double amount) =>
      Color.alphaBlend(
        _outcomeColor(outcome).withValues(alpha: amount),
        Cartoon.paper,
      );

  /// One match.
  ///
  /// The symbol says which game, the word says how it went, and neither has to
  /// do the other's job: the row used to open with a coloured circle holding a
  /// single character, and spell the game out beside the date only when the
  /// list happened to be mixed.
  ///
  /// [padded] — the popup's own list separates rows with the row's own bottom
  /// padding. Inside the full-history cards that gap belongs to the card.
  Widget _buildMatchRow(
    dynamic match,
    String profileNickname, {
    bool padded = true,
  }) {
    final gameType = match['gameType']?.toString() ?? 'tichu';
    final isSK = gameType == 'skull_king';
    final isLL = gameType == 'love_letter';
    final l10n = L10n.of(context);

    final outcome = _outcomeOf(match, profileNickname);
    final isDesertionLoss =
        outcome == _MatchOutcome.desertion || outcome == _MatchOutcome.midLeave;
    final isMidGameLeave = outcome == _MatchOutcome.midLeave;
    final date = _formatShortDate(match['createdAt']);
    final isRanked = match['isRanked'] == true;

    // Score / player info
    final isMighty = gameType == 'mighty';
    final String scoreText;
    final List<InlineSpan> playerSpans;
    if (isMidGameLeave) {
      // No score exists. The useful detail is which room, and whether they
      // chose to go or ran out the clock three times.
      // No score exists, and the row reads like every other one: who you were
      // playing with. The room name and how it ended said nothing you'd
      // recognise the game by; the names do.
      scoreText = '';
      // Same shape as every other game type: [{nickname: ...}]. The server
      // sends it that way on purpose — clients already shipped read
      // p['nickname'] here, and bare strings would throw on them.
      final players = match['players'] as List<dynamic>? ?? [];
      playerSpans = _nameSpans(
        players
            .map((p) => (p is Map ? p['nickname'] : p)?.toString() ?? '?')
            .toList(),
        profileNickname,
        // A walk-out has no sides: it is simply who was at the table.
        mine: const {},
      );
    } else if (isMighty || isSK || isLL) {
      final players = match['players'] as List<dynamic>? ?? [];
      final myRank = match['myRank'] ?? '-';
      final myScore = match['myScore'] ?? 0;
      scoreText = isDesertionLoss
          ? ''
          : l10n.lobbyRankAndScore(myRank.toString(), myScore as int);
      // Free-for-all: no fixed teams, so only the profile's own name is on
      // "my side".
      playerSpans = _nameSpans(
        players.map((p) => (p['nickname'] ?? '?').toString()).toList(),
        profileNickname,
        mine: const {},
      );
    } else {
      final teamAScore = match['teamAScore'] ?? 0;
      final teamBScore = match['teamBScore'] ?? 0;
      scoreText = '$teamAScore : $teamBScore';
      final a1 = match['playerA1']?.toString() ?? '-';
      final a2 = match['playerA2']?.toString() ?? '-';
      final b1 = match['playerB1']?.toString() ?? '-';
      final b2 = match['playerB2']?.toString() ?? '-';
      // Fixed partnerships, so the partner is coloured too — the point of the
      // colour is "this side was mine", which one name cannot say.
      final onA = a1 == profileNickname || a2 == profileNickname;
      final mine = onA ? {a1, a2} : {b1, b2};
      playerSpans = [
        ..._nameSpans([a1, a2], profileNickname, mine: mine, separator: '·'),
        const TextSpan(text: ' : '),
        ..._nameSpans([b1, b2], profileNickname, mine: mine, separator: '·'),
      ];
    }

    return Padding(
      padding: EdgeInsets.only(bottom: padded ? 6 : 0),
      child: Row(
        children: [
          gameTypeSymbol(gameType, size: 28),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // A filled pill, not coloured text. Pale green words on
                    // white were the least readable thing in the row, and the
                    // one thing every reader looks for first.
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _outcomeTint(outcome, 0.42),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        _outcomeLabel(l10n, outcome),
                        style: TextStyle(
                          fontSize: TypeScale.caption,
                          fontWeight: FontWeight.w800,
                          color: _outcomeInk(outcome),
                        ),
                      ),
                    ),
                    Text(
                      date,
                      style: TextStyle(
                        fontSize: TypeScale.caption,
                        color: Cartoon.onSurface(const Color(0xFF8A8A8A)),
                      ),
                    ),
                    if (!isLL)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isRanked
                              ? Cartoon.surface(const Color(0xFFFFF3E0))
                              : Cartoon.surface(const Color(0xFFF5F5F5)),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isRanked
                              ? l10n.lobbyMatchTypeRanked
                              : l10n.lobbyMatchTypeNormal,
                          style: TextStyle(
                            fontSize: TypeScale.caption,
                            fontWeight: FontWeight.bold,
                            color: isRanked
                                ? Cartoon.onSurface(const Color(0xFFE65100))
                                : Cartoon.onSurface(const Color(0xFF9E9E9E)),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(children: playerSpans),
                  style: TextStyle(
                    fontSize: TypeScale.body,
                    fontWeight: FontWeight.bold,
                    color: Cartoon.onSurface(const Color(0xFF5A4038)),
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ],
            ),
          ),
          Text(
            scoreText,
            style: TextStyle(
              fontSize: TypeScale.body,
              fontWeight: FontWeight.w800,
              // Won or lost, readable without finding the badge first. Draws
              // and walk-outs keep the neutral ink: there is nothing to win.
              color: switch (outcome) {
                _MatchOutcome.win => _kMineColor,
                _MatchOutcome.loss => Cartoon.onSurface(
                  const Color(0xFFE53935),
                ),
                _ => Cartoon.onSurface(const Color(0xFF5A4038)),
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Names for one side of a match row.
  ///
  /// The profile's owner is bold, and everyone on their side — themselves
  /// included — takes the sky blue. Reading a row used to mean finding your own
  /// name in a run of four before the score meant anything.
  List<InlineSpan> _nameSpans(
    List<String> names,
    String profileNickname, {
    required Set<String> mine,
    String separator = ', ',
  }) {
    final spans = <InlineSpan>[];
    for (var i = 0; i < names.length; i++) {
      if (i > 0) spans.add(TextSpan(text: separator));
      final name = names[i];
      final isMe = name == profileNickname;
      spans.add(
        TextSpan(
          text: name,
          style: TextStyle(
            color: isMe || mine.contains(name) ? _kMineColor : null,
            fontWeight: isMe ? FontWeight.w900 : null,
          ),
        ),
      );
    }
    return spans;
  }

  /// What a stranger sees instead of the records.
  Widget _buildPrivateNotice(L10n l10n) => privateProfileNotice(l10n);

  /// The holder's own view of the pass: one switch for how far it reaches.
  ///
  /// No paragraph explaining the pass — that belongs on the shop page, where the
  /// decision to buy is made. Here it is a setting, and a setting needs a label
  /// and a switch; the "?" carries the detail for anyone who wants it.
  Widget _buildPrivateOwnerPanel(L10n l10n, GameService game) {
    // No expiry anywhere in here — the shop and the inventory both show it, and
    // in this row it read as if the SWITCH expired on that date.
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
      decoration: BoxDecoration(
        color: Cartoon.surface(const Color(0xFFF6F3FA)),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Cartoon.surface(const Color(0xFFE4DCEF))),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_rounded,
            size: 16,
            color: Cartoon.onSurface(const Color(0xFF7E57C2)),
          ),
          const SizedBox(width: 6),
          Text(
            l10n.profilePrivateHidePhoto,
            style: TextStyle(
              fontSize: TypeScale.body,
              fontWeight: FontWeight.w800,
              color: Cartoon.onSurface(const Color(0xFF5A4038)),
            ),
          ),
          // Tap, read, gone — a bubble over the popup instead of two lines of
          // small print sitting under the switch forever.
          Tooltip(
            message: l10n.profilePrivateHidePhotoDesc,
            triggerMode: TooltipTriggerMode.tap,
            showDuration: const Duration(seconds: 4),
            preferBelow: false,
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            textStyle: const TextStyle(
              fontSize: TypeScale.caption,
              color: Colors.white,
            ),
            decoration: BoxDecoration(
              color: const Color(0xE6473A55),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: EdgeInsets.all(6),
              child: Icon(
                Icons.help_outline_rounded,
                size: 15,
                color: Cartoon.onSurface(const Color(0xFF9C8FAE)),
              ),
            ),
          ),
          const Spacer(),
          Switch(
            value: game.profilePrivateHidePhoto,
            activeThumbColor: Cartoon.onSurface(const Color(0xFF7E57C2)),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: (v) => game.setProfilePrivateHidePhoto(v),
          ),
        ],
      ),
    );
  }

  String _formatShortDate(dynamic value) {
    try {
      final dt = DateTime.parse(value.toString()).toLocal();
      return '${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return '-';
    }
  }
}

/// The full match history, a page at a time.
///
/// The profile popup is handed a capped list — twenty per game, so no tab looks
/// wiped — and that list is not a prefix of the history in time order: a Tichu
/// regular's 21st Tichu game can be newer than another mode's 20th. So this
/// shows the popup's rows for an instant, then asks the server for page zero
/// and replaces them. Everything after that appends as you reach the bottom.
class _MatchHistoryDialog extends StatefulWidget {
  final String nickname;

  /// The tab being read, or [kProfileAllGamesTab].
  final String gameType;
  final GameService game;

  /// What the popup already had, shown until the first page lands.
  final List<dynamic> initial;
  final Widget Function(dynamic match) cardBuilder;

  const _MatchHistoryDialog({
    required this.nickname,
    required this.gameType,
    required this.game,
    required this.initial,
    required this.cardBuilder,
  });

  @override
  State<_MatchHistoryDialog> createState() => _MatchHistoryDialogState();
}

class _MatchHistoryDialogState extends State<_MatchHistoryDialog> {
  static const int _pageSize = 50;

  /// Start fetching this far from the bottom, so the next page is usually
  /// already there when the last card scrolls into view.
  static const double _prefetchGap = 400;

  final ScrollController _scroll = ScrollController();
  late List<dynamic> _matches = List<dynamic>.from(widget.initial);

  /// How many rows the server has actually given us. Not `_matches.length`
  /// until the first page replaces the popup's capped list.
  int _fromServer = 0;
  bool _loading = false;
  bool _hasMore = true;

  /// A request that never comes back must not wedge the list. The socket can
  /// drop mid-page, and without this `_loading` would stay true forever and
  /// every later scroll would decline to ask again.
  Timer? _requestTimeout;

  @override
  void initState() {
    super.initState();
    widget.game.addListener(_onServiceChanged);
    _scroll.addListener(_onScroll);
    // Page zero replaces the capped list rather than adding to it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _requestTimeout?.cancel();
    widget.game.removeListener(_onServiceChanged);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loading || !_hasMore) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - _prefetchGap) _load();
  }

  void _load() {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    _requestTimeout?.cancel();
    _requestTimeout = Timer(const Duration(seconds: 8), () {
      if (mounted && _loading) setState(() => _loading = false);
    });
    widget.game.requestMatchHistory(
      widget.nickname,
      gameType: widget.gameType,
      offset: _fromServer,
      limit: _pageSize,
    );
  }

  void _onServiceChanged() {
    if (!mounted || !_loading) return;
    final page = widget.game.lastMatchHistoryPage;
    if (page == null) return;
    // A page for another profile, another tab, or an offset we are no longer
    // waiting on is one that arrived late.
    if (page['nickname'] != widget.nickname ||
        page['gameType'] != widget.gameType ||
        page['offset'] != _fromServer) {
      return;
    }
    _requestTimeout?.cancel();
    final rows = (page['matches'] as List<dynamic>? ?? []);
    setState(() {
      if (_fromServer == 0) {
        _matches = List<dynamic>.from(rows);
      } else {
        _matches.addAll(rows);
      }
      _fromServer += rows.length;
      _hasMore = page['hasMore'] == true && rows.isNotEmpty;
      _loading = false;
    });
    // Consumed, so a rebuild for some unrelated reason cannot replay it.
    widget.game.lastMatchHistoryPage = null;
    // A page that did not fill the viewport leaves nothing to scroll, and the
    // scroll listener would never ask for the next one.
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefetchIfUnfilled());
  }

  /// 화면이 안 찼으면 다음 쪽을 가져온다.
  ///
  /// `_scroll.hasClients` 를 전제로 두면 안 된다. 걸러서 한 줄도 안 남으면
  /// 목록 대신 가운데 스피너가 그려지므로 ScrollController 에 붙은 것이
  /// 없고, 그러면 "스크롤 높이가 0 인가"를 물어볼 수조차 없다. 그 상태는
  /// 화면이 안 찼다는 뜻이 확실하므로 바로 더 가져와야 한다 — 전에는
  /// 여기서 빠져나가, 첫 쪽에 승리가 하나도 없는 사람이 승 필터를 누르면
  /// 영원히 도는 스피너를 보게 됐다.
  void _prefetchIfUnfilled() {
    if (!mounted || !_hasMore || _loading) return;
    if (!_scroll.hasClients || _scroll.position.maxScrollExtent <= 0) _load();
  }

  /// 0 전체, 1 승리, 2 패배 — 지금까지 불러온 줄에만 적용된다.
  int _filter = 0;

  bool _passes(dynamic m) {
    if (_filter == 0) return true;
    final o = _PlayerProfileBodyState._outcomeOf(m, widget.nickname);
    if (_filter == 1) return o == _MatchOutcome.win;
    return o == _MatchOutcome.loss || o == _MatchOutcome.desertion;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final media = MediaQuery.of(context).size;
    final width = math.max(240.0, math.min(media.width - 32, 540.0));
    final height = (media.height * 0.78).clamp(320.0, 700.0);
    final shown = _matches.where(_passes).toList();

    Widget filterChip(int i, String label, Color color) {
      final on = _filter == i;
      return CartoonPressable(
        onTap: () {
          setState(() => _filter = i);
          // 걸러서 화면이 안 차면 다음 쪽을 더 가져온다.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _prefetchIfUnfilled(),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 3),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: on ? color : Cartoon.paper,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: Cartoon.hairline),
            boxShadow: Cartoon.softShadow,
          ),
          child: Text(
            label,
            style: Cartoon.text(
              size: TypeScale.body,
              color: on ? Cartoon.inkOn(color) : Cartoon.ink,
            ),
          ),
        ),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Cartoon.cream,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: Cartoon.hairline),
                      boxShadow: Cartoon.softShadow,
                    ),
                    child: Icon(
                      Icons.history_rounded,
                      size: 26,
                      color: Cartoon.ink,
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 제목 밑에 개수는 두지 않는다 — 스크롤하며 쪽이 붙을수록 올라가서
                  // 숫자 자체를 못 믿게 보인다.
                  Expanded(
                    child: Text(
                      l10n.profileMatchHistoryTitle,
                      style: Cartoon.text(size: TypeScale.headline),
                    ),
                  ),
                  CartoonPressable(
                    scale: 0.88,
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Cartoon.paper,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: Cartoon.hairline),
                        boxShadow: Cartoon.softShadow,
                      ),
                      child: Icon(Icons.close_rounded, color: Cartoon.ink),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                spacing: 8,
                children: [
                  filterChip(0, l10n.profileAllGames, Cartoon.ink),
                  filterChip(1, l10n.profileOutcomeWin, Cartoon.green),
                  filterChip(2, l10n.profileOutcomeLoss, Cartoon.red),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: shown.isEmpty
                    ? Center(
                        child: _loading || _hasMore
                            ? const CircularProgressIndicator(
                                color: Cartoon.orange,
                                strokeWidth: 4,
                              )
                            : Text(
                                l10n.lobbyNoRecentMatches,
                                style: Cartoon.userText(
                                  size: TypeScale.body,
                                  color: Cartoon.ink.withValues(alpha: 0.78),
                                ),
                              ),
                      )
                    : ListView.separated(
                        controller: _scroll,
                        padding: const EdgeInsets.only(right: 2, bottom: 6),
                        itemCount: shown.length + (_hasMore ? 1 : 0),
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          thickness: 1.5,
                          color: Cartoon.ink.withValues(alpha: 0.1),
                        ),
                        itemBuilder: (_, index) {
                          if (index >= shown.length) return _buildFooter();
                          return CartoonEntrance(
                            key: ValueKey('mh-${shown[index].hashCode}'),
                            delay: Duration(milliseconds: 30 * (index % 8)),
                            from: const Offset(0, 12),
                            pop: false,
                            child: widget.cardBuilder(shown[index]),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The row under the last card while the next page is on its way.
  Widget _buildFooter() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 14),
    child: Center(
      child: SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 3, color: Cartoon.orange),
      ),
    ),
  );
}
