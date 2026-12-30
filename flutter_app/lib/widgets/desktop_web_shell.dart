import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../services/app_assets_service.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'chat_bubble.dart';
import 'chat_panel_body.dart';
import 'player_profile_dialog.dart';
import 'scenic_lobby.dart';
import 'scenic_table.dart';

class _SidePanelScope extends InheritedWidget {
  const _SidePanelScope({required this.shown, required super.child});

  final bool shown;

  @override
  bool updateShouldNotify(_SidePanelScope old) => shown != old.shown;
}

/// A screen's own way into the chat, left out while the side panel already
/// shows it.
class HiddenBySidePanel extends StatelessWidget {
  const HiddenBySidePanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_SidePanelScope>();
    return scope?.shown ?? false ? const SizedBox.shrink() : child;
  }
}

/// The app on a desktop browser.
///
/// Every screen is drawn for a phone, and stretched across a monitor its rows
/// and buttons run edge to edge around cards that stay the same size. So the
/// app keeps a phone-shaped column in the middle, and the room left over holds
/// what a phone has to open a popup for: chat, the score record, friends.
///
/// The whole Navigator sits inside the column, so popups and sheets stay in it
/// without any screen knowing about this.
class DesktopWebShell extends StatelessWidget {
  const DesktopWebShell({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  /// The app's navigator, for popups opened from the side panel.
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  static const double panelWidth = 340;
  static const double _gap = 16;

  /// The column widens with a taller window, within what a phone layout takes.
  static double columnWidth(Size window) =>
      math.min(window.width, (window.height * 0.62).clamp(430.0, 560.0));

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final loggedIn = context.select<GameService, bool>((g) => g.isLoggedIn);
    final window = media.size;
    final width = columnWidth(window);
    final framed = window.width > width;
    final panel = loggedIn && window.width >= width + panelWidth + _gap * 3;
    final group = width + (panel ? _gap + panelWidth : 0);
    final left = (window.width - group) / 2;

    // The same three keyed slots whatever the window does: rebuilding the app
    // under a new parent would drop its state and its keyboard focus.
    return Stack(
      children: [
        Positioned.fill(
          key: const ValueKey('desktop-backdrop'),
          child: framed ? const _Backdrop() : const SizedBox.shrink(),
        ),
        Positioned(
          key: const ValueKey('desktop-app'),
          left: left,
          top: 0,
          bottom: 0,
          width: width,
          child: DecoratedBox(
            decoration: BoxDecoration(
              boxShadow: framed
                  ? const [BoxShadow(color: Color(0x99120A1E), blurRadius: 36)]
                  : null,
            ),
            child: ClipRect(
              child: MediaQuery(
                data: media.copyWith(size: Size(width, window.height)),
                child: _SidePanelScope(shown: panel, child: child),
              ),
            ),
          ),
        ),
        if (panel)
          Positioned(
            key: const ValueKey('desktop-panel'),
            left: left + width + _gap,
            top: _gap,
            bottom: _gap,
            width: panelWidth,
            child: _SidePanelHost(navigatorKey: navigatorKey),
          ),
      ],
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop();

  @override
  Widget build(BuildContext context) {
    final image =
        context.watch<AppAssetsService?>()?.backgroundImage ??
        AppAssetsService.bundledBackground();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF201630),
        image: DecorationImage(
          image: image,
          fit: BoxFit.cover,
          // Dimmed so the column in front reads as the thing to look at.
          colorFilter: const ColorFilter.mode(
            Color(0x80201630),
            BlendMode.srcOver,
          ),
        ),
      ),
    );
  }
}

/// The panel is outside the Navigator, so it brings the Material and Overlay a
/// text field expects to find above it.
class _SidePanelHost extends StatefulWidget {
  const _SidePanelHost({required this.navigatorKey});

  final GlobalKey<NavigatorState> navigatorKey;

  @override
  State<_SidePanelHost> createState() => _SidePanelHostState();
}

class _SidePanelHostState extends State<_SidePanelHost> {
  late final OverlayEntry _entry = OverlayEntry(
    builder: (_) => _SidePanel(navigatorKey: widget.navigatorKey),
  );

  @override
  void dispose() {
    _entry
      ..remove()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Overlay(initialEntries: [_entry]),
  );
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.navigatorKey});

  final GlobalKey<NavigatorState> navigatorKey;

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    final l10n = L10n.of(context);
    if (!game.hasRoom) {
      return _Card(
        title: l10n.friendsStatusFriend,
        child: _Friends(navigatorKey: navigatorKey),
      );
    }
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
            child: _Chat(navigatorKey: navigatorKey),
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
    final tichu = game.gameState;
    if (tichu != null) {
      return _Score(
        const ['TEAM A', 'TEAM B'],
        [
          tichu.totalScores['teamA'] ?? 0,
          tichu.totalScores['teamB'] ?? 0,
        ],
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
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Cartoon.userText(
                size: size,
                color: color ?? scenicHudInk,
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
            for (final n in score.names) cell(n, size: TypeScale.caption),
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
  const _Chat({required this.navigatorKey});

  final GlobalKey<NavigatorState> navigatorKey;

  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  final _text = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _text.dispose();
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
              : () => _openProfile(widget.navigatorKey, sender, game),
        );
      },
    );
  }
}

void _openProfile(
  GlobalKey<NavigatorState> navigatorKey,
  String nickname,
  GameService game,
) {
  final context = navigatorKey.currentContext;
  if (context != null) showPlayerProfileDialog(context, nickname, game);
}

class _Friends extends StatefulWidget {
  const _Friends({required this.navigatorKey});

  final GlobalKey<NavigatorState> navigatorKey;

  @override
  State<_Friends> createState() => _FriendsState();
}

class _FriendsState extends State<_Friends> {
  @override
  void initState() {
    super.initState();
    context.read<GameService>().requestFriends();
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    final l10n = L10n.of(context);
    final friends = [...game.friendsData]
      ..sort((a, b) {
        final online = (b['isOnline'] == true ? 1 : 0);
        return online - (a['isOnline'] == true ? 1 : 0);
      });
    if (friends.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            l10n.friendsEmptyList,
            textAlign: TextAlign.center,
            style: Cartoon.text(
              size: TypeScale.body,
              color: scenicHudInk.withValues(alpha: 0.7),
            ),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      itemCount: friends.length,
      itemBuilder: (context, i) {
        final friend = friends[i];
        final name = friend['nickname']?.toString() ?? '';
        final online = friend['isOnline'] == true;
        final room = friend['roomName']?.toString() ?? '';
        final status = !online
            ? l10n.friendsStatusOffline
            : room.isNotEmpty
            ? l10n.friendsStatusPlayingInRoom(room)
            : l10n.friendsStatusOnline;
        return ListTile(
          dense: true,
          onTap: () => _openProfile(widget.navigatorKey, name, game),
          leading: Icon(
            Icons.circle,
            size: 10,
            color: online
                ? const Color(0xFF5FD38A)
                : scenicHudInk.withValues(alpha: 0.3),
          ),
          minLeadingWidth: 12,
          title: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cartoon.userText(
              size: TypeScale.bodyLarge,
              color: scenicHudInk,
            ),
          ),
          subtitle: Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cartoon.userText(
              size: TypeScale.caption,
              color: scenicHudInk.withValues(alpha: 0.65),
            ),
          ),
        );
      },
    );
  }
}
