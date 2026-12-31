import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../models/game_state.dart';
import '../services/app_assets_service.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import '../utils/desktop_web.dart';
import 'chat_bubble.dart';
import 'chat_panel_body.dart';
import 'player_profile_dialog.dart';
import 'scenic_lobby.dart';
import 'scenic_table.dart';

/// A game on a computer screen: the board, scaled up as one piece, with the
/// score record and chat standing beside it.
///
/// The boards are drawn for a phone. Given the whole of a monitor their cards
/// stayed phone-sized while the buttons ran edge to edge; laid out smaller and
/// then enlarged, everything keeps its proportions.
class WebGameStage extends StatefulWidget {
  const WebGameStage({super.key, required this.child});

  final Widget child;

  static const double sideWidth = 340;

  /// Whether the side panel is holding the chat for the board at [context].
  static bool docks(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Docked>() != null;

  /// The chat line being written, shared by the panel and the board's own
  /// chat so that resizing the window does not leave two of them.
  static TextEditingController? draftOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Draft>()?.controller;

  /// The height the board is laid out at before it is enlarged.
  static const double _designHeight = 740;

  @override
  State<WebGameStage> createState() => _WebGameStageState();
}

class _WebGameStageState extends State<WebGameStage> {
  /// The board moves between the two layouts as the window is resized; the key
  /// takes what the player had picked along with it.
  final _board = GlobalKey();

  /// Kept here so that a half-written line outlives the panel.
  final _draft = TextEditingController();

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = KeyedSubtree(key: _board, child: widget.child);
    return _Draft(controller: _draft, child: _layout(context, child));
  }

  Widget _layout(BuildContext context, Widget child) {
    if (!isWideWeb(context)) return child;
    final media = MediaQuery.of(context);
    final area = Size(
      media.size.width - WebGameStage.sideWidth,
      media.size.height,
    );
    final scale = (area.height / WebGameStage._designHeight).clamp(1.0, 1.35);
    // An ultrawide monitor gets margins rather than a board a metre across.
    final width = math.min(area.width / scale, 1200.0);
    final height = area.height / scale;
    final image =
        context.watch<AppAssetsService?>()?.backgroundImage ??
        AppAssetsService.bundledBackground();
    return ColoredBox(
      color: const Color(0xFF201630),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                image: DecorationImage(image: image, fit: BoxFit.cover),
              ),
              child: Center(
                child: SizedBox(
                  width: width * scale,
                  height: area.height,
                  child: FittedBox(
                    child: SizedBox(
                      width: width,
                      height: height,
                      child: ClipRect(
                        child: MediaQuery(
                          data: media.copyWith(size: Size(width, height)),
                          child: _Docked(child: child),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: WebGameStage.sideWidth,
            child: Material(
              color: const Color(0xFF201630),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _SidePanel(draft: _draft),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Draft extends InheritedWidget {
  const _Draft({required this.controller, required super.child});

  final TextEditingController controller;

  @override
  bool updateShouldNotify(_Draft old) => controller != old.controller;
}

class _Docked extends InheritedWidget {
  const _Docked({required super.child});

  @override
  bool updateShouldNotify(_Docked old) => false;
}

/// A board's own way into the chat, left out while the side panel shows it.
class HiddenBySidePanel extends StatelessWidget {
  const HiddenBySidePanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      WebGameStage.docks(context) ? const SizedBox.shrink() : child;
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.draft});

  final TextEditingController draft;

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    final l10n = L10n.of(context);
    final score = _Score.of(game);
    return Column(
      children: [
        if (score != null) ...[
          // Takes what it needs, up to two fifths of the height.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.4,
            ),
            child: _Card(
              title: l10n.mtScoreHistory,
              shrink: true,
              child: _ScoreTable(score),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: _Card(
            title: l10n.gameChat,
            child: _Chat(draft: draft),
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.shrink = false});

  final String title;
  final Widget child;
  final bool shrink;

  static Widget _ink(Widget child) =>
      Material(type: MaterialType.transparency, child: child);

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xE6201630),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: scenicGlassEdge),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      mainAxisSize: shrink ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(
            title,
            style: Cartoon.text(size: TypeScale.title, color: scenicGold),
          ),
        ),
        // Its own Material, so the rows' ink paints above the card's colour.
        if (shrink)
          Flexible(child: _ink(child))
        else
          Expanded(child: _ink(child)),
      ],
    ),
  );
}

/// The score record of whichever game is on, as columns of totals and rounds.
class _Score {
  const _Score(this.names, this.totals, this.rounds);

  final List<String> names;
  final List<int> totals;

  /// (round number, one entry per column)
  final List<(int, List<String>)> rounds;

  static String _signed(int v) => v > 0 ? '+$v' : '$v';

  static _Score? of(GameService game) {
    final mighty = game.mightyGameState;
    if (mighty != null) {
      final players = mighty.players;
      return _Score(
        [for (final p in players) p.name],
        [for (final p in players) mighty.scores[p.id] ?? 0],
        [
          for (final r in mighty.scoreHistory)
            (r.round, [for (final p in players) _signed(r.scores[p.id] ?? 0)]),
        ],
      );
    }
    final sk = game.skGameState;
    if (sk != null) {
      return _Score(
        [for (final p in sk.players) p.name],
        [for (final p in sk.players) p.totalScore],
        [
          for (final (i, r) in sk.scoreHistory.indexed)
            (
              (r['round'] as num?)?.toInt() ?? i + 1,
              [
                for (final p in sk.players)
                  _signed(
                    ((r['scores'] as Map?)?[p.id]?['roundScore'] as num?)
                            ?.toInt() ??
                        0,
                  ),
              ],
            ),
        ],
      );
    }
    final ll = game.llGameState;
    if (ll != null) {
      return _Score(
        [for (final p in ll.players) p.name],
        [for (final p in ll.players) p.tokens],
        [
          for (final r in ll.roundHistory)
            (
              r.round,
              [
                for (final p in ll.players)
                  r.winners.contains(p.id) || r.winner == p.id ? '♥' : '·',
              ],
            ),
        ],
      );
    }
    // A Tichu spectator's state arrives as plain JSON.
    final watched = game.spectatorGameState;
    final tichu =
        game.gameState ??
        (watched == null ? null : GameStateData.fromJson(watched));
    if (tichu != null) {
      return _Score(
        const ['TEAM A', 'TEAM B'],
        [tichu.totalScores['teamA'] ?? 0, tichu.totalScores['teamB'] ?? 0],
        [
          for (final (i, r) in tichu.scoreHistory.indexed)
            (
              (r['round'] as num?)?.toInt() ?? i + 1,
              [
                _signed((r['teamA'] as num?)?.toInt() ?? 0),
                _signed((r['teamB'] as num?)?.toInt() ?? 0),
              ],
            ),
        ],
      );
    }
    return null;
  }
}

class _ScoreTable extends StatelessWidget {
  const _ScoreTable(this.score);

  final _Score score;

  @override
  Widget build(BuildContext context) {
    Widget cell(String text, {double size = TypeScale.body, Color? color}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
            // Six narrow columns: a score is shrunk rather than cut off.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                maxLines: 1,
                style: Cartoon.userText(
                  size: size,
                  color: color ?? scenicHudInk,
                ),
              ),
            ),
          ),
        );
    Widget row(String head, List<Widget> cells) => Row(
      children: [
        SizedBox(
          width: 30,
          child: Text(
            head,
            style: Cartoon.text(
              size: TypeScale.caption,
              color: scenicHudInk.withValues(alpha: 0.6),
            ),
          ),
        ),
        ...cells,
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row('', [
            for (final n in score.names)
              Expanded(
                child: Tooltip(
                  message: n,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      n,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Cartoon.userText(
                        size: TypeScale.caption,
                        color: scenicHudInk,
                      ),
                    ),
                  ),
                ),
              ),
          ]),
          row('', [
            for (final t in score.totals)
              cell('$t', size: TypeScale.title, color: scenicGold),
          ]),
          if (score.rounds.isNotEmpty)
            Flexible(
              child: ListView(
                shrinkWrap: true,
                // Newest first, so the last round never needs scrolling to.
                children: [
                  for (final (round, values) in score.rounds.reversed)
                    row('R$round', [for (final v in values) cell(v)]),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Chat extends StatefulWidget {
  const _Chat({required this.draft});

  final TextEditingController draft;

  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  TextEditingController get _text => widget.draft;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    final l10n = L10n.of(context);
    final messages = game.chatMessages;
    return ChatPanelBody(
      controller: _text,
      scrollController: _scroll,
      hintText: l10n.gameMessageHint,
      onTapMessages: () {},
      onSend: () {
        final message = _text.text.trim();
        if (message.isEmpty) return;
        game.sendChatMessage(message);
        _text.clear();
        if (_scroll.hasClients) _scroll.jumpTo(0);
      },
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final msg = messages[messages.length - 1 - index];
        final sender = msg['sender'] as String? ?? '';
        if (game.isBlocked(sender)) return const SizedBox.shrink();
        var message = msg['message'] as String? ?? '';
        if (message == 'chat_banned') {
          message = localizeChatBanned(
            msg['remainingMinutes'] as int? ?? 0,
            l10n,
          );
        }
        return ChatBubble(
          sender: sender,
          message: message,
          isMe: sender == game.playerName,
          game: game,
          onTap: sender.isEmpty
              ? null
              : () => showPlayerProfileDialog(context, sender, game),
        );
      },
    );
  }
}
