import '../theme/type_scale.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'rules_screen.dart';
import '../services/app_assets_service.dart';
import '../theme/cartoon.dart';
import '../widgets/scenic_lobby.dart';
import '../widgets/scenic_result.dart';
import '../widgets/scenic_table.dart';
import '../services/game_service.dart';
import '../models/mighty_game_state.dart';
import '../widgets/afk_kick_badge.dart';
import '../widgets/playing_card.dart';
import '../widgets/draggable_chat_panel.dart';
import '../widgets/connection_overlay.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/seat_chat_bubble.dart';
import '../widgets/bot_avatar.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/player_profile_dialog.dart';
import '../widgets/spectator_controls.dart';
import '../utils/spectator_line.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../widgets/game_chrome.dart';
import '../widgets/spectator_bottom_fill.dart';
import '../widgets/mid_game_join.dart';

class MightyGameScreen extends StatefulWidget {
  const MightyGameScreen({super.key});

  @override
  State<MightyGameScreen> createState() => _MightyGameScreenState();
}

/// 좌석 카드를 두 겹으로 나눠 그릴 때의 계층 선택. [photo] 는 사진·테두리·
/// 뱃지만, [overlay] 는 역할 라벨·이름·점수·먹은패 스트립만 그린다. 6인
/// 관전처럼 좌석들이 세로로 조금 겹치는 화면에서, 오버레이가 다음 좌석
/// 사진에 가려지지 않도록 photo 를 먼저 전부 깔고 overlay 를 그 위에
/// 얹는 방식이다.
enum SeatLayer { photo, overlay }

class _MightyGameScreenState extends State<MightyGameScreen> {
  // Bidding state
  int _bidPoints = 13;
  String _bidSuit = 'spade';

  // Kitty exchange state
  final Set<String> _discardSelection = {};
  String _friendCardSelection = '';
  String _friendMode = ''; // 'no_friend', 'first_trick', 'card'
  String _friendSuit = 'spade';
  String _friendRank = 'A';
  String? _selectedTrumpSuit; // null = no change
  String?
  _lastKnownTrumpSuit; // tracks the last trumpSuit we rendered for; used to resync _selectedTrumpSuit when the server confirms a change
  String?
  _lastKittyMightyCard; // last mighty card seen while in kitty_exchange — when trump change makes mighty change AND declarer no longer holds it, default the friend pick to mighty-friend

  // Kitty-phase contract-change banner: auto-dismissing overlay that
  // highlights trump/bid changes so non-declarers notice them.
  String? _kittyContractTrump;
  int? _kittyContractBid;
  _ContractChangeInfo? _contractChangeBanner;
  Timer? _contractChangeTimer;

  // Play state
  String? _selectedCard;
  String? _jokerSuitChoice;
  bool _jokerCallChoice = true; // default Yes for joker call

  // Timer
  Timer? _countdownTimer;
  int _remainingSeconds = 0;

  // Game end
  Timer? _gameEndCountdownTimer;
  int _gameEndCountdown = 3;
  bool _gameEndCountdownActive = false;

  // Phase tracking for clearing stale state
  String _lastPhase = '';

  // Track whether the local player was excluded last frame so we can clear
  // pseudo-spectator state (approved peeks, pending requests, viewing target)
  // when they rejoin the table next round.
  bool _wasSelfExcluded = false;

  // Track the number of completed tricks so we can clear a pre-selection when
  // a new trick starts (lead suit changes).
  int _lastTrickCount = -1;

  // Deal-miss reveal: user can dismiss; keyed by "round-playerId" so a new event re-shows
  String? _dismissedDealMissKey;

  // Kill reveal: same pattern — keyed by "round-targetCardId" so it only shows once
  String? _dismissedKillKey;
  // Auto-dismiss the kill reveal after a few seconds if the user doesn't tap.
  Timer? _killAutoDismissTimer;
  String? _killAutoDismissKey;
  Timer? _dealMissAutoDismissTimer;
  String? _dealMissAutoDismissKey;
  Timer? _settingAutoDismissTimer;
  String? _settingAutoDismissKey;
  // Setting-reveal dismissal (same pattern as deal-miss/kill).
  String? _dismissedSettingKey;
  String? _selectedKillCard;
  // Kill target picker: currently browsed suit panel (null = joker tab).
  String _killSuitTab = 'spade';

  // Spectator card view
  Timer? _cardViewRequestTimer;
  String? _viewingPlayerId;

  // Chat
  bool _chatOpen = false;
  bool _soundPanelOpen = false;
  bool _viewersOpen = false;
  bool _moreOpen = false;
  int _readChatCount = 0;
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();
  int _lastChatMessageCount = 0;

  GameService? _gameService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _gameService = context.read<GameService>();
      _readChatCount = _gameService!.chatMessages.length;
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateCountdown();
    });
  }

  @override
  void dispose() {
    _seatChat.dispose();
    _chatController.dispose();
    _chatScrollController.dispose();
    _countdownTimer?.cancel();
    _gameEndCountdownTimer?.cancel();
    _cardViewRequestTimer?.cancel();
    _contractChangeTimer?.cancel();
    _killAutoDismissTimer?.cancel();
    _dealMissAutoDismissTimer?.cancel();
    _settingAutoDismissTimer?.cancel();
    super.dispose();
  }

  void _updateCountdown() {
    if (!mounted) return;
    final state = _gameService?.mightyGameState;
    if (state == null || state.turnDeadline == null) {
      if (_remainingSeconds != 0) setState(() => _remainingSeconds = 0);
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final remaining = ((state.turnDeadline! - now) / 1000).ceil().clamp(0, 999);
    if (remaining != _remainingSeconds) {
      setState(() => _remainingSeconds = remaining);
      if (state.isMyTurn && remaining > 0 && remaining <= 3) {
        _gameService?.vibrate(strong: true);
      }
    }
  }

  void _syncGameEndCountdown(String phase) {
    if (phase == 'game_end') {
      if (_gameEndCountdownActive) return;
      _gameEndCountdownActive = true;
      _gameEndCountdown = 3;
      _gameEndCountdownTimer?.cancel();
      _gameEndCountdownTimer = Timer.periodic(const Duration(seconds: 1), (
        timer,
      ) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_gameEndCountdown <= 1) {
          timer.cancel();
          _gameEndCountdownActive = false;
          setState(() => _gameEndCountdown = 0);
          _gameService?.returnToRoom();
        } else {
          setState(() => _gameEndCountdown--);
        }
      });
    } else {
      _gameEndCountdownActive = false;
      _gameEndCountdownTimer?.cancel();
    }
  }

  String _displayCardId(String id) {
    if (id == 'mighty_joker') return 'joker';
    return id.replaceFirst('mighty_', '');
  }

  @override
  Widget build(BuildContext context) {
    final themeColors = context.watch<GameService>().themeGradient;

    return ConnectionOverlay(
      child: PopScope(
        canPop: false,
        // Android back: close an open panel first, otherwise leave the same
        // way the exit button does.
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_chatOpen || _viewersOpen || _soundPanelOpen || _moreOpen) {
            setState(() {
              _chatOpen = false;
              _viewersOpen = false;
              _soundPanelOpen = false;
              _moreOpen = false;
            });
            return;
          }
          final game = context.read<GameService>();
          if (game.isSpectator) {
            game.leaveRoom();
          } else {
            _showExitConfirmDialog(game);
          }
        },
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: SizedBox.expand(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ScenicGameBackground(
                    image: context.watch<AppAssetsService>().backgroundImage,
                    themeColors: themeColors,
                    themed: context.read<GameService>().equippedTheme != null,
                  ),
                ),
                // 손패 창은 SafeArea 안에 그려지므로, 홈 바가 있는 기기에서는
                // 창 아래 안전 영역에 배경 그라데이션이 그대로 비친다 — 창이
                // 거기서 잘린 것처럼 보인다.
                //
                // 전에는 여기서 직접 띠를 칠했는데 관전자에게만 칠했다
                // (`!g.isSpectator` 면 그만뒀다). 그런데 아래에 창을 그리는
                // 것은 플레이어도 같아서, 정작 대부분의 사람이 잘린 화면을
                // 봤다. 창을 만드는 _buildHandArea 는 둘을 가리지 않는다.
                //
                // 다른 게임 화면과 같은 위젯을 쓴다. 띠는 네 게임에서 같은
                // 문제이고, 화면마다 따로 칠하면 이번처럼 한 곳만 조건이
                // 어긋난 채 남는다.
                SpectatorBottomFill(
                  // 창이 보이는 동안만 — game_end 에서는 창이 사라진다
                  // (_buildActiveBoardStage 의 showBottomOverlay 와 같은 조건).
                  when: (g) =>
                      g.mightyGameState != null &&
                      g.mightyGameState!.phase != 'game_end',
                  // 창과 같은 함수에서 색을 받는다.
                  color: _bottomAreaColor,
                ),
                SafeArea(child: _buildMainContent()),
                // Edge-to-edge dim + result UI for round_end / game_end so the
                // dim layer extends into status bar / nav bar regions instead
                // of being clipped by SafeArea.
                Consumer<GameService>(
                  builder: (context, game, _) =>
                      _buildEndPhaseOverlay(context, game),
                ),
                // Kitty-exchange panel as a body-level overlay so it can
                // overlap the contract bar (shown higher) on small screens.
                Consumer<GameService>(
                  builder: (context, game, _) {
                    final s = game.mightyGameState;
                    if (s == null || s.phase != 'kitty_exchange') {
                      return const SizedBox.shrink();
                    }
                    return _buildKittyOverlay(game, s);
                  },
                ),
                // Setting-reveal overlay on top of everything (incl. the
                // round-result overlay) so it stays visible when a setting
                // declaration ends the round.
                Consumer<GameService>(
                  builder: (context, game, _) {
                    final s = game.mightyGameState;
                    final ev = s?.lastSettingEvent;
                    if (ev == null) return const SizedBox.shrink();
                    if (_dismissedSettingKey == '${ev.round}-${ev.playerId}') {
                      return const SizedBox.shrink();
                    }
                    return _buildSettingRevealOverlay(
                      ev,
                      trumpSuit: s!.trumpSuit,
                    );
                  },
                ),
                // 채팅창은 항상 제일 위 — 라운드/게임 결과 오버레이가 나와도
                // 열려 있으면 그 위에 뜬다. 사용자가 명시적으로 연 UI 라
                // 시스템 오버레이에 가려지면 안 된다.
                if (_chatOpen)
                  Consumer<GameService>(
                    builder: (context, game, _) => _buildChatPanel(game),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent() {
    return Consumer<GameService>(
      builder: (context, game, _) {
        final state = game.mightyGameState;
        if (state == null) {
          // A spectator with no game is routed to the shared waiting room
          // before this screen is ever built.
          return const Center(child: CircularProgressIndicator());
        }
        // Clear stale pseudo-spectator state when the local player
        // stops being killed (i.e. next round started and they
        // rejoined the table). Server-side permissions are already
        // wiped by pruneCardViewPermissions.
        {
          final myId = game.playerId;
          final isSelfExcluded =
              myId.isNotEmpty && state.excludedPlayers.contains(myId);
          if (_wasSelfExcluded && !isSelfExcluded) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                game.approvedCardViews.clear();
                game.pendingCardViewRequests.clear();
                _viewingPlayerId = null;
                _cardViewRequestTimer?.cancel();
              });
            });
          }
          if (_wasSelfExcluded != isSelfExcluded) {
            _wasSelfExcluded = isSelfExcluded;
          }
        }
        // Clear any pre-selection at trick boundaries: the lead suit
        // changes every trick, so whatever the user queued up before
        // may no longer be legal on the new trick.
        if (_lastTrickCount != state.tricks.length) {
          if (_lastTrickCount != -1 && _selectedCard != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() => _selectedCard = null);
            });
          }
          _lastTrickCount = state.tricks.length;
        }
        // Trump change during kitty_exchange may change which card is
        // mighty. If the new mighty isn't in declarer's hand, reset
        // the friend pick to mighty-friend so the host doesn't have
        // to re-pick manually.
        if (state.phase == 'kitty_exchange') {
          final currentMighty = state.mightyCard;
          if (_lastKittyMightyCard != null &&
              _lastKittyMightyCard != currentMighty &&
              currentMighty != null &&
              !state.myCards.contains(currentMighty)) {
            final parts = currentMighty.replaceFirst('mighty_', '').split('_');
            final newSuit = parts.isNotEmpty ? parts[0] : 'spade';
            final newRank = parts.length > 1 ? parts[1] : 'A';
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                _friendMode = 'card';
                _friendSuit = newSuit;
                _friendRank = newRank;
                _friendCardSelection = currentMighty;
              });
            });
          }
          _lastKittyMightyCard = currentMighty;
        } else if (_lastKittyMightyCard != null) {
          _lastKittyMightyCard = null;
        }
        // Clear stale state on phase change
        if (_lastPhase != state.phase) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _syncGameEndCountdown(state.phase);
            setState(() {
              _lastPhase = state.phase;
              _selectedCard = null;
              _jokerSuitChoice = null;
              _jokerCallChoice = true;
              if (state.phase == 'bidding') {
                _bidPoints = state.mode == '6p' ? 14 : 13;
                _bidSuit = 'spade';
                _discardSelection.clear();
                _friendCardSelection = '';
                _friendMode = '';
                _friendSuit = 'spade';
                _friendRank = 'A';
                _selectedTrumpSuit = null;
                _lastKnownTrumpSuit = null;
              }
              if (state.phase == 'kitty_exchange') {
                _discardSelection.clear();
                _selectedTrumpSuit = null;
                _lastKnownTrumpSuit = null;
                // Smart default, in priority order:
                //   1. Hand holds BOTH mighty AND joker → first-trick
                //      friend (strong hand, the first-trick winner
                //      makes a great partner).
                //   2. Missing mighty → call mighty as friend card.
                //   3. Suited bid, missing trump-A → call trump A.
                //   4. Missing joker → joker-call friend.
                //   5. Otherwise → leave unset so host picks
                //      explicitly (confirm button stays disabled).
                final myCards = state.myCards;
                final mightyCard = state.mightyCard;
                final trump = state.trumpSuit ?? 'spade';
                final isNT = trump == 'no_trump';
                final hasMighty =
                    mightyCard != null && myCards.contains(mightyCard);
                final hasJoker = myCards.contains('mighty_joker');
                final trumpAce = isNT ? null : 'mighty_${trump}_A';
                final hasTrumpAce =
                    trumpAce != null && myCards.contains(trumpAce);

                if (hasMighty && hasJoker) {
                  _friendMode = 'first_trick';
                  _friendCardSelection = 'first_trick';
                } else if (mightyCard != null && !hasMighty) {
                  final parts = mightyCard
                      .replaceFirst('mighty_', '')
                      .split('_');
                  _friendMode = 'card';
                  _friendSuit = parts.isNotEmpty ? parts[0] : 'spade';
                  _friendRank = parts.length > 1 ? parts[1] : 'A';
                  _friendCardSelection = 'mighty_${_friendSuit}_$_friendRank';
                } else if (trumpAce != null && !hasTrumpAce) {
                  _friendMode = 'card';
                  _friendSuit = trump;
                  _friendRank = 'A';
                  _friendCardSelection = trumpAce;
                } else if (!hasJoker) {
                  _friendMode = 'joker';
                  _friendCardSelection = 'mighty_joker';
                } else {
                  _friendMode = '';
                  _friendCardSelection = '';
                }
              }
            });
          });
        }

        // Clear selected card if it's no longer in hand
        if (_selectedCard != null && !state.myCards.contains(_selectedCard)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _selectedCard = null);
          });
        }

        // Kill-reveal auto-dismiss: when a fresh (non-dismissed) kill
        // event appears, schedule a 4-second auto-close so the
        // overlay doesn't block the game indefinitely if nobody
        // taps it. Keyed by round+targetCard so replaying the same
        // event in a later round re-arms the timer.
        if (state.lastKillEvent != null) {
          final killKey = '${state.round}-${state.lastKillEvent!.targetCardId}';
          final isActive = _dismissedKillKey != killKey;
          if (isActive && _killAutoDismissKey != killKey) {
            _killAutoDismissKey = killKey;
            _killAutoDismissTimer?.cancel();
            _killAutoDismissTimer = Timer(const Duration(seconds: 4), () {
              if (!mounted) return;
              setState(() => _dismissedKillKey = killKey);
            });
          } else if (!isActive && _killAutoDismissKey == killKey) {
            _killAutoDismissTimer?.cancel();
          }
        }

        // Deal-miss reveal auto-dismiss (same 5s pattern as kill so the
        // full-screen overlay never blocks the table indefinitely).
        if (state.lastDealMissEvent != null) {
          final dmKey =
              '${state.lastDealMissEvent!.round}-${state.lastDealMissEvent!.playerId}';
          final isActive = _dismissedDealMissKey != dmKey;
          if (isActive && _dealMissAutoDismissKey != dmKey) {
            _dealMissAutoDismissKey = dmKey;
            _dealMissAutoDismissTimer?.cancel();
            _dealMissAutoDismissTimer = Timer(const Duration(seconds: 5), () {
              if (!mounted) return;
              setState(() => _dismissedDealMissKey = dmKey);
            });
          } else if (!isActive && _dealMissAutoDismissKey == dmKey) {
            _dealMissAutoDismissTimer?.cancel();
          }
        }

        // Setting reveal auto-dismiss (same pattern).
        if (state.lastSettingEvent != null) {
          final stKey =
              '${state.lastSettingEvent!.round}-${state.lastSettingEvent!.playerId}';
          final isActive = _dismissedSettingKey != stKey;
          if (isActive && _settingAutoDismissKey != stKey) {
            _settingAutoDismissKey = stKey;
            _settingAutoDismissTimer?.cancel();
            _settingAutoDismissTimer = Timer(const Duration(seconds: 5), () {
              if (!mounted) return;
              setState(() => _dismissedSettingKey = stKey);
            });
          } else if (!isActive && _settingAutoDismissKey == stKey) {
            _settingAutoDismissTimer?.cancel();
          }
        }

        // Kitty-phase contract-change detection: flash a banner when
        // the declarer changes trump or raises the bid so the other
        // players notice the contract shift.
        if (state.phase == 'kitty_exchange' && state.declarer != null) {
          final currTrump = state.trumpSuit;
          final currBid = (state.currentBid['points'] as num?)?.toInt();
          if (_kittyContractTrump != null && _kittyContractBid != null) {
            final trumpChanged =
                currTrump != null && currTrump != _kittyContractTrump;
            final bidRaised = currBid != null && currBid > _kittyContractBid!;
            if (trumpChanged || bidRaised) {
              final info = _ContractChangeInfo(
                oldTrump: trumpChanged ? _kittyContractTrump : null,
                newTrump: trumpChanged ? currTrump : null,
                oldBid: bidRaised ? _kittyContractBid : null,
                newBid: bidRaised ? currBid : null,
              );
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                setState(() => _contractChangeBanner = info);
                _contractChangeTimer?.cancel();
                _contractChangeTimer = Timer(
                  const Duration(milliseconds: 2600),
                  () {
                    if (!mounted) return;
                    setState(() => _contractChangeBanner = null);
                  },
                );
              });
            }
          }
          _kittyContractTrump = currTrump;
          _kittyContractBid = currBid;
        } else {
          if (_kittyContractTrump != null || _kittyContractBid != null) {
            _kittyContractTrump = null;
            _kittyContractBid = null;
          }
        }

        return Stack(
          children: [
            Column(
              children: [
                _buildTopBar(state, game),
                Expanded(child: _buildActiveBoardStage(state, game)),
              ],
            ),
            if (_moreOpen) _buildMoreMenu(game),
            if (_viewersOpen) _buildViewersPanel(game),
            if (_soundPanelOpen) _buildSoundPanel(game),
            // 채팅창은 outer stack (라운드 결과 오버레이 위)에서 그린다 —
            // 여기 안에 두면 라운드 결과 dim/UI 에 덮여서 열려 있어도 안 보인다.
            if (game.hasIncomingCardViewRequests)
              _buildCardViewRequestPopup(game),
            if (game.timeoutPlayerName != null)
              _buildTimeoutBanner(game.timeoutPlayerName!),
            if (game.desertedPlayerName != null)
              _buildDesertionBanner(
                game.desertedPlayerName!,
                game.desertedReason ?? 'leave',
              ),
            if (game.errorMessage != null)
              _buildErrorBanner(game.errorMessage!),
            if (state.lastDealMissEvent != null &&
                _dismissedDealMissKey !=
                    '${state.lastDealMissEvent!.round}-${state.lastDealMissEvent!.playerId}')
              _buildDealMissRevealOverlay(state.lastDealMissEvent!),
            // The declarer chose the kill target, so they don't need
            // the reveal popup — only show it to everyone else.
            if (state.lastKillEvent != null &&
                game.playerId != state.declarer &&
                _dismissedKillKey !=
                    '${state.round}-${state.lastKillEvent!.targetCardId}')
              _buildKillRevealOverlay(state, state.lastKillEvent!),
            // NOTE: the setting-reveal overlay is rendered at the top
            // of the body Stack (above the round-result overlay) so it
            // isn't hidden behind the round result.
            if (_contractChangeBanner != null)
              _buildContractChangeBanner(_contractChangeBanner!),
          ],
        );
      },
    );
  }

  Widget _buildEndPhaseOverlay(BuildContext context, GameService game) {
    final state = game.mightyGameState;
    if (state == null) return const SizedBox.shrink();
    final isRoundEnd = state.phase == 'round_end';
    final isGameEnd = state.phase == 'game_end';
    if (!isRoundEnd && !isGameEnd) return const SizedBox.shrink();
    if (isGameEnd) return _buildGameEndUI(state, game);
    return Stack(
      children: [
        // Full-bleed dim (extends into status bar / nav bar regions).
        Positioned.fill(
          child: IgnorePointer(
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.10)),
          ),
        ),
        // Result UI inside its own SafeArea so the content stays readable.
        SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
              child: _buildRoundEndUI(state),
            ),
          ),
        ),
      ],
    );
  }

  /// The last thing each player said, over their waiting-room seat.
  late final SeatChatBubbles _seatChat = SeatChatBubbles(() {
    if (mounted) setState(() {});
  });

  /// 손패에서 기루다 카드 바탕에 까는 연한 형광 노랑(문양과 무관).
  static const Color _trumpCardTint = Color(0xFFF2FF4D);

  /// 관전자와 킬당한 사람은 크림색 패 보기 창, 나머지는 손패 창.
  Color _bottomAreaColor(GameService g) {
    final state = g.mightyGameState;
    if (g.isSpectator ||
        (g.playerId.isNotEmpty &&
            (state?.excludedPlayers.contains(g.playerId) ?? false))) {
      return Cartoon.paper;
    }
    return scenicHandColor(
      g,
      myTurn: state?.phase == 'playing' && state!.isMyTurn,
    );
  }

  // ── Top Bar (SK-style) ──
  Widget _buildTopBar(MightyGameStateData state, GameService game) {
    final hasCurrentBidder = state.currentBid['bidder'] != null;
    final showContractInfo =
        (state.declarer != null &&
            state.phase != 'bidding' &&
            state.phase != 'dealing') ||
        (state.phase == 'bidding' &&
            (hasCurrentBidder || state.dealMissPool > 0));

    // Spectators get the shared flat header (see SpectatorHeader) so all four
    // games' spectator bars look alike; the chip row below stays for players.
    if (game.isSpectator) {
      final l10n = L10n.of(context);
      final roundText = state.phase == 'round_end'
          ? l10n.mtRoundOnly(state.round.toString())
          : l10n.mtRoundPhase(state.round.toString(), _phaseLabel(state.phase));
      return Column(
        children: [
          SpectatorHeader(
            game: game,
            statusLine: roundText,
            statusTrailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.spectatorTargetScore(game.roomTargetScore),
                  style: Cartoon.text(
                    size: TypeScale.caption,
                    color: Cartoon.ink.withValues(alpha: 0.78),
                  ),
                ),
                // Same slot Tichu uses for its tappable score chips.
                const SizedBox(width: 8),
                SpectatorStatusChip(
                  icon: Icons.leaderboard_outlined,
                  label: l10n.gameScoreHistory,
                  onTap: () => _showScoreHistoryDialog(state, game),
                ),
              ],
            ),
            actions: [
              _buildTopActionButton(
                icon: Icons.chat_bubble_outline_rounded,
                active: _chatOpen,
                badgeCount: _chatOpen
                    ? 0
                    : (game.chatMessages.length - _readChatCount).clamp(0, 99),
                onTap: () {
                  setState(() {
                    _chatOpen = !_chatOpen;
                    if (_chatOpen) {
                      _readChatCount = game.chatMessages.length;
                      _moreOpen = false;
                      _viewersOpen = false;
                      _soundPanelOpen = false;
                      _scrollChatToBottom();
                    }
                  });
                },
              ),
              const SizedBox(width: 6),
              _buildTopActionButton(
                icon: Icons.more_horiz,
                active: _moreOpen,
                onTap: () {
                  setState(() {
                    _moreOpen = !_moreOpen;
                    if (_moreOpen) {
                      _chatOpen = false;
                      _viewersOpen = false;
                      _soundPanelOpen = false;
                    } else {
                      _soundPanelOpen = false;
                    }
                  });
                },
              ),
            ],
          ),
          if (showContractInfo) _buildContractInfoBar(state, game),
        ],
      );
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          // The finish line is not here: as a bare number beside the round it
          // read as part of the score rather than as a goal. It lives in the
          // score-history popup, spelled out.
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: scenicGlass,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: scenicGlassEdge),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.style, size: 15, color: scenicHudInk),
                    const SizedBox(width: 5),
                    Text(
                      state.phase == 'round_end'
                          ? L10n.of(context).mtRoundOnly(state.round.toString())
                          : L10n.of(context).mtRoundPhase(
                              state.round.toString(),
                              _phaseLabel(state.phase),
                            ),
                      style: Cartoon.text(
                        size: TypeScale.body,
                        color: scenicHudInk,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // Shown from round 1 on: the popup itself says when there is
              // nothing to show, rather than the button appearing later and
              // moving everything beside it.
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _buildTopActionButton(
                  icon: Icons.leaderboard_outlined,
                  active: false,
                  onTap: () => _showScoreHistoryDialog(state, game),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _buildTopActionButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  active: _chatOpen,
                  badgeCount: _chatOpen
                      ? 0
                      : (game.chatMessages.length - _readChatCount).clamp(
                          0,
                          99,
                        ),
                  onTap: () {
                    setState(() {
                      _chatOpen = !_chatOpen;
                      if (_chatOpen) {
                        _readChatCount = game.chatMessages.length;
                        _moreOpen = false;
                        _viewersOpen = false;
                        _soundPanelOpen = false;
                        _scrollChatToBottom();
                      }
                    });
                  },
                ),
              ),
              _buildTopActionButton(
                icon: Icons.more_horiz,
                active: _moreOpen,
                onTap: () {
                  setState(() {
                    _moreOpen = !_moreOpen;
                    if (_moreOpen) {
                      _chatOpen = false;
                      _viewersOpen = false;
                      _soundPanelOpen = false;
                    } else {
                      _soundPanelOpen = false;
                    }
                  });
                },
              ),
            ],
          ),
        ),
        if (showContractInfo) _buildContractInfoBar(state, game),
      ],
    );
  }

  Widget _buildSoundPanel(GameService game) {
    return Positioned(
      top: 120,
      right: 8,
      child: SpectatorSoundPanel(game: game, width: 190),
    );
  }

  Widget _buildViewersPanel(GameService game) {
    return Positioned(
      top: 56,
      right: 8,
      child: Container(
        width: 210,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: Cartoon.panelDecoration(radius: 18, shadowOffset: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.visibility_rounded, size: 18, color: Cartoon.ink),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    L10n.of(context).gameViewingMyCards,
                    style: Cartoon.text(size: TypeScale.bodyLarge),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _viewersOpen = false),
                  child: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: Cartoon.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (game.cardViewers.isEmpty)
              Text(
                L10n.of(context).skGameNoViewers,
                style: Cartoon.text(
                  size: TypeScale.body,
                  color: Cartoon.ink.withValues(alpha: 0.78),
                ),
              )
            else
              ...game.cardViewers.map((viewer) {
                final nickname = viewer['nickname'] ?? '';
                final spectatorId = viewer['id'] ?? '';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.person_rounded,
                        size: 17,
                        color: Cartoon.ink.withValues(alpha: 0.6),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          nickname,
                          style: Cartoon.userText(size: TypeScale.body),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => game.revokeCardView(spectatorId),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: gamePillDecoration(
                            radius: 8,
                            color: Cartoon.surface(const Color(0xFFFFD9D6)),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: Cartoon.red,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            Container(
              height: 2,
              margin: const EdgeInsets.symmetric(vertical: 8),
              color: Cartoon.ink.withValues(alpha: 0.15),
            ),
            _buildCardViewPrefSection(game),
          ],
        ),
      ),
    );
  }

  Widget _buildCardViewPrefSection(GameService game) {
    final l10n = L10n.of(context);
    Widget radio({
      required String value,
      required String label,
      required IconData icon,
      required Color color,
    }) {
      final selected = game.cardViewPref == value;
      return GestureDetector(
        onTap: () => game.setCardViewPref(value),
        child: Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration:
              gamePillDecoration(
                radius: 12,
                color: selected ? Cartoon.tint(color, 0.8) : Cartoon.cream,
              ).copyWith(
                border: Border.all(
                  color: selected ? color : Cartoon.ink.withValues(alpha: 0.35),
                  width: selected ? 2.4 : 1.6,
                ),
              ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? color : Cartoon.ink.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: Cartoon.text(
                    size: TypeScale.body,
                    color: selected ? color : Cartoon.ink,
                  ),
                ),
              ),
              if (selected) Icon(Icons.check_rounded, size: 16, color: color),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.gameCardViewPolicyTitle,
          style: Cartoon.text(size: TypeScale.body),
        ),
        const SizedBox(height: 6),
        radio(
          value: 'ask',
          label: l10n.gameCardViewPolicyAsk,
          icon: Icons.help_outline,
          color: Cartoon.blue,
        ),
        radio(
          value: 'always_allow',
          label: l10n.gameCardViewPolicyAllow,
          icon: Icons.check_circle_rounded,
          color: Cartoon.green,
        ),
        radio(
          value: 'always_deny',
          label: l10n.gameCardViewPolicyDeny,
          icon: Icons.block_rounded,
          color: Cartoon.red,
        ),
      ],
    );
  }

  Widget _buildMoreMenu(GameService game) {
    final hasViewers = game.cardViewers.isNotEmpty;
    return Positioned(
      top: 56,
      right: 8,
      child: Container(
        // Players see 4 actions (incl. card-view); spectators have no cards so
        // the card-view button is hidden and the menu is narrower.
        width: game.isSpectator ? 206 : 258,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: Cartoon.panelDecoration(radius: 18, shadowOffset: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildTopActionButton(
              icon: Icons.people_alt,
              active: false,
              badgeCount: game.spectators.length,
              onTap: () {
                setState(() {
                  _moreOpen = false;
                  _soundPanelOpen = false;
                });
                showSpectatorListDialog(context, game);
              },
            ),
            // Card-view policy controls — players only (spectators have no
            // cards for anyone to view).
            if (!game.isSpectator)
              _buildTopActionButton(
                icon: Icons.visibility,
                active: _viewersOpen,
                badgeCount: hasViewers ? game.cardViewers.length : 0,
                onTap: () {
                  setState(() {
                    _moreOpen = false;
                    _soundPanelOpen = false;
                    _viewersOpen = !_viewersOpen;
                  });
                },
              ),
            _buildTopActionButton(
              icon: game.sfxVolume <= 0.01 ? Icons.volume_off : Icons.volume_up,
              active: _soundPanelOpen,
              onTap: () {
                setState(() {
                  _soundPanelOpen = !_soundPanelOpen;
                  // ⋯ 메뉴는 닫지 않는다. 소리를 줄이려고 누른 건데 방금 연
                  // 버튼들이 같이 사라지면, 조절을 마치고 다시 ⋯ 부터 눌러야
                  // 한다. 조절바는 메뉴 아래(top 120 · 메뉴는 56~113)에
                  // 자리를 잡아 두 개가 같이 보인다.
                  if (_soundPanelOpen) {
                    _viewersOpen = false;
                  }
                });
              },
            ),
            _buildTopActionButton(
              icon: Icons.menu_book_rounded,
              active: false,
              onTap: () {
                setState(() {
                  _moreOpen = false;
                  _soundPanelOpen = false;
                });
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const RulesScreen(initialGame: 'mighty'),
                  ),
                );
              },
            ),
            _buildTopActionButton(
              icon: Icons.exit_to_app,
              active: false,
              iconColor: Cartoon.red,
              onTap: () {
                setState(() {
                  _moreOpen = false;
                  _soundPanelOpen = false;
                });
                // Spectators can leave immediately (no game state to lose);
                // only players get the "really leave?" confirm. Matches SK.
                if (game.isSpectator) {
                  game.leaveRoom();
                } else {
                  _showExitConfirmDialog(game);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContractInfoBar(MightyGameStateData state, GameService game) {
    final isBidding = state.phase == 'bidding';
    final leaderId = isBidding
        ? state.currentBid['bidder'] as String?
        : state.declarer;
    final leaderName = leaderId == null
        ? ''
        : (state.players
                  .where((p) => p.id == leaderId)
                  .map((p) => p.name)
                  .firstOrNull ??
              '');
    final bidPoints = state.currentBid['points'];
    final bidSuit = state.currentBid['suit'];
    final hasBid = bidPoints != null && (bidPoints is num) && bidPoints > 0;

    // Info bar shows WHICH CARD is the friend, not who the partner is.
    // The reveal (partner name) is already visible on the scoreboard via
    // the 'Friend' role badge, so we don't need to duplicate it here.
    String? friendCardSuit;
    String? friendCardRank;
    String friendSuffixText = '';
    String? friendSpecialText;
    if (!isBidding) {
      final friendCard = state.friendCard;
      if (friendCard == null) {
        friendSpecialText = L10n.of(context).mtSolo;
      } else if (friendCard == 'mighty_joker') {
        friendSpecialText = L10n.of(context).mtFriendCardJoker;
        friendSuffixText = ' ${L10n.of(context).mtFriend}';
      } else if (friendCard == 'no_friend') {
        friendSpecialText = L10n.of(context).mtFriendCardSolo;
      } else if (friendCard == 'first_trick') {
        friendSpecialText = L10n.of(context).mtFriendCard1st;
        friendSuffixText = ' ${L10n.of(context).mtFriend}';
      } else {
        final parts = friendCard.replaceFirst('mighty_', '').split('_');
        if (parts.length == 2) {
          friendCardSuit = parts[0];
          friendCardRank = parts[1];
          friendSuffixText = ' ${L10n.of(context).mtFriend}';
        }
      }
    }
    final hasFriendInfo = friendCardSuit != null || friendSpecialText != null;
    // Plain-text version used only for width estimation below.
    final friendEstimateText = friendCardSuit != null
        ? '$friendCardRank$friendSuffixText'
        : '${friendSpecialText ?? ''}$friendSuffixText';

    final showTrumpCounter =
        state.remainingTrumps != null && game.hasMightyTrumpCounter;

    // Estimate the center content's width using rough per-character widths.
    // CJK glyphs are roughly em-wide; ASCII a bit narrower. Used only to decide
    // whether the right-side deal-miss chip would overlap the centered info,
    // not for layout — Stack handles the actual positioning.
    double estimateTextWidth(String text, double charWidth) =>
        text.runes.length * charWidth;
    double centerEstimate = 0;
    if (leaderName.isNotEmpty) {
      centerEstimate += estimateTextWidth(leaderName, 11) + 6;
    }
    if (hasBid) {
      // SuitIcon(11) + gap(3) + "{points}공약" (Korean) ~ 4 glyphs after points
      final bidPointsText = L10n.of(
        context,
      ).mtContractWithPoints(bidPoints.toInt());
      centerEstimate +=
          14 + estimateTextWidth(bidPointsText, 12) + 12; // padding
    }
    if (!isBidding && hasFriendInfo) {
      centerEstimate +=
          estimateTextWidth(friendEstimateText, 10) +
          (friendCardSuit != null ? 12 : 0) + // SuitIcon
          18; // separator + spacing
    }

    final dealMissFullWidth = state.dealMissPool > 0
        ? estimateTextWidth(
                L10n.of(context).mtDealMissPool(state.dealMissPool.toString()),
                10,
              ) +
              16
        : 0.0;

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 2),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Cartoon.paper.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          // Half-center span occupies width/2 ± centerEstimate/2.
          final centerRight = (width + centerEstimate) / 2;
          final dealMissLeftIfFull = width - dealMissFullWidth;
          final useCompactDealMiss =
              state.dealMissPool > 0 && centerRight > dealMissLeftIfFull - 6;

          final centerContent = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leaderName.isNotEmpty)
                Text(leaderName, style: Cartoon.text(size: TypeScale.body)),
              if (leaderName.isNotEmpty && hasBid) const SizedBox(width: 7),
              if (hasBid)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: gamePillDecoration(
                    radius: 10,
                    color: _bidFillColor(bidSuit?.toString()),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SuitIcon(
                        suit: bidSuit?.toString() ?? '',
                        size: 14,
                        color: Cartoon.inkOn(
                          _bidFillColor(bidSuit?.toString()),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        L10n.of(
                          context,
                        ).mtContractWithPoints(bidPoints.toInt()),
                        style: Cartoon.text(
                          size: TypeScale.bodyLarge,
                          color: Cartoon.inkOn(
                            _bidFillColor(bidSuit?.toString()),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!isBidding && hasFriendInfo) ...[
                const SizedBox(width: 7),
                Text(
                  '/',
                  style: Cartoon.text(
                    size: TypeScale.body,
                    color: Cartoon.ink.withValues(alpha: 0.4),
                  ),
                ),
                const SizedBox(width: 7),
                if (friendCardSuit != null) ...[
                  SuitIcon(
                    suit: friendCardSuit,
                    size: 13,
                    color: _bidAccentColor(friendCardSuit),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '$friendCardRank$friendSuffixText',
                    style: Cartoon.text(
                      size: TypeScale.body,
                      color: _bidAccentColor(friendCardSuit),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ] else
                  Text(
                    '${friendSpecialText ?? ''}$friendSuffixText',
                    style: Cartoon.text(
                      size: TypeScale.body,
                      color: Cartoon.ink.withValues(alpha: 0.78),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ],
          );

          final dealMissChip = state.dealMissPool > 0
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: gamePillDecoration(
                    radius: 10,
                    color: Cartoon.surface(const Color(0xFFFFE3DC)),
                  ),
                  child: Text(
                    useCompactDealMiss
                        ? state.dealMissPool.toString()
                        : L10n.of(
                            context,
                          ).mtDealMissPool(state.dealMissPool.toString()),
                    style: Cartoon.text(
                      size: TypeScale.caption,
                      color: Cartoon.red,
                    ),
                  ),
                )
              : null;

          return Stack(
            alignment: Alignment.center,
            children: [
              // Center content sits at the true row center regardless of the
              // side chips' widths.
              centerContent,
              if (showTrumpCounter)
                Align(
                  alignment: Alignment.centerLeft,
                  child: _buildTrumpCounterLabel(state),
                ),
              if (dealMissChip != null)
                Align(alignment: Alignment.centerRight, child: dealMissChip),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTrumpCounterLabel(MightyGameStateData state) {
    final trumps = state.remainingTrumps!;
    final count = (trumps['count'] as num?)?.toInt() ?? 0;
    final suit = trumps['suit']?.toString() ?? '';
    final isZero = count == 0;
    final tone = isZero ? Cartoon.red : _bidAccentColor(suit);
    // 아이콘+숫자만 있으면 상단 바에 묻혀서, 알약 바탕을 깔아 눈에 띄게 한다.
    // 0장이면 빨간 바탕으로 바뀌어 기루다가 다 나갔음을 바로 알린다.
    final fill = isZero ? const Color(0xFFFFE3DC) : const Color(0xFFFFF6B8);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: gamePillDecoration(radius: 12, color: Cartoon.surface(fill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SuitIcon(suit: suit, size: 17, color: tone),
          const SizedBox(width: 4),
          Text(
            '$count',
            style: Cartoon.text(size: TypeScale.title, color: tone),
          ),
        ],
      ),
    );
  }

  Widget _buildTopActionButton({
    required IconData icon,
    required VoidCallback onTap,
    required bool active,
    int badgeCount = 0,
    Color? iconColor,
  }) {
    return SpectatorActionButton(
      icon: icon,
      active: active,
      onTap: onTap,
      badgeCount: badgeCount,
      iconColor: iconColor,
      glass: true,
    );
  }

  void _scrollChatToBottom() {
    // DraggableChatPanel's list is reverse:true, so offset 0 == newest.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_chatScrollController.hasClients) return;
      _chatScrollController.jumpTo(0);
    });
  }

  void _sendChatMessage(GameService game) {
    final message = _chatController.text.trim();
    if (message.isEmpty) return;
    game.sendChatMessage(message);
    _chatController.clear();
    _scrollChatToBottom();
  }

  /// 관전자 명단 배너. 대기실과 같은 이름 목록 규칙(spectatorLine)을 써서
  /// 표시할 예산이 넘치면 "+N 명"으로 접고, 눌러 전체 목록 다이얼로그를 연다.
  Widget? _buildSpectatorStrip(GameService game) {
    final watchers = game.spectators;
    if (watchers.isEmpty) return null;
    final names = [
      for (final w in watchers) (w['nickname'] ?? '').toString(),
    ].where((n) => n.isNotEmpty).toList();
    if (names.isEmpty) return null;

    final line = spectatorLine(names);
    final shown = line.shown;
    final hidden = line.hidden;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
      decoration: BoxDecoration(
        color: Cartoon.cream,
        border: Border(
          bottom: BorderSide(
            color: Cartoon.ink.withValues(alpha: 0.25),
            width: 1.6,
          ),
        ),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              L10n.of(context).lobbySpectatorLabel,
              style: Cartoon.text(
                size: TypeScale.caption,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ).copyWith(height: 1.35),
            ),
          ),
          for (var i = 0; i < shown.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () =>
                  _showPlayerProfileDialog(shown[i], game, isBot: false),
              child: Text(
                '${shown[i]}${i < shown.length - 1 || hidden > 0 ? ', ' : ''}',
                style: Cartoon.userText(
                  size: TypeScale.caption,
                  color: Cartoon.ink.withValues(alpha: 0.78),
                  height: 1.35,
                ),
              ),
            ),
          if (hidden > 0)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showSpectatorListDialog(context, game),
              child: Text(
                L10n.of(context).lobbySpectatorMore(hidden),
                style: Cartoon.text(
                  size: TypeScale.caption,
                  color: Cartoon.blue,
                ).copyWith(height: 1.35),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChatPanel(GameService game) {
    if (game.chatMessages.length != _lastChatMessageCount) {
      _lastChatMessageCount = game.chatMessages.length;
      _readChatCount = game.chatMessages.length;
      _scrollChatToBottom();
    }
    return DraggableChatPanel(
      accentColor: Cartoon.onSurface(const Color(0xFF1565C0)),
      sendIconColor: Cartoon.onSurface(const Color(0xFF1565C0)),
      title: L10n.of(context).mtChat,
      hintText: L10n.of(context).mtTypeMessage,
      controller: _chatController,
      scrollController: _chatScrollController,
      onSend: () => _sendChatMessage(game),
      onClose: () => setState(() => _chatOpen = false),
      // 관전자 명단은 채팅창 상단에 붙인다 — 대기실 채팅창과 같은 곳
      // 이므로 관전 중 사용자도 여기서 누가 보고 있는지 한눈에 본다.
      banner: _buildSpectatorStrip(game),
      itemCount: game.chatMessages.length,
      itemBuilder: (context, index) {
        final msg = game.chatMessages[game.chatMessages.length - 1 - index];
        final sender = msg['sender'] as String? ?? '';
        String message = msg['message'] as String? ?? '';
        if (message == 'chat_banned') {
          final mins = msg['remainingMinutes'] as int? ?? 0;
          message = localizeChatBanned(mins, L10n.of(context));
        }
        final isMe = sender == game.playerName;
        final isBlocked = sender.isNotEmpty && game.isBlocked(sender);
        if (isBlocked) return const SizedBox.shrink();
        return _buildChatBubble(sender, message, isMe, game);
      },
    );
  }

  /// The shared bubble, like every other screen. Mighty had its own copy that
  /// drew a grey circle with the first letter of the nickname and swallowed
  /// taps — so this was the one chat panel with no profile photo and no way to
  /// open a profile from it.
  Widget _buildChatBubble(
    String sender,
    String message,
    bool isMe,
    GameService game,
  ) {
    return ChatBubble(
      sender: sender,
      message: message,
      isMe: isMe,
      game: game,
      mineColor: Cartoon.onSurface(const Color(0xFF1565C0)),
      onTap: sender.isEmpty
          ? null
          : () => _showPlayerProfileDialog(
              sender,
              game,
              isBot: _isBotNickname(game, sender),
            ),
    );
  }

  /// Bots have no account, so their bubble must open the bot blurb rather than
  /// a profile lookup that will never resolve.
  bool _isBotNickname(GameService game, String nickname) {
    final players = game.mightyGameState?.players ?? const [];
    for (final p in players) {
      if (p.name == nickname) return p.id.startsWith('bot_');
    }
    return false;
  }

  void _showExitConfirmDialog(GameService game) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Cartoon.paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: Cartoon.ink, width: 2.5),
        ),
        title: Text(
          L10n.of(context).mtLeaveGame,
          style: Cartoon.text(size: TypeScale.headline),
        ),
        // A mid-game-join room hands the seat to a bot instead of ending
        // the match; say so rather than warning about the wrong outcome.
        content: Text(
          game.canLeaveInProgress
              ? L10n.of(
                  context,
                ).midLeaveConfirmBody(kMidGameJoinCooldownMinutes)
              : L10n.of(context).mtLeaveConfirm,
          style: Cartoon.text(size: TypeScale.bodyLarge, height: 1.4),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            style: TextButton.styleFrom(foregroundColor: Cartoon.ink),
            child: Text(
              L10n.of(context).mtCancel,
              style: Cartoon.text(size: TypeScale.title),
            ),
          ),
          gameButton(L10n.of(context).mtLeave, () {
            Navigator.pop(ctx);
            game.leaveRoom();
          }, color: Cartoon.red),
        ],
      ),
    );
  }

  // Build the compact pass / bid chip shown on a scoreboard tile during the
  // bidding phase. p.bid is either the string 'pass' or a Map {points, suit}.
  Widget? _bidScoreboardBadge(dynamic bid) {
    if (bid == 'pass') {
      return Text(
        'PASS',
        style: Cartoon.text(
          size: TypeScale.body,
          color: Cartoon.ink.withValues(alpha: 0.4),
        ),
      );
    }
    if (bid is Map) {
      final points = bid['points'];
      final suit = bid['suit']?.toString() ?? '';
      final accent = _bidAccentColor(suit);
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SuitIcon(suit: suit, size: 13, color: accent),
          const SizedBox(width: 3),
          Text(
            '$points',
            style: Cartoon.text(size: TypeScale.body, color: accent),
          ),
        ],
      );
    }
    return null;
  }

  Widget _buildTableBoard(MightyGameStateData state, GameService game) {
    _seatChat.consume(game);
    final isLandscape =
        !kIsWeb && MediaQuery.of(context).orientation == Orientation.landscape;
    final myId = game.playerId;
    final isSelfExcluded =
        myId.isNotEmpty && state.excludedPlayers.contains(myId);
    final showAllSeats = game.isSpectator;
    final canRequestCardView = game.isSpectator || isSelfExcluded;
    final isBidding = state.phase == 'bidding';
    final isKillSelect = state.phase == 'kill_select';
    final visiblePlayers = showAllSeats
        ? state.players
        : state.players.where((p) => p.position != 'self').toList();
    final activeTrick = state.phase == 'trick_end'
        ? state.lastTrickCards
        : state.currentTrick;
    final winnerId = state.phase == 'trick_end' ? state.lastTrickWinner : null;
    final selfPlay = showAllSeats
        ? null
        : activeTrick.cast<MightyTrickPlay?>().firstWhere(
            (play) => play?.playerId == myId,
            orElse: () => null,
          );

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final centerX = width / 2;
          // Sized from the board it has to fit in, not from constants tuned on
          // one phone. Reference is a 360×420 board (a 6.1" portrait); a bigger
          // device gets proportionally bigger seats and cards instead of the
          // same ones marooned in empty space.
          // 1.45 is a tablet-sized ceiling. A browser window clears it
          // instantly and then the whole ring stops growing, so the seats sat
          // small in the middle of a lot of empty board — most visible once
          // the hand fits on one line and hands its height back. Web gets
          // more headroom; the app keeps the number it shipped with.
          // 마이티 화면이 원래 360/400 을 기준으로 스케일했는데, 폭이 그
          // 근처인 폰에서는 scale 이 딱 1.0 에 걸려 좌우/상단에 여백이 크게
          // 남았다. 기준을 좀 낮춰서 실 화면에서 1.1~1.15 정도로 자라도록
          // 하고, 상한도 1.45 → 1.6 으로 올린다. FittedBox 안전망이 붙어
          // 있으니 좁아지는 방향은 자동으로 다시 줄어든다.
          final boardScale = math
              .min(width / 328.0, height / 372.0)
              .clamp(0.78, kIsWeb ? 1.95 : 1.6);
          // Two seat columns plus a gap have to fit across, and two rows have
          // to fit inside the ring — on a narrow or short board the seat gives
          // way rather than the seats sliding into each other.
          // Board drop is not known yet here and only shifts the ring down a
          // little, so the fit uses the undropped centre — a slightly
          // conservative estimate, which is the safe direction.
          final centerYForFit = isLandscape ? height * 0.42 : height * 0.47;
          final seatFit = math.min(
            (width - 20) / 2.42 / 116.0,
            (centerYForFit * 0.9) / 126.0,
          );
          final seatScale = math
              .min(boardScale, seatFit)
              .clamp(0.62, kIsWeb ? 1.95 : 1.6);
          // 6명이 링을 두르는 관전 화면은 좌석 여섯 개가 좌우로 나란히
          // 밀리는데, seatWidth 를 116 그대로 두면 코너 좌석이 화면 안쪽에
          // 뭉친다. seatWidth 는 이름/점수 컬럼 폭만 결정하고 사진 크기는
          // seatHeight 에서 나오므로, 폭만 줄이면 사진 크기는 유지된다.
          final sixSeatRing = game.isSpectator && state.players.length >= 6;
          final seatWidth = (sixSeatRing ? 96.0 : 116.0) * seatScale;
          // Tall enough for the enlarged avatar to render at full size — the
          // label is FittedBox'd, so a box that is too short shrinks the photo
          // and the nickname with it instead of growing them.
          final seatHeight = 126.0 * seatScale;
          final playedCardHeight = 72.0 * boardScale;
          final playedCardWidth = playedCardHeight * 0.7;
          // The played card is laid ON the seat rather than under it: the
          // avatar is twice the size it was, and stacking the card below would
          // push every seat outward until the board no longer fits.
          //
          // Centred on the photo, not on the seat box: the label is top-aligned
          // inside the box, so the photo's middle sits a role-label and half an
          // avatar below the top edge. Sharing a centre is what makes the card
          // read as "this seat played it" rather than as a card parked nearby.
          final seatMetrics = _mightySeatMetrics(seatWidth, seatHeight);
          final playedCardTopOffset =
              seatMetrics.photoCentre - playedCardHeight / 2;
          // 뷰어(관전자/플레이어) 상관없이 하나의 좌석 배치 코드를 쓴다 —
          // 예전엔 완전히 분리된 두 갈래(showAllSeats 브랜치)였는데 두 곳이
          // 서로 살짝씩 어긋나는 상수/함수 세트를 두고 있었다.
          //
          // 관전자는 자기가 앉지 않으니 상대 목록에 자신 필터를 걸지 않고
          // 전원(state.players)을, 플레이어는 자신을 제외한 목록을 그린다.
          final opponents = showAllSeats ? state.players : visiblePlayers;
          final opponentCount = opponents.length;
          final boardDrop = _mightySmallDeviceBoardDrop(
            width: width,
            playerCount: state.players.length,
            isLandscape: isLandscape,
          );
          // Dropped from 0.41: the ring's vertical radius is capped by how far
          // the top seat can sit above centre, and with the taller seats that
          // cap was what pushed the two side seats into each other. There is
          // empty board below them to give.
          // 6인 관전은 상·중·하 세 줄이 링을 두르므로 두 줄만 있는 4/5인
          // 배치보다 링 자체가 세로로 커야 한다. centerY 를 살짝 아래로
          // 내려서 maxRadiusY 도 함께 키우고, height 비율/상한도 위로 뽑는다.
          // 인원별 링 중심·반경. 관전자 5인 게임(opponent 5) 도 상·중·하
          // 3줄 링이라 6인만큼은 아니지만 세로로 좀 벌려 준다.
          final baseCenterYRatio = isLandscape ? 0.42 : 0.47;
          final centerYRatio = opponentCount >= 6
              ? (isLandscape ? 0.50 : 0.53)
              : opponentCount == 5 && showAllSeats
              ? (isLandscape ? 0.47 : 0.50)
              : baseCenterYRatio;
          final centerY = height * centerYRatio + boardDrop;
          final maxSeatRadiusY = math.max(0.0, centerY - seatHeight / 2 - 6);
          final radiusYRatio = opponentCount >= 6
              ? (isLandscape ? 0.42 : 0.45)
              : opponentCount == 5 && showAllSeats
              ? (isLandscape ? 0.38 : 0.40)
              : (isLandscape ? 0.35 : 0.36);
          final seatRadiusY = math.min(
            height * radiusYRatio,
            math.min(
              _mightySeatRadiusYCap(height, opponentCount),
              maxSeatRadiusY,
            ),
          );
          // How far the side seats have to sit off the horizontal for the two
          // on each side to clear each other: their vertical gap is
          // 2·R·sin(offset). On a tall board this stays at the 25° that looks
          // best; on a short one it opens up instead of letting them overlap.
          //
          // Computed before the horizontal radius now: the seats sit at an
          // angle, so how far out they land depends on it.
          final sideOffsetDeg = seatRadiusY <= 0
              ? 25.0
              : (math.asin(
                      (((seatHeight + 8) / (2 * seatRadiusY)).clamp(
                        0.42,
                        0.80,
                      )).toDouble(),
                    ) *
                    180 /
                    math.pi);
          // 옆자리는 정면(±90°)이 아니라 비스듬히 앉는다. 그 x 이동량은
          // R·|cos| 이므로, 반경을 마치 정면인 것처럼 제한하면 |cos| 만큼
          // 화면 좌우가 남는다 — 5인에서 |cos|≈0.82 라 30dp 넘게 놀았다.
          // 실제 이동량 기준으로 잡아 그 여백을 쓴다.
          final spreadCos = _mightyWidestSeatCos(opponentCount, sideOffsetDeg);
          final maxSeatRadiusX = math.max(
            0.0,
            (centerX - seatWidth / 2 - 8) / spreadCos,
          );
          final seatRadiusX = math.min(
            width * _mightySeatRadiusXFactor(opponentCount),
            math.min(
              _mightySeatRadiusXCap(width, opponentCount),
              maxSeatRadiusX,
            ),
          );
          final bottomMostOpponentCardTop = opponents.isEmpty
              ? centerY
              : List.generate(
                  opponents.length,
                  (i) =>
                      centerY +
                      seatRadiusY *
                          math.sin(
                            _mightyTopSeatAngleForIndex(
                              i,
                              opponents.length,
                              sideOffsetDeg: sideOffsetDeg,
                            ),
                          ) +
                      _mightySmallDeviceSideSeatDrop(
                        _mightyTopSeatAngleForIndex(
                          i,
                          opponents.length,
                          sideOffsetDeg: sideOffsetDeg,
                        ),
                        width: width,
                        playerCount: opponents.length,
                        isLandscape: isLandscape,
                      ) +
                      seatHeight / 2 +
                      2,
                ).reduce(math.max);
          final centerLowerBound = height * (isLandscape ? 0.60 : 0.64);
          final selfCardTop = math.min(
            height - 60,
            math.max(bottomMostOpponentCardTop + 40, centerLowerBound),
          );

          // 상대 자리를 잇는 타원. 맨 위 자리의 사진이 위 끝에 온다.
          final tableTop = math.max(
            0.0,
            centerY - seatRadiusY - seatHeight / 2 + seatMetrics.photoCentre,
          );
          final tableBottom = math.min(
            height - 2,
            centerY + (centerY - tableTop),
          );

          return Stack(
            clipBehavior: Clip.none,
            children: [
              if (seatRadiusX > 0 && tableBottom > tableTop)
                Positioned(
                  left: centerX - seatRadiusX,
                  width: seatRadiusX * 2,
                  top: tableTop,
                  height: tableBottom - tableTop,
                  child: const FeltTable(),
                ),
              Positioned.fill(
                child: Align(
                  alignment: Alignment(
                    0,
                    // 관전 인원별로 트릭/비딩/킬 표시를 링 상단쪽으로 올린다.
                    (showAllSeats && state.players.length >= 6)
                        ? (isLandscape ? -0.22 : -0.20)
                        : (showAllSeats && state.players.length == 5)
                        ? (isLandscape ? -0.12 : -0.10)
                        : (isBidding || isKillSelect
                              ? 0.10
                              : (isLandscape ? 0.36 : 0.46)),
                  ),
                  // 하단 비딩/킬 시트가 없는 관전자는 중앙에 진행 상황을
                  // 보여줘야 뭐가 벌어지는지 알 수 있다. 플레이어 모드는
                  // 시트에 이미 같은 정보가 있어서 중앙은 비운다.
                  child: isBidding
                      ? (showAllSeats
                            ? _buildBiddingCenterInfo(state)
                            : const SizedBox.shrink())
                      : isKillSelect
                      ? (showAllSeats
                            ? _buildKillCenterInfo(state)
                            : const SizedBox.shrink())
                      : Transform.translate(
                          offset: Offset(
                            0,
                            (showAllSeats && state.players.length >= 6)
                                ? boardDrop
                                : (isLandscape ? -18 : -26) + boardDrop,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: state.phase == 'trick_end'
                                ? _buildTrickEndArea(state)
                                : _buildTrickArea(state, game),
                          ),
                        ),
                ),
              ),
              // 좌석은 두 겹으로 그린다 — 사진 (photo) 을 모두 먼저 깔고
              // 위에 텍스트/스트립 (overlay) 를 얹는다. 두 좌석이 세로로
              // 조금 겹치는 배치(6인 관전)에서 아래 좌석의 사진이 위 좌석의
              // 텍스트를 가리는 문제를 막는다.
              for (final layer in const [SeatLayer.photo, SeatLayer.overlay])
                for (int i = 0; i < opponents.length; i++) ...[
                  () {
                    final p = opponents[i];
                    final angle = _mightyTopSeatAngleForIndex(
                      i,
                      opponents.length,
                      sideOffsetDeg: sideOffsetDeg,
                    );
                    final seatLift = _mightySeatVerticalLift(
                      angle,
                      isLandscape: isLandscape,
                    );
                    final seatLeft =
                        centerX + seatRadiusX * math.cos(angle) - seatWidth / 2;
                    final seatTop =
                        centerY +
                        seatRadiusY * math.sin(angle) -
                        seatHeight / 2 -
                        seatLift +
                        _mightySmallDeviceSideSeatDrop(
                          angle,
                          width: width,
                          playerCount: opponents.length,
                          isLandscape: isLandscape,
                        );
                    return Positioned(
                      left: seatLeft,
                      top: seatTop,
                      width: seatWidth,
                      height: seatHeight,
                      child: _buildTableSeatCard(
                        state,
                        game,
                        p,
                        canRequestCardView: canRequestCardView,
                        highlighted:
                            _viewingPlayerId == p.id &&
                            game.approvedCardViews.contains(p.id) &&
                            p.canViewCards,
                        layer: layer,
                      ),
                    );
                  }(),
                ],
              if (!isBidding)
                for (int i = 0; i < opponents.length; i++) ...[
                  () {
                    final p = opponents[i];
                    final angle = _mightyTopSeatAngleForIndex(
                      i,
                      opponents.length,
                      sideOffsetDeg: sideOffsetDeg,
                    );
                    final seatLift = _mightySeatVerticalLift(
                      angle,
                      isLandscape: isLandscape,
                    );
                    final seatLeft =
                        centerX + seatRadiusX * math.cos(angle) - seatWidth / 2;
                    final seatTop =
                        centerY +
                        seatRadiusY * math.sin(angle) -
                        seatHeight / 2 -
                        seatLift +
                        _mightySmallDeviceSideSeatDrop(
                          angle,
                          width: width,
                          playerCount: opponents.length,
                          isLandscape: isLandscape,
                        );
                    final trickPlay = activeTrick
                        .cast<MightyTrickPlay?>()
                        .firstWhere(
                          (play) => play?.playerId == p.id,
                          orElse: () => null,
                        );
                    if (trickPlay == null) return const SizedBox.shrink();
                    return Positioned(
                      left: seatLeft + (seatWidth - playedCardWidth) / 2,
                      top: seatTop + playedCardTopOffset,
                      child: _buildTablePlayedCard(
                        state,
                        trickPlay,
                        width: playedCardWidth,
                        height: playedCardHeight,
                        isWinner:
                            winnerId != null && trickPlay.playerId == winnerId,
                      ),
                    );
                  }(),
                ],
              if (!isBidding && selfPlay != null)
                Positioned(
                  left: centerX - playedCardWidth / 2,
                  top: selfCardTop,
                  child: _buildTablePlayedCard(
                    state,
                    selfPlay,
                    width: playedCardWidth,
                    height: playedCardHeight,
                    isWinner: winnerId != null && selfPlay.playerId == winnerId,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Everything in the hand panel that is not the card rows: the name/status
  /// line, the action buttons and the panel's own padding. Measured against
  /// the old flat 230 reserve at phone scale (two rows of 72.8 + 4 gap + 8
  /// wrapper padding = 154), so narrow screens keep the number they had.
  static const double _handChromeHeight = 76.0;

  /// A Mighty hand is ten cards. The reserve is computed for TEN, never for
  /// however many are left, so it does not move while a round is played out.
  ///
  /// That stability is the whole point — the board must not bob up and down
  /// as cards leave the hand, which is why this was a hard-coded constant to
  /// begin with. It just has to be the RIGHT constant: fixed 230 was tuned on
  /// a phone, and a browser's hand is either much shorter (one row) or taller
  /// (two rows at web scale) than that.
  static const int _mightyDealSize = 10;

  double _handReserveFor(
    double boxWidth,
    int cardCount, {
    int playerCount = 4,
  }) {
    // Kitty exchange briefly holds 13. Take the larger so the panel can never
    // run under the board; within a phase the number is still constant.
    final count = math.max(cardCount, _mightyDealSize);
    if (count <= 0) return 230.0;
    final geom = _mightyHandGeometry(boxWidth, count, playerCount: playerCount);
    final rowsHeight =
        geom.rows * geom.cardHeight + (geom.rows - 1) * 4.0 + 8.0;
    return rowsHeight + _handChromeHeight;
  }

  Widget _buildActiveBoardStage(MightyGameStateData state, GameService game) {
    final showBottomOverlay = state.phase != 'game_end';
    final bottomOverlay = showBottomOverlay
        ? _buildHandArea(state, game)
        : const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final bottomInset = !showBottomOverlay
            ? 0.0
            : game.isSpectator
            ? 110.0
            : _handReserveFor(
                constraints.maxWidth,
                state.myCards.length,
                playerCount: state.players.length,
              );
        return Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.only(bottom: bottomInset),
                child: _buildTableBoard(state, game),
              ),
            ),
            // NOTE: the kitty-exchange panel is rendered at the top of the body
            // Stack (above the contract bar) so it can overlap it on small screens.
            if (showBottomOverlay)
              Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(width: double.infinity, child: bottomOverlay),
              ),
          ],
        );
      },
    );
  }

  /// 좌석 카드는 두 번 그린다 — [SeatLayer.photo] 로 사진/뱃지/테두리만
  /// 그린 다음, [SeatLayer.overlay] 로 이름·점수·먹은패 스트립을 위에 얹는다.
  /// 이렇게 해야 6인 관전처럼 좌석이 세로로 조금 겹치는 배치에서 아래
  /// 좌석의 사진이 위 좌석의 이름/점수/스트립을 가리지 않는다. [SeatLayer]
  /// 를 안 넘기면 예전처럼 한 번에 전부 그린다.
  Widget _buildTableSeatCard(
    MightyGameStateData state,
    GameService game,
    MightyPlayer player, {
    required bool canRequestCardView,
    bool highlighted = false,
    SeatLayer? layer,
  }) {
    final photoOn = layer == null || layer == SeatLayer.photo;
    final overlayOn = layer == null || layer == SeatLayer.overlay;
    // 오버레이 패스에서 사진을 hide 할 때 SizedBox 로 자리는 유지해서
    // FittedBox 의 스케일 계산이 두 패스에서 동일하도록 만든다.
    final holdOnly = layer != null;
    final isCurrentTurn = player.id == state.currentPlayer;
    final isDeclarer = player.id == state.declarer;
    final isPartner = state.friendRevealed && player.id == state.partner;
    final isExcluded = state.excludedPlayers.contains(player.id);
    final isGovt =
        player.id == state.declarer ||
        (state.friendRevealed && player.id == state.partner);
    final hasPointCards = !isGovt && player.pointCards.isNotEmpty;
    final isPending =
        canRequestCardView && game.pendingCardViewRequests.contains(player.id);
    final isApproved =
        canRequestCardView &&
        game.approvedCardViews.contains(player.id) &&
        player.canViewCards;

    Widget? roleLabel;
    if (isExcluded) {
      roleLabel = _rolePill(L10n.of(context).mtKillExcluded, Cartoon.red);
    } else if (isDeclarer && isPartner) {
      // 초구 프렌즈: the declarer won the first trick, so they are BOTH the
      // 주공 and the 프렌드 — surface both roles at once.
      roleLabel = _rolePill(
        '${L10n.of(context).mtDeclarer}·${L10n.of(context).mtFriend}',
        Cartoon.orange,
      );
    } else if (isDeclarer) {
      roleLabel = _rolePill(L10n.of(context).mtDeclarer, Cartoon.orange);
    } else if (isPartner) {
      roleLabel = _rolePill(L10n.of(context).mtFriend, Cartoon.green);
    } else if (state.phase == 'bidding' && player.bid != null) {
      roleLabel = _bidScoreboardBadge(player.bid);
    } else if (state.phase == 'bidding' &&
        player.bid == null &&
        player.reservedPass) {
      roleLabel = Text(
        L10n.of(context).mtReservePassed,
        style: Cartoon.text(
          size: TypeScale.caption,
          color: Cartoon.ink.withValues(alpha: 0.4),
        ),
      );
    }

    // 두 패스로 그릴 때 photo 패스는 탭을 받지 않는다 — 겹친 두 위젯이
    // 모두 탭을 받으면 이벤트가 어느 쪽에 갈지 모호해진다. overlay 패스가
    // 실제 히트 대상.
    final gestureOn = !holdOnly || layer == SeatLayer.overlay;
    Widget content = Opacity(
      opacity: isExcluded ? 0.45 : 1.0,
      child: GestureDetector(
        // The tap is overloaded (card view for spectators, point cards, then
        // profile), so for a spectator it never reaches the profile. Long-press
        // goes straight there, as in the SK and LL seats.
        onLongPress: gestureOn
            ? () => _showPlayerProfileDialog(
                player.name,
                game,
                isBot: player.id.startsWith('bot_'),
              )
            : null,
        onTap: gestureOn
            ? () => _handleTableSeatTap(
                state,
                game,
                player,
                canRequestCardView: canRequestCardView,
                hasPointCards: hasPointCards,
                isApproved: isApproved,
                isPending: isPending,
              )
            : null,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact =
                constraints.maxHeight <= 70 || constraints.maxWidth <= 96;
            // 좌석은 116dp를 기준으로 boardScale에 따라 자란다 — 그 비율을
            // 그대로 라벨/점수에도 얹어야 큰 화면에서도 이름·점수가 여백만
            // 더 남기고 그대로인 모양이 되지 않는다. FittedBox가 위에서
            // 감싸주므로 좁아지는 쪽은 자동으로 다시 줄어든다.
            final seatScale = (constraints.maxWidth / 116.0).clamp(0.9, 1.5);
            final horizontalPadding = compact ? 5.0 : 7.0;
            final timeoutHeight = (compact ? 12.5 : 14.0) * seatScale;
            final roleLabelHeight = (compact ? 18.0 : 20.0) * seatScale;
            final offlineIconSize = (compact ? 12.0 : 13.0) * seatScale;
            final nameFontSize =
                (compact ? TypeScale.body : TypeScale.bodyLarge) * seatScale;
            final scoreFontSize =
                (compact ? TypeScale.title : TypeScale.headline) * seatScale;
            final metaFontSize =
                (compact ? TypeScale.micro : TypeScale.caption) * seatScale;
            final spacing = compact ? 1.0 : 2.0;
            // Same source as the board's card placement — see
            // _mightySeatMetrics.
            final avatarDiameter = _mightySeatMetrics(
              constraints.maxWidth,
              constraints.maxHeight,
            ).avatar;
            // Hugs the photo instead of taking a fixed 70% of the seat box —
            // the leftover width was empty tint either side of the avatar.
            final contentWidth = math.max(
              avatarDiameter + 6,
              math.min(
                (constraints.maxWidth - horizontalPadding * 2) * 0.7,
                avatarDiameter + 22,
              ),
            );
            return SeatBubbleAnchor(
              // 말풍선은 좌석 Stack 안이 아니라 오버레이에 그린다 —
              // 안쪽에 두면 나중에 그려지는 좌석·카드가 그대로 덮는다.
              text: _seatChat.textFor(player.name),
              styleKey: _seatChat.styleFor(player.name),
              suppressed: _chatOpen,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    // 프로필 박스의 외곽 패딩은 0 — 좌석 컨테이너가 아니라
                    // 아바타 자체가 좌석의 가장자리다. 이름·점수는 아래로 흐른다.
                    padding: EdgeInsets.zero,
                    decoration: const BoxDecoration(),
                    // Top-aligned, not centred: the board places the played card
                    // from the seat's top edge, so a label that floats vertically
                    // puts the card slightly off the photo.
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.topCenter,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: contentWidth,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    height: roleLabelHeight,
                                    child: Center(
                                      // 탈락 알약은 사진 층에 둔다. 위 좌석의 먹은 패
                                      // 줄이 이 자리까지 내려오는데, 같은 오버레이
                                      // 층이면 알약이 그 줄을 가렸다.
                                      child: (isExcluded ? photoOn : overlayOn)
                                          ? roleLabel
                                          : null,
                                    ),
                                  ),
                                  // 프로필 사진에 뱃지(관전 눈 / 먹은 패 수)를 바로
                                  // 붙인다. 예전엔 좌석 컨테이너의 -4,-4 모서리에
                                  // 걸어놨는데, 그렇게 되면 이름/점수 위쪽 여백에
                                  // 뱃지가 붕 뜬 것처럼 보였다.
                                  // 잠수 교체는 사진 오른쪽 **아래**다. 위쪽 두 모서리는 카드보기
                                  // 배지와 먹은 패 수가 이미 쓰고 있고, 겹치면 어느 쪽을 누른
                                  // 건지 알 수 없다 — 한쪽은 되돌릴 수 없는 동작이다.
                                  AfkKickBadge(
                                    game: game,
                                    nickname: player.name,
                                    avatarSize: avatarDiameter,
                                    corner: Alignment.bottomRight,
                                    child: Padding(
                                      padding: EdgeInsets.only(bottom: spacing),
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        alignment: Alignment.center,
                                        children: [
                                          Opacity(
                                            opacity: photoOn ? 1.0 : 0.0,
                                            child: ProfileAvatar(
                                              photoUrl: game.resolvePhotoUrl(
                                                player.photoUrl,
                                              ),
                                              size: avatarDiameter,
                                              borderRadius: avatarDiameter / 2,
                                              blocked: game.blockedUsers
                                                  .contains(player.name),
                                              // 테두리를 아바타에 직접 넘겨서 사진의
                                              // 라운드 코너와 정확히 같은 곡률로 감싼다
                                              // — 바깥 Container 로 감쌌더니 shape.circle
                                              // 이 되어 사진 모서리에서 살짝 어긋났다.
                                              border: Border.all(
                                                color: isDeclarer
                                                    ? Cartoon.orange
                                                    : isPartner
                                                    ? Cartoon.green
                                                    : highlighted
                                                    ? Cartoon.blue
                                                    : isCurrentTurn
                                                    ? scenicGold
                                                    : scenicHudInk,
                                                width:
                                                    (isDeclarer ||
                                                        isPartner ||
                                                        highlighted ||
                                                        isCurrentTurn)
                                                    ? 3.5
                                                    : 2.0,
                                              ),
                                              fallback: player.isBot
                                                  ? BotAvatar(
                                                      size: avatarDiameter,
                                                      name: player.name,
                                                    )
                                                  : DefaultAvatar(
                                                      size: avatarDiameter,
                                                    ),
                                            ),
                                          ),
                                          if (canRequestCardView && photoOn)
                                            Positioned(
                                              right: -4,
                                              top: -4,
                                              child: Container(
                                                padding: const EdgeInsets.all(
                                                  2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Cartoon.cream,
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Cartoon.ink,
                                                    width: 1.6,
                                                  ),
                                                ),
                                                child: Icon(
                                                  isPending
                                                      ? Icons.schedule
                                                      : isApproved
                                                      ? Icons.visibility
                                                      : Icons
                                                            .visibility_outlined,
                                                  size: 12,
                                                  color: isPending
                                                      ? Cartoon.orangeDeep
                                                      : isApproved
                                                      ? Cartoon.blue
                                                      : Cartoon.ink.withValues(
                                                          alpha: 0.55,
                                                        ),
                                                ),
                                              ),
                                            ),
                                          if (hasPointCards &&
                                              player.pointCount > 0 &&
                                              photoOn)
                                            Positioned(
                                              left: -6,
                                              top: -6,
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: gamePillDecoration(
                                                  radius: 11,
                                                  color: Cartoon.cream,
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    const Icon(
                                                      Icons.style,
                                                      size: 11,
                                                      color: Cartoon.red,
                                                    ),
                                                    const SizedBox(width: 2),
                                                    Text(
                                                      '${player.pointCount}',
                                                      style: Cartoon.text(
                                                        size: TypeScale.caption,
                                                        color: Cartoon.red,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Opacity(
                                    opacity: overlayOn ? 1.0 : 0.0,
                                    // 지금 차례면 이름에 노란 알약 — 티츄 판과 같은 표시.
                                    child: ScenicNamePill(
                                      isTurn: isCurrentTurn,
                                      horizontal: compact ? 5 : 7,
                                      vertical: 1,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (!player.connected)
                                            Padding(
                                              padding: EdgeInsets.only(
                                                right: compact ? 2 : 3,
                                              ),
                                              child: Icon(
                                                Icons.wifi_off,
                                                size: offlineIconSize,
                                                color: Cartoon.red,
                                              ),
                                            ),
                                          Flexible(
                                            child: Text(
                                              player.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.center,
                                              style: Cartoon.userText(
                                                size: nameFontSize,
                                                color: player.connected
                                                    ? ScenicNamePill.ink(
                                                        isCurrentTurn,
                                                      )
                                                    : scenicTeamThem,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: spacing),
                                  Opacity(
                                    opacity: overlayOn ? 1.0 : 0.0,
                                    child: Text(
                                      '${state.scores[player.id] ?? 0}',
                                      style: Cartoon.text(
                                        size: scoreFontSize,
                                        color: scenicHudInk,
                                      ).copyWith(shadows: scenicTextShadows),
                                    ),
                                  ),
                                  // Only when there is a count: the always-
                                  // reserved row pushed the label over the seat
                                  // box, and the FittedBox paid for it by
                                  // scaling the avatar down.
                                  if (player.timeoutCount > 0) ...[
                                    SizedBox(height: spacing),
                                    Opacity(
                                      opacity: overlayOn ? 1.0 : 0.0,
                                      child: SizedBox(
                                        height: timeoutHeight,
                                        child: Text(
                                          '⏱ ${player.timeoutCount}/3',
                                          style: Cartoon.text(
                                            size: metaFontSize,
                                            color: Cartoon.orangeDeep,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (hasPointCards && overlayOn)
                            Positioned(
                              left: 0,
                              right: 0,
                              // 프로필 박스 바로 밑에 붙인다. -26 은 카드 아래로
                              // 한 줄 띄운 느낌이라 좌석과 따로 노는 것처럼 보였다.
                              bottom: -17,
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  // 먹은 패를 눌러도 배지를 누른 것과 같은 팝업이
                                  // 뜬다. 카드-보기 요청 모드일 때 좌석 탭은 그쪽에
                                  // 쓰이므로, 이 줄만은 항상 목록을 연다.
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _showPointCardsDialog(player),
                                    child: _buildSeatPointCards(player),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    // photo 패스에서는 자기 자신은 아무 탭도 받지 않고 아래 좌석에도
    // 전달하지 않는다 — overlay 패스가 히트 대상이다.
    if (layer == SeatLayer.photo) {
      return IgnorePointer(child: content);
    }
    return content;
  }

  /// 좌석 위 역할 표시(주공·프렌드·제외): 색 알약 + 진한 테두리 + 흰 글자.
  Widget _rolePill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: gamePillDecoration(radius: 10, color: color),
      child: Text(
        text,
        style: Cartoon.text(size: TypeScale.caption, color: Colors.white),
      ),
    );
  }

  void _handleTableSeatTap(
    MightyGameStateData state,
    GameService game,
    MightyPlayer player, {
    required bool canRequestCardView,
    required bool hasPointCards,
    required bool isApproved,
    required bool isPending,
  }) {
    if (canRequestCardView) {
      if (isApproved) {
        setState(() {
          _viewingPlayerId = _viewingPlayerId == player.id ? null : player.id;
        });
      } else if (!isPending) {
        _cardViewRequestTimer?.cancel();
        game.requestCardView(player.id);
        setState(() => _viewingPlayerId = player.id);
        _cardViewRequestTimer = Timer(const Duration(seconds: 5), () {
          if (!mounted) return;
          game.expireCardViewRequest(player.id);
        });
      }
      return;
    }

    if (hasPointCards &&
        (state.phase == 'playing' ||
            state.phase == 'trick_end' ||
            state.phase == 'round_end')) {
      _showPointCardsDialog(player);
      return;
    }

    _showPlayerProfileDialog(
      player.name,
      game,
      isBot: player.id.startsWith('bot_'),
    );
  }

  Widget _buildTablePlayedCard(
    MightyGameStateData state,
    MightyTrickPlay trickPlay, {
    required double width,
    required double height,
    required bool isWinner,
  }) {
    final special =
        trickPlay.cardId == state.mightyCard ||
        trickPlay.cardId == 'mighty_joker' ||
        (state.jokerCallActive && trickPlay.cardId == state.jokerCallCard);
    return CartoonEntrance(
      key: ValueKey(
        'pc-${state.round}-${trickPlay.playerId}-${trickPlay.cardId}',
      ),
      from: Offset(0, special ? -36 : -16),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PlayingCard(
            cardId: _displayCardId(trickPlay.cardId),
            width: width,
            height: height,
            isInteractive: false,
            borderColor: isWinner
                ? Cartoon.orange
                : (state.trumpSuit != null &&
                      state.trumpSuit != 'no_trump' &&
                      _getCardSuit(trickPlay.cardId) == state.trumpSuit)
                ? PlayingCard.suitColors[_getCardSuit(trickPlay.cardId)]
                : null,
            tintColor:
                (state.trumpSuit != null &&
                    state.trumpSuit != 'no_trump' &&
                    _getCardSuit(trickPlay.cardId) == state.trumpSuit)
                ? _trumpCardTint
                : null,
            badgeIcon: trickPlay.cardId == state.mightyCard
                ? Icons.star
                : (state.jokerCallActive &&
                      trickPlay.cardId == state.jokerCallCard)
                ? Icons.gps_fixed
                : null,
            badgeColor: trickPlay.cardId == state.mightyCard
                ? const Color(0xFFFFB300)
                : (state.jokerCallActive &&
                      trickPlay.cardId == state.jokerCallCard)
                ? Cartoon.onSurface(const Color(0xFFE53935))
                : null,
          ),
          // 이긴 카드: 주황 테두리 + 왼쪽 위 트로피 뱃지. (오른쪽 위는 마이티·
          // 조커콜 뱃지 자리라 겹치지 않게 반대쪽에 둔다.)
          if (isWinner)
            Positioned(
              left: -4,
              top: -4,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Cartoon.orange,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF3B2A20),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.emoji_events_rounded,
                  size: 11,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// [sideOffsetDeg] widens the two seats on each side away from the
  /// horizontal axis. The vertical gap between them is 2·R·sin(offset), so on a
  /// short board the caller passes a bigger angle rather than letting the seats
  /// grow into each other.
  /// Where the photo's centre sits inside a seat box, measured from its top.
  ///
  /// The board positions the played card from this, and the seat itself sizes
  /// its avatar from it — one function so the two cannot drift apart, which is
  /// exactly what made the card land slightly off the photo.
  /// 좌석 중 좌우로 가장 멀리 나가는 자리의 |cos|.
  ///
  /// 링 반경을 화면 폭으로 제한할 때 쓴다. 좌석이 정면에 앉지 않으면 x 이동량은
  /// R 보다 작아서, 이걸 안 나누면 그만큼 좌우 여백이 그냥 남는다.
  double _mightyWidestSeatCos(int count, double sideOffsetDeg) {
    final angles = <double>[
      for (int i = 0; i < count; i++)
        _mightyTopSeatAngleForIndex(i, count, sideOffsetDeg: sideOffsetDeg),
    ];
    var widest = 0.0;
    for (final a in angles) {
      final c = math.cos(a).abs();
      if (c > widest) widest = c;
    }
    // 전부 세로에 가까우면 0 에 가까워져 반경이 발산한다 — 하한을 둔다.
    return widest.clamp(0.35, 1.0).toDouble();
  }

  /// 좌석 안의 사진 반경 + 사진 중심의 실제 렌더 y (좌석 top 기준).
  ///
  /// _buildTableSeatCard 의 Column 은 [roleLabel · 사진 · 이름 · 점수 · (타임아웃)]
  /// 이고 이 전체를 FittedBox(scaleDown) 이 seatHeight 안에 맞춰 축소한다.
  /// 낸 카드는 좌석 밖 별도 Positioned 로 그리므로 위치가 실제 사진 중심과
  /// 일치하려면 FittedBox 의 축소 비율을 반영해 계산해야 한다.
  static ({double avatar, double photoCentre}) _mightySeatMetrics(
    double seatWidth,
    double seatHeight,
  ) {
    final compact = seatHeight <= 70 || seatWidth <= 96;
    final seatScale = (seatWidth / 116.0).clamp(0.9, 1.5);
    // 아래 값들은 _buildTableSeatCard 의 것과 동일해야 한다 — 어긋나면 카드
    // 위치도 어긋난다.
    final roleLabelHeight = (compact ? 18.0 : 20.0) * seatScale;
    final spacing = compact ? 1.0 : 2.0;
    final nameFontSize =
        (compact ? TypeScale.body : TypeScale.bodyLarge) * seatScale;
    final scoreFontSize =
        (compact ? TypeScale.title : TypeScale.headline) * seatScale;
    // Web 는 폭도 함께 고려해 사진이 좌석 폭을 넘지 않게 한다.
    final avatar = kIsWeb
        ? math
              .min(seatHeight * 0.72, seatWidth * 0.74)
              .clamp(52.0, 180.0)
              .toDouble()
        : (seatHeight * 0.72).clamp(52.0, 124.0).toDouble();
    // Column 의 자연 높이 (타임아웃 행은 유동이라 여기선 뺀다 — 있어도 몇 dp
    // 차이라 카드 위치가 눈에 띌 정도로 어긋나지 않는다).
    final intrinsicHeight =
        roleLabelHeight +
        avatar +
        spacing +
        nameFontSize * 1.35 +
        spacing +
        scoreFontSize * 1.35;
    final fittedScale = intrinsicHeight <= seatHeight
        ? 1.0
        : seatHeight / intrinsicHeight;
    final unscaledPhotoCentre = roleLabelHeight + avatar / 2;
    return (avatar: avatar, photoCentre: unscaledPhotoCentre * fittedScale);
  }

  double _mightyTopSeatAngleForIndex(
    int index,
    int playerCount, {
    double? sideOffsetDeg,
  }) {
    if (playerCount <= 1) return math.pi * 1.5;
    if (playerCount == 5 && sideOffsetDeg != null) {
      final o = sideOffsetDeg;
      final angles = [180 - o, 180 + o, 270.0, 360 - o, 360 + o];
      return angles[index] * math.pi / 180;
    }
    final customAngles = _mightyCustomSeatAnglesDeg(playerCount);
    if (customAngles != null) {
      return customAngles[index] * math.pi / 180;
    }
    final startDeg = _mightySeatArcStartDeg(playerCount);
    final endDeg = _mightySeatArcEndDeg(playerCount);
    final progress = index / (playerCount - 1);
    final angleDeg = startDeg + (endDeg - startDeg) * progress;
    return angleDeg * math.pi / 180;
  }

  /// 링에 seat 개수를 나열할 때 쓰는 고정 각도표.
  ///
  /// case 6 은 원래 관전용(_mightyCustomSpectatorSeatAnglesDeg)에만 있었지만,
  /// 관전/플레이어 레이아웃을 하나로 합치면서 여기로 옮겼다 — 6인은 spectator
  /// 만 볼 수 있고(플레이어는 최대 5명의 상대), 각도 자체는 뷰어와 무관하다.
  List<double>? _mightyCustomSeatAnglesDeg(int count) {
    switch (count) {
      case 4:
        return const [172, 238, 302, 368];
      case 5:
        // top(270) + two vertical columns. Lower seats mirror the upper ones
        // across the horizontal axis so each side shares the same X: left
        // column at 207.5/152.5 (cos ≈ -0.887), right at 332.5/387.5
        // (cos ≈ +0.887). Order: lower-left, upper-left, top, upper-right,
        // lower-right.
        // Spread wider than the old ±17.5°: the vertical gap between the two
        // seats on a side is 2·R·sin(offset), and with the taller seat boxes
        // ±17.5° left them ~4dp short of clearing each other.
        return const [145.0, 215.0, 270.0, 325.0, 395.0];
      case 6:
        // Pushed away from the horizontal (was 142/188/236 a side): three seats
        // per side have to share the ring's vertical span, and the enlarged
        // seat boxes no longer fit in the old spacing. Spreading them costs
        // nothing — the seats keep their size, they just sit further apart.
        return const [135, 185, 238, 302, 355, 405];
      default:
        return null;
    }
  }

  double _mightySeatRadiusXFactor(int count) {
    // 6석(관전 전용)은 좌석 여섯 개가 링을 빙 두르는 형태라 더 벌려야
    // 옆으로 밀착돼 보이지 않는다.
    if (count >= 6) return 0.50;
    if (count == 5) return 0.44;
    if (count == 4) return 0.43;
    if (count == 3) return 0.40;
    return 0.38;
  }

  /// 링의 수평 반경 상한. 원래 spectator/player 별로 (228/236, 182/188) 이던
  /// 두 세트가 있었는데 실질 차이가 8dp 뿐이었고 뷰어 종류로 갈릴 이유가
  /// 없어서 큰 값(플레이어) 하나로 통일했다.
  double _mightySeatRadiusXCap(double width, int count) {
    final base = count >= 5 ? 236.0 : 188.0;
    if (width >= 1200) return base + 130;
    if (width >= 900) return base + 90;
    if (width >= 700) return base + 45;
    return base;
  }

  /// 링의 수직 반경 상한. 좌석 박스가 커지면서 두 링(양쪽 3인 이상)이 겹치지
  /// 않도록 넉넉히 잡는다. 6석은 위/아래 각각 두 좌석이 함께 얹혀서
  /// 링 자체가 더 커야 여유가 생기므로 상한을 조금 더 올린다.
  double _mightySeatRadiusYCap(double height, int count) {
    // 6인은 상·중·하 세 줄 스택이라 4/5인보다 링을 더 크게 잡아야 겹치지
    // 않는다.
    final base = count >= 6 ? 360.0 : 270.0;
    if (height >= 1100) return base + 90;
    if (height >= 850) return base + 50;
    if (height >= 700) return base + 24;
    return base;
  }

  /// 각도별로 좌석을 살짝 위로 올리는 값. 코너·아래쪽에 있는 좌석이
  /// 링 반경만 따라가면 시각적으로 모여 보이는 걸 상쇄한다.
  double _mightySeatVerticalLift(double angle, {required bool isLandscape}) {
    final cornerWeight = math.pow(math.cos(angle).abs(), 1.15).toDouble();
    final lowerCornerWeight = math.max(0.0, math.sin(angle));
    return cornerWeight * (isLandscape ? 24.0 : 30.0) +
        lowerCornerWeight * (isLandscape ? 10.0 : 14.0);
  }

  double _mightySmallDeviceSideSeatDrop(
    double angle, {
    required double width,
    required int playerCount,
    required bool isLandscape,
  }) {
    if (isLandscape || playerCount != 4 || width > 430) return 0.0;
    final horizontalWeight = (1 - (math.sin(angle).abs() / 0.45)).clamp(
      0.0,
      1.0,
    );
    return 10.0 * horizontalWeight;
  }

  double _mightySmallDeviceBoardDrop({
    required double width,
    required int playerCount,
    required bool isLandscape,
  }) {
    if (isLandscape || width > 430) return 0.0;
    // 5인 게임(상대 4명)은 좌석 각도가 모두 상반원에 몰려 있어서 링 중심을
    // 0.47·h 로 잡으면 상단에 뭉쳐 보인다. 링을 아래로 살짝 끌어내려
    // 남던 공간을 좌석이 채우되, 너무 내리면 이번엔 위쪽 여백이 커지므로
    // 35dp 언저리가 균형이 맞았다.
    if (playerCount == 5) return 35.0;
    return 0.0;
  }

  double _mightySeatArcStartDeg(int count) {
    if (count >= 5) return 145.0;
    if (count == 4) return 198.0;
    if (count == 3) return 210.0;
    return 225.0;
  }

  double _mightySeatArcEndDeg(int count) {
    if (count >= 5) return 395.0;
    if (count == 4) return 342.0;
    if (count == 3) return 330.0;
    return 315.0;
  }

  // Compact strip of ONE player's captured point cards, shown under their seat
  // profile (replaces the old clustered opposition bar). Constrained width so a
  // large capture wraps to a second row instead of overflowing the seat.
  Widget _buildSeatPointCards(MightyPlayer player) {
    final cards = player.pointCards;
    if (cards.isEmpty) return const SizedBox.shrink();
    const maxShown = 5;
    final shown = cards.take(maxShown).toList();
    final extra = cards.length - shown.length;
    // Single row (capped at 5 cards + "+N") so a big capture doesn't make the
    // strip tall and shrink the seat profile via the FittedBox scale-down.
    final items = <Widget>[
      for (final cardId in shown)
        PlayingCard(
          cardId: _displayCardId(cardId),
          width: 19,
          height: 27,
          isInteractive: false,
        ),
      if (extra > 0)
        Container(
          width: 18,
          height: 27,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Cartoon.ink,
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            '+$extra',
            style: Cartoon.text(
              size: TypeScale.caption,
              color: Cartoon.surface(Colors.white),
            ),
          ),
        ),
    ];
    // 카드를 키우되 살짝(약 4) 겹쳐 전체 폭은 예전과 비슷하게 — 겹쳐도 왼쪽 위
    // 숫자·무늬는 보인다. 겹치는 쪽이 뒤에 오는 카드가 위에 그려진다.
    const w = 19.0;
    const step = 15.0;
    const chipW = 18.0;
    final cardsWidth = w + step * (shown.length - 1);
    final totalWidth = extra > 0 ? cardsWidth + 2 + chipW : cardsWidth;
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: SizedBox(
        width: totalWidth,
        height: 27,
        child: Stack(
          children: [
            for (var i = 0; i < items.length; i++)
              Positioned(
                left: i < shown.length ? step * i : cardsWidth + 2,
                top: 0,
                child: items[i],
              ),
          ],
        ),
      ),
    );
  }

  // My own captured point cards — the table seat for `position == 'self'` is
  // omitted, so this is the only place my score cards appear. Shown as a
  // compact tappable chip on the prev-trick button line: point count + up to
  // 5 mini cards + "+N", mirroring the other players' seat display. Tapping
  // opens the same full point-card popup.
  // My own role chip — only for 주공 / 프렌드 (opposition intentionally shown
  // as nothing). Friend is surfaced as soon as it's knowable to me (I hold the
  // named card) even before the public reveal. Returns null when I have no such
  // role to show.
  Widget? _buildMyRoleBadge(MightyGameStateData state, GameService game) {
    if (game.isSpectator) return null;
    final myId = game.playerId;
    if (myId.isEmpty || state.declarer == null) return null;

    final String label;
    final Color color;
    if (myId == state.declarer) {
      label = L10n.of(context).mtDeclarer;
      color = Cartoon.orange;
    } else {
      final fc = state.friendCard;
      final iHoldFriendCard =
          fc != null &&
          fc != 'no_friend' &&
          fc != 'first_trick' &&
          state.myCards.contains(fc);
      final amFriend =
          fc != null &&
          ((state.friendRevealed && myId == state.partner) || iHoldFriendCard);
      if (!amFriend) return null;
      label = L10n.of(context).mtFriend;
      color = Cartoon.green;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: gamePillDecoration(radius: 12, color: color),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.person_rounded, size: 14, color: Colors.white),
          const SizedBox(width: 3),
          Text(
            label,
            style: Cartoon.text(size: TypeScale.body, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildMyPointCardStrip(MightyGameStateData state) {
    final me = state.players.cast<MightyPlayer?>().firstWhere(
      (p) => p?.position == 'self',
      orElse: () => null,
    );
    final cards = me?.pointCards ?? const <String>[];
    if (cards.isEmpty || me == null) return const SizedBox.shrink();
    const maxShown = 5;
    final shown = cards.take(maxShown).toList();
    final extra = cards.length - shown.length;
    final cardItems = <Widget>[
      for (final cardId in shown)
        PlayingCard(
          cardId: _displayCardId(cardId),
          width: 16,
          height: 22,
          isInteractive: false,
        ),
      if (extra > 0)
        Container(
          width: 18,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Cartoon.ink,
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            '+$extra',
            style: Cartoon.text(
              size: TypeScale.caption,
              color: Cartoon.surface(Colors.white),
            ),
          ),
        ),
    ];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showPointCardsDialog(me),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: gamePillDecoration(radius: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.workspace_premium_rounded,
              size: 16,
              color: Cartoon.orangeDeep,
            ),
            const SizedBox(width: 3),
            Text('${me.pointCount}', style: Cartoon.text(size: TypeScale.body)),
            const SizedBox(width: 6),
            for (var i = 0; i < cardItems.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              cardItems[i],
            ],
          ],
        ),
      ),
    );
  }

  void _showPointCardsDialog(MightyPlayer p) {
    showDialog(
      context: context,
      builder: (ctx) {
        final cards = p.pointCards;
        return Dialog(
          backgroundColor: Cartoon.paper,
          surfaceTintColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 40,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
            side: BorderSide(color: Cartoon.ink, width: 2.5),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 제목 줄: 누구 것인지 + 몇 장인지. 장수는 배지와 같은 모양으로
                // 두어 좌석에서 누른 그 표시와 같은 것임이 바로 보이게 한다.
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cartoon.userText(size: TypeScale.title),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: gamePillDecoration(
                        radius: 12,
                        color: Cartoon.cream,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.style, size: 13, color: Cartoon.red),
                          const SizedBox(width: 3),
                          Text(
                            '${p.pointCount}',
                            style: Cartoon.text(
                              size: TypeScale.body,
                              color: Cartoon.red,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (cards.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Center(
                      child: Text(
                        L10n.of(context).mtNoPointCards,
                        style: Cartoon.text(
                          size: TypeScale.bodyLarge,
                          color: Cartoon.ink.withValues(alpha: 0.78),
                        ),
                      ),
                    ),
                  )
                else
                  // 카드가 많아지면(최대 20장) 세로로 늘어나 화면을 넘기므로
                  // 스크롤 영역 안에 둔다.
                  Flexible(
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final cardId in cards)
                            PlayingCard(
                              cardId: _displayCardId(cardId),
                              width: 42,
                              height: 59,
                              isInteractive: false,
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: gameButton(
                    L10n.of(context).mtClose,
                    () => Navigator.pop(ctx),
                    height: 42,
                    size: TypeScale.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Trick Area ──
  // Consolidated game-state header for the center trick panel: round, trick
  // number (n/10) and lead suit (when a trick is in progress). Trump counting
  // lives beside the hand instead. Keeps the at-a-glance info in one readable
  // place instead of scattered around the table.
  // Centre indicator during bidding — mainly for spectators, who have no
  // bidding panel of their own and otherwise wouldn't see the turn timer.
  BoxDecoration _centerCard() => BoxDecoration(
    color: Cartoon.paper.withValues(alpha: 0.93),
    borderRadius: BorderRadius.circular(16),
  );

  Widget _buildBiddingCenterInfo(MightyGameStateData state) {
    // Center 감싸면 부모 Align 이 무효화 (trick 위젯들과 같은 이유).
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: _centerCard(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.gavel_rounded, size: 22, color: Cartoon.blue),
          const SizedBox(height: 4),
          Text(
            L10n.of(context).mtBidInProgress,
            style: Cartoon.text(size: TypeScale.bodyLarge),
          ),
          if (_remainingSeconds > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${_remainingSeconds}s',
                style: Cartoon.text(
                  size: TypeScale.body,
                  color: _remainingSeconds <= 5
                      ? Cartoon.red
                      : Cartoon.ink.withValues(alpha: 0.78),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // Centre indicator during the 6p kill-select phase — shown to everyone but
  // the declarer (who has their own kill panel), so others/spectators know the
  // declarer is choosing a kill target and how long they have.
  Widget _buildKillCenterInfo(MightyGameStateData state) {
    final declarerName = state.declarer == null
        ? ''
        : (state.players
                  .where((p) => p.id == state.declarer)
                  .map((p) => p.name)
                  .firstOrNull ??
              '');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.dangerous_rounded, size: 22, color: Cartoon.red),
          const SizedBox(height: 4),
          SizedBox(
            width: 180,
            child: Text(
              L10n.of(context).mtKillPhaseWait(declarerName),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Cartoon.text(size: TypeScale.bodyLarge),
            ),
          ),
          if (_remainingSeconds > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${_remainingSeconds}s',
                style: Cartoon.text(
                  size: TypeScale.body,
                  color: _remainingSeconds <= 5
                      ? Cartoon.red
                      : Cartoon.ink.withValues(alpha: 0.78),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTrickArea(MightyGameStateData state, GameService game) {
    if (state.currentTrick.isEmpty) {
      // During the kitty exchange spectators see the status here in the centre;
      // players (incl. non-declarers) see it above their own hand instead.
      final isKittyWait = state.phase == 'kitty_exchange' && game.isSpectator;
      // Center 감싸면 부모 (Align) 가 자식을 무한 크기로 받아 alignment 가
      // 무효화된다 — 내용만큼만 차지하도록 Container 를 직접 return.
      return Container(
        // 내용에 맞춰 줄어든다. 고정 200dp 라 "대기 중…" 한 줄일 때도 양옆으로
        // 길어져서, 좌석이 바깥으로 벌어진 뒤로는 서로 겹쳤다.
        constraints: const BoxConstraints(minWidth: 116, maxWidth: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: _centerCard(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isKittyWait ? Icons.swap_horiz : Icons.style,
              size: 22,
              color: Cartoon.ink.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 4),
            Text(
              isKittyWait
                  ? L10n.of(context).mtExchangingKitty
                  : state.isMyTurn
                  ? L10n.of(context).mtYourTurn
                  : L10n.of(context).mtWaiting,
              textAlign: TextAlign.center,
              style: Cartoon.text(
                size: TypeScale.bodyLarge,
                color: state.isMyTurn ? Cartoon.orangeDeep : Cartoon.ink,
              ),
            ),
            if (_remainingSeconds > 0 && (state.isMyTurn || isKittyWait))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${_remainingSeconds}s',
                  style: Cartoon.text(
                    size: TypeScale.body,
                    color: _remainingSeconds <= 5
                        ? Cartoon.red
                        : Cartoon.ink.withValues(alpha: 0.78),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final leadSuit = state.leadSuit;

    // Contract (공약) is already shown in the top info bar, so the center
    // trick box only surfaces the LEAD suit — rendered big and faded as a
    // background watermark so it reads at a glance.
    final accent = leadSuit != null
        ? _bidAccentColor(leadSuit)
        : Cartoon.ink.withValues(alpha: 0.5);

    // Center 감싸면 부모 (Align) 가 자식을 무한 크기로 받아 alignment 가
    // 무효화된다 — 내용만큼만 차지하도록 Container 를 직접 return.
    return Container(
      // 같은 이유로 고정 폭 대신 내용 폭 + 하한. 배경 무늬는 FittedBox 라
      // 상자가 좁아지면 같이 작아진다.
      constraints: const BoxConstraints(
        minWidth: 116,
        maxWidth: 150,
        minHeight: 74,
      ),
      clipBehavior: Clip.antiAlias,
      // 워터마크가 라운드 코너 밖으로 새지 않는다.
      decoration: _centerCard(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Big faded lead-suit watermark — FittedBox scales it to fit the
          // box so it's always fully visible (never clipped).
          if (leadSuit != null)
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: SuitIcon(
                    suit: leadSuit,
                    size: 100,
                    color: accent.withValues(alpha: 0.15),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leadSuit != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        '${L10n.of(context).mtLead} ',
                        style: Cartoon.text(
                          size: TypeScale.bodyLarge,
                          color: accent,
                        ),
                      ),
                      SuitIcon(suit: leadSuit, size: 20, color: accent),
                    ],
                  )
                else
                  Icon(
                    Icons.style,
                    size: 22,
                    color: Cartoon.ink.withValues(alpha: 0.5),
                  ),
                // Turn timer
                if (_remainingSeconds > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${_remainingSeconds}s',
                      style: Cartoon.text(
                        size: TypeScale.body,
                        color: _remainingSeconds <= 5
                            ? Cartoon.red
                            : Cartoon.ink.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Trick End Area ──
  Widget _buildTrickEndArea(MightyGameStateData state) {
    final winnerName =
        state.players
            .where((p) => p.id == state.lastTrickWinner)
            .map((p) => p.name)
            .firstOrNull ??
        '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CartoonEntrance(
            key: ValueKey('trick_end_${state.tricks.length}'),
            from: const Offset(0, 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: gamePillDecoration(radius: 16, color: Cartoon.green),
              child: Text(
                L10n.of(context).mtWins(winnerName),
                style: Cartoon.userText(
                  size: TypeScale.bodyLarge,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Renders a friend card (e.g. selected friend in the kitty UI) as a small
  /// Row of SuitIcon + rank text, falling back to a plain Text widget for
  /// special variants (joker / no-friend / first-trick) where no suit applies.
  Widget _buildFriendCardInline(
    String cardId, {
    double fontSize = TypeScale.caption,
  }) {
    final l10n = L10n.of(context);
    if (cardId == 'mighty_joker') {
      return Text(
        l10n.mtFriendCardJoker,
        style: Cartoon.text(
          size: fontSize + 1,
          color: Cartoon.onSurface(const Color(0xFF7B1FA2)),
        ),
      );
    }
    if (cardId == 'no_friend') {
      return Text(
        l10n.mtFriendCardSolo,
        style: Cartoon.text(
          size: fontSize + 1,
          color: Cartoon.ink.withValues(alpha: 0.78),
        ),
      );
    }
    if (cardId == 'first_trick') {
      return Text(
        l10n.mtFriendCard1st,
        style: Cartoon.text(size: fontSize + 1, color: Cartoon.blue),
      );
    }
    final parts = cardId.replaceFirst('mighty_', '').split('_');
    if (parts.length != 2) {
      return Text(cardId, style: Cartoon.text(size: fontSize + 1));
    }
    final suit = parts[0];
    final rank = parts[1];
    final accent = _bidAccentColor(suit);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SuitIcon(suit: suit, size: fontSize, color: accent),
        const SizedBox(width: 2),
        Text(
          rank,
          style: Cartoon.text(size: fontSize + 1, color: accent),
        ),
      ],
    );
  }

  // Sentinel used to insert a SuitIcon into a localized message that takes
  // a {suit} placeholder. Picked so it won't collide with real translations.
  // Written as escapes, not raw NULs: a literal NUL in the source makes grep,
  // diff and review tools treat this 300KB file as binary and silently skip it.
  static const String _trumpChangeSentinel = '\u0000SUIT\u0000';

  /// Builds an alert-dialog body for the trump-change confirm flow. The
  /// localized text contains [_trumpChangeSentinel] where the suit should
  /// appear; we split on that and inject a SuitIcon inline.
  Widget _buildTrumpChangeConfirmBody({
    required String suit,
    required String bodyText,
  }) {
    final parts = bodyText.split(_trumpChangeSentinel);
    return RichText(
      text: TextSpan(
        style: Cartoon.userText(
          size: TypeScale.bodyLarge,
          weight: FontWeight.w600,
        ),
        children: [
          if (parts.isNotEmpty) TextSpan(text: parts[0]),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: SuitIcon(suit: suit, size: 15, color: _bidAccentColor(suit)),
          ),
          if (parts.length > 1) TextSpan(text: parts[1]),
        ],
      ),
    );
  }

  /// Shared Yes/No confirm dialog used by bid-raise and trump-change so the
  /// player never accidentally bumps their bid with a one-tap slip.
  Future<bool> _confirmBidAction({
    required String title,
    required Widget body,
  }) async {
    final l10n = L10n.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Cartoon.paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: Cartoon.ink, width: 2.5),
        ),
        title: Text(title, style: Cartoon.text(size: TypeScale.headline)),
        content: DefaultTextStyle.merge(
          style: Cartoon.userText(
            size: TypeScale.bodyLarge,
            weight: FontWeight.w600,
          ),
          child: body,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: Cartoon.ink),
            child: Text(
              l10n.mtCancel,
              style: Cartoon.text(size: TypeScale.title),
            ),
          ),
          gameButton(
            l10n.mtConfirm,
            () => Navigator.pop(ctx, true),
            color: Cartoon.blue,
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _confirmDealMiss(GameService game) async {
    final l10n = L10n.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Cartoon.paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: Cartoon.ink, width: 2.5),
        ),
        title: Text(
          l10n.mtDealMiss,
          style: Cartoon.text(size: TypeScale.headline),
        ),
        content: Text(
          l10n.mtDealMissConfirmBody,
          style: Cartoon.userText(
            size: TypeScale.bodyLarge,
            weight: FontWeight.w600,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: Cartoon.ink),
            child: Text(
              l10n.mtCancel,
              style: Cartoon.text(size: TypeScale.title),
            ),
          ),
          gameButton(
            l10n.mtDealMiss,
            () => Navigator.pop(ctx, true),
            color: Cartoon.red,
          ),
        ],
      ),
    );
    if (ok == true) {
      game.mightyDeclareDealMiss();
    }
  }

  // Accent color for bid-related UI elements. Maps each suit to its card
  // color, NT to a distinct purple, and an unknown/missing suit to a neutral
  // brown so the call sites don't have to repeat the ternary.
  Color _bidAccentColor(String? suit) {
    if (suit == 'no_trump') return Cartoon.onSurface(const Color(0xFF7B1FA2));
    // 판 위에 올리는 색이므로 팔레트를 거친다. 카드 얼굴색을 그대로
    // 쓰면 스페이드(#2B2B2B)가 어두운 판에서 사라진다 — 비딩과
    // 프렌드 표시의 문양이 안 보인다는 말이 이것이었다.
    return Cartoon.onSurface(
      PlayingCard.suitColors[suit] ?? const Color(0xFF5A4038),
    );
  }

  /// 알약을 그 문양 색으로 채울 때. 바탕이므로 팔레트를 거치지 않는다 —
  /// 카드 얼굴과 같은 색이어야 어느 문양인지 읽힌다.
  Color _bidFillColor(String? suit) {
    if (suit == 'no_trump') return const Color(0xFF7B1FA2);
    return PlayingCard.suitColors[suit] ?? const Color(0xFF5A4038);
  }

  Widget _buildSuitChip(
    String suit,
    String label,
    Color color, {
    bool enabled = true,
    VoidCallback? onTap,
  }) {
    final isSelected = _bidSuit == suit;
    final on = isSelected && enabled;
    final effectiveColor = enabled
        ? color
        : Cartoon.ink.withValues(alpha: 0.25);
    return CartoonPressable(
      scale: 0.92,
      onTap: enabled ? (onTap ?? () => setState(() => _bidSuit = suit)) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration:
            gamePillDecoration(
              radius: 14,
              color: on ? Cartoon.tint(color, 0.75) : Cartoon.cream,
            ).copyWith(
              border: Border.all(
                color: on
                    ? color
                    : Cartoon.ink.withValues(alpha: enabled ? 0.4 : 0.15),
                width: on ? 2.8 : 1.8,
              ),
            ),
        child: suit == 'no_trump'
            ? Text(
                label,
                style: Cartoon.text(
                  size: TypeScale.title,
                  color: effectiveColor,
                ),
              )
            : SuitIcon(suit: suit, size: 22, color: effectiveColor),
      ),
    );
  }

  // Full-screen host for the kitty panel.
  Widget _buildKittyOverlay(GameService game, MightyGameStateData state) {
    // Only the DECLARER sees the kitty panel. Others / spectators get nothing
    // here — the "exchanging" note was redundant and overlapped the kill-reveal
    // popup in 6p, making both unreadable.
    if (!state.isMyTurn) return const SizedBox.shrink();
    // The DECLARER's interactive panel sits just above their hand (bottom-
    // anchored) and grows upward — over the contract bar if needed — scrolling
    // when it would reach the top. The hand area below stays tappable.
    final topInset = MediaQuery.of(context).padding.top;
    return SizedBox.expand(
      child: Padding(
        padding: EdgeInsets.only(
          left: 12,
          right: 12,
          top: topInset + 42,
          bottom: 210,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SingleChildScrollView(child: _buildKittyUI(game, state)),
        ),
      ),
    );
  }

  // ── Kitty Exchange ──
  Widget _buildKittyUI(GameService game, MightyGameStateData state) {
    if (!state.isMyTurn) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.all(16),
        decoration: Cartoon.panelDecoration(radius: 22, shadowOffset: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              L10n.of(context).mtExchangingKitty,
              textAlign: TextAlign.center,
              style: Cartoon.text(size: TypeScale.bodyLarge),
            ),
            // Show the declarer's remaining time so others know how long to wait.
            if (_remainingSeconds > 0) ...[
              const SizedBox(height: 6),
              Text(
                '${_remainingSeconds}s',
                style: Cartoon.text(
                  size: TypeScale.bodyLarge,
                  color: _remainingSeconds <= 5
                      ? Cartoon.red
                      : Cartoon.ink.withValues(alpha: 0.78),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: Cartoon.panelDecoration(radius: 22, shadowOffset: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: gameButton(
                  L10n.of(context).mtChangeContract,
                  () => _showContractChangeDialog(game),
                  color: Cartoon.orange,
                  height: 42,
                  size: TypeScale.bodyLarge,
                  expand: true,
                  hPad: 10,
                ),
              ),
              if (_remainingSeconds > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: gamePillDecoration(
                    radius: 14,
                    color: _remainingSeconds <= 5
                        ? Cartoon.surface(const Color(0xFFFFD9D6))
                        : Cartoon.cream,
                  ),
                  child: Text(
                    '${_remainingSeconds}s',
                    style: Cartoon.text(
                      size: TypeScale.bodyLarge,
                      color: _remainingSeconds <= 5 ? Cartoon.red : Cartoon.ink,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.swap_horiz_rounded, size: 20, color: Cartoon.ink),
              const SizedBox(width: 6),
              Text(
                L10n.of(context).mtDiscard3,
                style: Cartoon.text(size: TypeScale.bodyLarge),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: gamePillDecoration(
                  radius: 12,
                  color: _discardSelection.length == 3
                      ? Cartoon.green
                      : Cartoon.cream,
                ),
                child: Text(
                  '${_discardSelection.length}/3',
                  style: Cartoon.text(
                    size: TypeScale.body,
                    color: _discardSelection.length == 3
                        ? Colors.white
                        : Cartoon.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            L10n.of(context).mtFriendColon,
            style: Cartoon.text(size: TypeScale.body),
          ),
          const SizedBox(height: 6),
          // Step 1: Friend mode
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildFriendModeChip('no_friend', L10n.of(context).mtNoFriend),
              _buildFriendModeChip('first_trick', L10n.of(context).mt1stTrick),
              _buildFriendModeChip('joker', L10n.of(context).mtJoker),
              _buildFriendModeChip('card', L10n.of(context).mtCard),
            ],
          ),
          // Step 2: If card mode, pick suit + rank
          if (_friendMode == 'card') ...[
            const SizedBox(height: 8),
            // Suit row
            Row(
              children: [
                for (final suit in ['spade', 'diamond', 'heart', 'club'])
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _friendSuit = suit;
                        _syncFriendCardSelection(state);
                      }),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: _pickDecoration(_friendSuit == suit),
                        child: Center(child: SuitIcon(suit: suit, size: 20)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            // Rank row
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final rank in [
                  'A',
                  'K',
                  'Q',
                  'J',
                  '10',
                  '9',
                  '8',
                  '7',
                  '6',
                  '5',
                  '4',
                  '3',
                  '2',
                ])
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() {
                        _friendRank = rank;
                        _syncFriendCardSelection(state);
                      });
                    },
                    child: Container(
                      width: 40,
                      height: 44,
                      decoration: _pickDecoration(
                        _friendRank == rank,
                        radius: 10,
                      ),
                      child: Center(
                        child: Text(
                          rank,
                          style: Cartoon.text(size: TypeScale.body),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            // Show selected card label (with SuitIcon for regular cards).
            if (_friendCardSelection.isNotEmpty) ...[
              const SizedBox(height: 6),
              _buildFriendCardInline(_friendCardSelection),
            ],
          ],
          const SizedBox(height: 12),
          gameButton(
            L10n.of(context).mtConfirm,
            _discardSelection.length == 3 &&
                    _friendMode.isNotEmpty &&
                    _friendCardSelection.isNotEmpty
                ? () {
                    game.mightyDiscardKitty(
                      _discardSelection.toList(),
                      _friendCardSelection,
                    );
                    setState(() => _discardSelection.clear());
                  }
                : null,
            color: Cartoon.blue,
            height: 48,
            size: TypeScale.title,
            expand: true,
          ),
        ],
      ),
    );
  }

  /// 고름/안 고름 두 가지 모양의 작은 선택 칸(친구 무늬·숫자, 친구 방식 칩).
  BoxDecoration _pickDecoration(bool selected, {double radius = 12}) {
    return gamePillDecoration(
      radius: radius,
      color: selected
          ? Cartoon.surface(const Color(0xFFDDEEFF))
          : Cartoon.cream,
    ).copyWith(
      border: Border.all(
        color: selected ? Cartoon.blue : Cartoon.ink.withValues(alpha: 0.4),
        width: selected ? 2.8 : 1.8,
      ),
    );
  }

  void _syncFriendCardSelection(MightyGameStateData state) {
    if (_friendMode == 'card') {
      final cardId = 'mighty_${_friendSuit}_$_friendRank';
      _friendCardSelection = cardId;
      _discardSelection.remove(cardId);
    }
  }

  Widget _buildFriendModeChip(String mode, String label) {
    final isSelected = _friendMode == mode;
    return GestureDetector(
      onTap: () => setState(() {
        _friendMode = mode;
        if (mode == 'no_friend') {
          _friendCardSelection = 'no_friend';
        } else if (mode == 'first_trick') {
          _friendCardSelection = 'first_trick';
        } else if (mode == 'joker') {
          _friendCardSelection = 'mighty_joker';
        } else {
          // card mode: compose from suit + rank
          _friendCardSelection = 'mighty_${_friendSuit}_$_friendRank';
        }
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: _pickDecoration(isSelected),
        child: Text(
          label,
          style: Cartoon.text(
            size: TypeScale.body,
            color: isSelected ? Cartoon.blue : Cartoon.ink,
          ),
        ),
      ),
    );
  }

  // Opens a popup containing the bid/trump adjustment controls. The popup
  // auto-closes once the declarer applies a change (server confirms state).
  void _showContractChangeDialog(GameService game) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (dialogCtx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 48,
          ),
          child: Consumer<GameService>(
            builder: (_, g, _) {
              final s = g.mightyGameState;
              if (s == null || s.phase != 'kitty_exchange' || !s.isMyTurn) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  // 한 프레임 뒤에 실행되므로 그 사이 이 팝업이 이미 닫혔을
                  // 수 있다. 그때 dialogCtx 로 Navigator 를 찾으면 사라진
                  // 위젯을 뒤지게 된다.
                  if (!dialogCtx.mounted) return;
                  if (Navigator.of(dialogCtx).canPop()) {
                    Navigator.of(dialogCtx).pop();
                  }
                });
                return const SizedBox.shrink();
              }
              // 이 팝업을 닫는다. 이미 닫혀 있으면 아무 것도 하지 않는다.
              //
              // mounted 검사가 중요하다. 위의 콜백은 차례가 끝나면(타임아웃
              // 포함) 이 팝업을 스스로 닫는데, 그 시점에 확인 시트가 열려
              // 있었다면 사용자가 "확인"을 누르는 순간 이 함수가 불린다.
              // 그때 dialogCtx 의 위젯은 이미 비활성이라, 디버그에서는
              // "Looking up a deactivated widget's ancestor is unsafe" 로
              // 죽고, 릴리즈에서는 루트 Navigator 의 canPop() 이 여전히
              // true 라서 엉뚱한 라우트가 닫힌다 — 진행 중인 게임 화면에서
              // 튕겨 나간다.
              void closeDialog() {
                if (!dialogCtx.mounted) return;
                if (Navigator.of(dialogCtx).canPop()) {
                  Navigator.of(dialogCtx).pop();
                }
              }

              return Container(
                constraints: const BoxConstraints(maxWidth: 360),
                clipBehavior: Clip.antiAlias,
                decoration: Cartoon.panelDecoration(
                  radius: 26,
                  shadowOffset: 4,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 10, 12),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Cartoon.orange,
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: Cartoon.inkOn(Cartoon.orange),
                                  width: 1.8,
                                ),
                              ),
                              child: const Icon(
                                Icons.tune_rounded,
                                size: 19,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                L10n.of(dialogCtx).mtChangeContract,
                                style: Cartoon.text(size: TypeScale.title),
                              ),
                            ),
                            IconButton(
                              onPressed: closeDialog,
                              icon: const Icon(Icons.close_rounded, size: 24),
                              color: Cartoon.ink,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        height: 2,
                        color: Cartoon.ink.withValues(alpha: 0.15),
                      ),
                      // Body. StatefulBuilder gives the popup its own rebuild
                      // channel so suit-chip taps (which update the screen-level
                      // _selectedTrumpSuit field) refresh the dialog too — the
                      // dialog lives in a separate Overlay route and wouldn't
                      // otherwise rebuild when the screen's setState fires.
                      StatefulBuilder(
                        builder: (_, setDialogState) => Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: _buildTrumpChangePanel(
                            s,
                            g,
                            onApplied: closeDialog,
                            dialogSetState: setDialogState,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  // ── Bid / Trump Adjustment Panel (shown inside the contract-change popup) ──
  Widget _buildTrumpChangePanel(
    MightyGameStateData state,
    GameService game, {
    VoidCallback? onApplied,
    StateSetter? dialogSetState,
  }) {
    if (!state.isMyTurn) return const SizedBox.shrink();
    final bidPoints = state.currentBid['points'] as int? ?? 13;
    final isAtCap = bidPoints >= 20;

    final trumpSuit = state.trumpSuit ?? 'no_trump';
    // 20-bid ceiling rules:
    //   • 20 NT is the hard ceiling — no contract change at all.
    //   • 20 with a suit — only change to 20 NT is allowed.
    final isAt20NT = isAtCap && trumpSuit == 'no_trump';
    final isAt20Suit = isAtCap && trumpSuit != 'no_trump';
    // Whenever the server confirms a trump change, resync our selection so
    // the new suit is highlighted instead of the stale pre-change one.
    if (_lastKnownTrumpSuit != null && _lastKnownTrumpSuit != trumpSuit) {
      _selectedTrumpSuit = trumpSuit;
    }
    _lastKnownTrumpSuit = trumpSuit;
    _selectedTrumpSuit ??= trumpSuit;
    final isSameTrump = _selectedTrumpSuit == trumpSuit;
    final nextBid = math.min(20, bidPoints + 2);

    final l10n = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Current contract summary card
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: gamePillDecoration(radius: 16, color: Cartoon.myTurn),
          child: Row(
            children: [
              SuitIcon(
                suit: trumpSuit,
                size: 22,
                color: _bidAccentColor(trumpSuit),
              ),
              const SizedBox(width: 10),
              Text(
                l10n.mtContractWithPoints(bidPoints),
                style: Cartoon.text(
                  size: TypeScale.headline,
                  color: _bidAccentColor(trumpSuit),
                ),
              ),
              const Spacer(),
              if (isAtCap)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: gamePillDecoration(radius: 8, color: Cartoon.red),
                  child: Text(
                    'MAX',
                    style: Cartoon.text(
                      size: TypeScale.caption,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Raise-bid section (hidden at cap)
        if (!isAtCap) ...[
          Text(
            l10n.mtRaiseBidConfirmTitle,
            style: Cartoon.text(
              size: TypeScale.body,
              color: Cartoon.ink.withValues(alpha: 0.78),
            ),
          ),
          const SizedBox(height: 6),
          gameButton(
            '$bidPoints → $nextBid',
            () async {
              final ok = await _confirmBidAction(
                title: l10n.mtRaiseBidConfirmTitle,
                body: Text(l10n.mtRaiseBidConfirmBody(nextBid.toString())),
              );
              // 확인 시트가 열려 있는 동안 차례가 끝날 수 있다(타임아웃).
              // 그러면 보내 봐야 서버가 거절하고, 그 사이 팝업은 스스로
              // 닫혀 있어 onApplied 가 사라진 위젯을 건드린다.
              if (!mounted) return;
              if (ok) {
                game.mightyRaiseBid();
                onApplied?.call();
              }
            },
            color: Cartoon.blue,
            height: 46,
            size: TypeScale.title,
            expand: true,
          ),
          const SizedBox(height: 16),
        ],
        // Change-trump section
        Row(
          children: [
            Text(
              l10n.mtChangeTrump,
              style: Cartoon.text(
                size: TypeScale.body,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(width: 8),
            // Penalty badge is hidden at 20-point cap — no penalty applies there
            // (20 suit → 20 NT is free; 20 NT admits no change at all).
            if (!isAtCap)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: gamePillDecoration(
                  radius: 8,
                  color: Cartoon.surface(const Color(0xFFFFD9D6)),
                ),
                child: Text(
                  l10n.mtTrumpPenalty(2),
                  style: Cartoon.text(
                    size: TypeScale.caption,
                    color: Cartoon.red,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final entry in [
              ('spade', '♠', Cartoon.onSurface(const Color(0xFF2B2B2B))),
              ('diamond', '♦', const Color(0xFF6FB6E5)),
              ('heart', '♥', Cartoon.onSurface(const Color(0xFFD24B4B))),
              ('club', '♣', Cartoon.onSurface(const Color(0xFF4BAA6A))),
              ('no_trump', 'NT', Cartoon.onSurface(const Color(0xFF7B1FA2))),
            ])
              Builder(
                builder: (_) {
                  // Chip lock-out rules at 20-bid ceiling:
                  //   20 NT — every chip disabled (no change allowed).
                  //   20 suit — only the NT chip is tappable.
                  final chipDisabled =
                      isAt20NT || (isAt20Suit && entry.$1 != 'no_trump');
                  final isSelected = _selectedTrumpSuit == entry.$1;
                  return Expanded(
                    child: GestureDetector(
                      onTap: chipDisabled
                          ? null
                          : () {
                              _selectedTrumpSuit = entry.$1;
                              // Rebuild both the screen (so the field persists in
                              // State) and the dialog (so the chip highlight updates).
                              setState(() {});
                              dialogSetState?.call(() {});
                            },
                      child: Opacity(
                        opacity: chipDisabled ? 0.35 : 1.0,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration:
                              gamePillDecoration(
                                radius: 12,
                                color: isSelected
                                    ? Cartoon.tint(entry.$3, 0.78)
                                    : Cartoon.cream,
                              ).copyWith(
                                border: Border.all(
                                  color: isSelected
                                      ? entry.$3
                                      : entry.$1 == trumpSuit
                                      ? entry.$3.withValues(alpha: 0.6)
                                      : Cartoon.ink.withValues(alpha: 0.4),
                                  width: isSelected ? 2.8 : 1.8,
                                ),
                              ),
                          child: Center(
                            child: entry.$1 == 'no_trump'
                                ? Text(
                                    entry.$2,
                                    style: Cartoon.text(
                                      size: TypeScale.title,
                                      color: entry.$3,
                                    ),
                                  )
                                : SuitIcon(
                                    suit: entry.$1,
                                    size: 22,
                                    color: entry.$3,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: Builder(
            builder: (_) {
              // Apply-button gating:
              //   • same trump at cap — nothing to do
              //   • 20 NT — no contract change of any kind
              //   • 20 suit — only a switch to NT is permitted
              final applyDisabled =
                  (isSameTrump && isAtCap) ||
                  isAt20NT ||
                  (isAt20Suit && _selectedTrumpSuit != 'no_trump');
              return gameButton(
                isAtCap
                    ? l10n.mtChangeTrump
                    : (isSameTrump
                          ? '$bidPoints → $nextBid'
                          : l10n.mtChangeTrump),
                applyDisabled
                    ? null
                    : () async {
                        final ok = isSameTrump
                            ? await _confirmBidAction(
                                title: l10n.mtRaiseBidConfirmTitle,
                                body: Text(
                                  l10n.mtRaiseBidConfirmBody(
                                    nextBid.toString(),
                                  ),
                                ),
                              )
                            : await _confirmBidAction(
                                title: l10n.mtChangeTrumpConfirmTitle,
                                // 20 suit → 20 NT is the one change-path at cap —
                                // server applies no penalty, so the confirm body
                                // must not say "raise the bid".
                                body: _buildTrumpChangeConfirmBody(
                                  suit: _selectedTrumpSuit!,
                                  bodyText: isAt20Suit
                                      ? l10n.mtChangeTrumpNoPenaltyBody(
                                          _trumpChangeSentinel,
                                        )
                                      : l10n.mtChangeTrumpConfirmBody(
                                          _trumpChangeSentinel,
                                          nextBid.toString(),
                                        ),
                                ),
                              );
                        if (!ok) return;
                        // 확인 시트가 열려 있는 동안 차례가 끝날 수 있다 —
                        // 위 raise 버튼과 같은 이유로 막는다.
                        if (!mounted) return;
                        if (isSameTrump) {
                          game.mightyRaiseBid();
                        } else {
                          game.mightyChangeTrump(_selectedTrumpSuit!);
                        }
                        setState(() => _selectedTrumpSuit = null);
                        onApplied?.call();
                      },
                color: isSameTrump ? Cartoon.blue : Cartoon.orange,
                height: 48,
                size: TypeScale.title,
                expand: true,
              );
            },
          ),
        ),
      ],
    );
  }

  // ── Spectator Hand View ──
  //
  // 관전자(및 mighty-kill 로 자기 판이 꺼진 플레이어)가 하단 손패 자리에서
  // 보는 네 개 상태 — 상태별로 다른 위젯이지만 대부분은 얇은 알림바다.
  //
  // 유휴(요청 전) → 힌트 텍스트
  // pending      → 스피너 + "요청 중"
  // 승인         → 상대 손패 그대로 표시
  // 거절         → "요청이 거절됨"

  Widget _buildSpectatorHandArea(MightyGameStateData state, GameService game) {
    final viewingPlayer = _viewingPlayerId == null
        ? null
        : state.players.cast<MightyPlayer?>().firstWhere(
            (p) => p?.id == _viewingPlayerId,
            orElse: () => null,
          );
    if (viewingPlayer == null) return _spectatorHintBar();
    final isApproved =
        game.approvedCardViews.contains(viewingPlayer.id) &&
        viewingPlayer.canViewCards;
    if (isApproved) return _spectatorApprovedHand(state, viewingPlayer);
    final isPending = game.pendingCardViewRequests.contains(viewingPlayer.id);
    if (isPending) return _spectatorPendingBar(viewingPlayer.name);
    return _spectatorRejectedBar(viewingPlayer.name);
  }

  /// 얇은 알림바 셸 — 관전 유휴/pending/거절 상태가 모두 이 상자를 쓴다.
  Widget _spectatorInfoBar({required Widget child}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Cartoon.paper,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: Cartoon.ink, width: 2.2)),
      ),
      child: child,
    );
  }

  Text _spectatorInfoText(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: Cartoon.userText(
      size: TypeScale.body,
      color: Cartoon.ink.withValues(alpha: 0.78),
    ),
  );

  Widget _spectatorHintBar() => _spectatorInfoBar(
    child: _spectatorInfoText(L10n.of(context).skGameTapToRequestCards),
  );

  Widget _spectatorPendingBar(String playerName) => _spectatorInfoBar(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: Cartoon.orange,
          ),
        ),
        const SizedBox(width: 8),
        _spectatorInfoText(
          L10n.of(context).skGameRequestingCardView(playerName),
        ),
      ],
    ),
  );

  Widget _spectatorRejectedBar(String playerName) => _spectatorInfoBar(
    child: _spectatorInfoText(
      L10n.of(context).skGameCardViewRejected(playerName),
    ),
  );

  Widget _spectatorApprovedHand(
    MightyGameStateData state,
    MightyPlayer viewingPlayer,
  ) {
    // 이름·닫기는 손패 창 밖(바로 위)에 알약으로 빼서 창 높이를 줄였다.
    final nameChip = GestureDetector(
      onTap: () => setState(() => _viewingPlayerId = null),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.fromLTRB(12, 3, 6, 3),
        decoration: BoxDecoration(
          color: Cartoon.paper,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Cartoon.ink, width: 1.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                L10n.of(context).skGamePlayerHand(viewingPlayer.name),
                overflow: TextOverflow.ellipsis,
                style: Cartoon.userText(size: TypeScale.body),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.close_rounded, size: 18, color: Cartoon.ink),
          ],
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [nameChip, _spectatorHandPanel(state, viewingPlayer)],
    );
  }

  Widget _spectatorHandPanel(
    MightyGameStateData state,
    MightyPlayer viewingPlayer,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Cartoon.paper,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: Cartoon.ink, width: 2.2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (viewingPlayer.cards.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                L10n.of(context).skGameNoCards,
                style: Cartoon.text(
                  size: TypeScale.body,
                  color: Cartoon.ink.withValues(alpha: 0.78),
                ),
              ),
            )
          else
            // 남의 패는 한 줄로 살짝 겹쳐 크게 — 두 줄이면 아래 좌석을 가리고,
            // 겹치면 같은 높이에서 카드를 키울 수 있다(왼쪽 위 숫자는 보인다).
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: LayoutBuilder(
                builder: (context, c) {
                  final cards = viewingPlayer.cards;
                  final n = cards.length;
                  const w = 44.0;
                  const h = w * 1.4;
                  final step = n <= 1
                      ? 0.0
                      : math.min(w + 4, (c.maxWidth - w) / (n - 1));
                  final total = n <= 1 ? w : w + step * (n - 1);
                  return Center(
                    child: SizedBox(
                      width: total,
                      height: h,
                      child: Stack(
                        children: [
                          for (int i = 0; i < n; i++)
                            Positioned(
                              left: step * i,
                              top: 0,
                              child: PlayingCard(
                                cardId: _displayCardId(cards[i]),
                                width: w,
                                height: h,
                                isInteractive: false,
                                // 내 손패와 같은 기루다 테두리.
                                borderColor:
                                    (state.trumpSuit != null &&
                                        state.trumpSuit != 'no_trump' &&
                                        _getCardSuit(cards[i]) ==
                                            state.trumpSuit)
                                    ? PlayingCard.suitColors[state.trumpSuit]
                                    : null,
                                tintColor:
                                    (state.trumpSuit != null &&
                                        state.trumpSuit != 'no_trump' &&
                                        _getCardSuit(cards[i]) ==
                                            state.trumpSuit)
                                    ? _trumpCardTint
                                    : null,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  // ── Hand Area (SK-style) ──
  Widget _buildHandArea(MightyGameStateData state, GameService game) {
    // Spectator card view
    if (game.isSpectator) {
      return _buildSpectatorHandArea(state, game);
    }
    // Killed-mighty player — reuse the spectator-style peek panel so they can
    // view any opponents they've been granted card-view permission for.
    final myId = game.playerId;
    if (myId.isNotEmpty && state.excludedPlayers.contains(myId)) {
      return _buildSpectatorHandArea(state, game);
    }
    final cards = state.myCards;
    if (cards.isEmpty) {
      // After the last card is played, keep the hand panel visible instead of
      // collapsing the whole bottom area (jarring layout jump). Preserve the
      // captured-points chip + prev-trick button and show a "waiting" note
      // while the round finishes.
      final showStrip =
          state.phase == 'playing' ||
          state.phase == 'trick_end' ||
          state.phase == 'round_end';
      return Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
        decoration: scenicHandDecoration(_bottomAreaColor(game), myTurn: false),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showStrip)
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 4, right: 4),
                child: Row(
                  children: [
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child:
                              _buildMyRoleBadge(state, game) ??
                              _buildMyPointCardStrip(state),
                        ),
                      ),
                    ),
                    if (game.hasMightyPrevTrick && state.tricks.isNotEmpty)
                      _buildPrevTrickButton(state),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                L10n.of(context).mtWaiting,
                style: Cartoon.text(
                  size: TypeScale.bodyLarge,
                  color: scenicHandInk(game).withValues(alpha: 0.78),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isPlaying = state.phase == 'playing' && state.isMyTurn;
    final isKitty = state.phase == 'kitty_exchange' && state.isMyTurn;
    // Pre-selection: during playing phase while it isn't our turn yet, we can
    // compute which cards WOULD be legal (based on the already-known lead
    // suit) and let the user queue one up. When the turn arrives, the server
    // will confirm legality via state.legalCards.
    final canPreselect =
        state.phase == 'playing' &&
        !state.isMyTurn &&
        state.currentTrick.isNotEmpty;
    final legalCards = state.isMyTurn
        ? state.legalCards.toSet()
        : (canPreselect ? _previewLegalCards(state) : <String>{});
    final selectedCard = _selectedCard;
    final isSelectedLegal =
        selectedCard != null && legalCards.contains(selectedCard);

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      // 내 차례엔 노란 바탕과 두꺼운 윗줄, 아니면 크림 바탕(티츄와 같은 규칙).
      decoration: scenicHandDecoration(
        _bottomAreaColor(game),
        myTurn: isPlaying,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.phase == 'bidding')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildCompactBiddingPanel(state, game),
            ),
          if (state.phase == 'kill_select')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildCompactKillPanel(state, game),
            ),
          // Non-declarer players wait for the declarer's kitty exchange — show
          // the note above the hand (spectators see it in the centre instead).
          if (state.phase == 'kitty_exchange' && !state.isMyTurn)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: gamePillDecoration(radius: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.swap_horiz_rounded,
                      size: 18,
                      color: Cartoon.ink,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        L10n.of(context).mtExchangingKitty,
                        textAlign: TextAlign.center,
                        style: Cartoon.text(size: TypeScale.bodyLarge),
                      ),
                    ),
                    if (_remainingSeconds > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '${_remainingSeconds}s',
                        style: Cartoon.text(
                          size: TypeScale.body,
                          color: _remainingSeconds <= 5
                              ? Cartoon.red
                              : Cartoon.ink.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (game.myTimeoutCount > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _buildTimeoutResetChip(game),
            ),
          // Top-right action strip: previous-trick viewer (shop-gated) and
          // setting declaration (server-gated on hand strength). Only
          // shown during active play phases.
          if (state.phase == 'playing' ||
              state.phase == 'trick_end' ||
              state.phase == 'round_end')
            Padding(
              padding: const EdgeInsets.only(bottom: 4, left: 4, right: 4),
              child: Row(
                children: [
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child:
                            _buildMyRoleBadge(state, game) ??
                            _buildMyPointCardStrip(state),
                      ),
                    ),
                  ),
                  if (state.canDeclareSetting) _buildSettingButton(game),
                  if (state.canDeclareSetting &&
                      game.hasMightyPrevTrick &&
                      state.tricks.isNotEmpty)
                    const SizedBox(width: 6),
                  if (game.hasMightyPrevTrick && state.tricks.isNotEmpty)
                    _buildPrevTrickButton(state),
                ],
              ),
            ),
          // Play button — blocked when leading the joker without a declared
          // suit (the suit selector sits just below the hand; user must pick).
          if (isPlaying &&
              selectedCard != null &&
              isSelectedLegal &&
              // 힘없는 조커(1트릭·막 트릭)는 무늬를 안 부른다 — 고를 게
              // 없으니 막지 않는다.
              !(selectedCard == 'mighty_joker' &&
                  state.currentTrick.isEmpty &&
                  state.jokerHasPower &&
                  _jokerSuitChoice == null))
            Padding(
              padding: const EdgeInsets.only(bottom: 6, left: 8, right: 8),
              child: CartoonButton(
                expand: true,
                height: 46,
                color: Cartoon.blue,
                onPressed: () {
                  final isJokerCallCard = selectedCard == state.jokerCallCard;
                  game.mightyPlayCard(
                    selectedCard,
                    jokerSuit: selectedCard == 'mighty_joker'
                        ? _jokerSuitChoice
                        : null,
                    jokerCall:
                        isJokerCallCard &&
                        state.currentTrick.isEmpty &&
                        state.jokerHasPower &&
                        _jokerCallChoice,
                  );
                  setState(() {
                    _selectedCard = null;
                    _jokerSuitChoice = null;
                    _jokerCallChoice = true;
                  });
                },
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.play_arrow_rounded,
                      size: 24,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    CartoonButton.label(
                      _remainingSeconds > 0
                          ? L10n.of(context).mtPlayTimer(_remainingSeconds)
                          : L10n.of(context).mtPlay,
                      size: TypeScale.title,
                    ),
                  ],
                ),
              ),
            )
          else if (isPlaying)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    (selectedCard == 'mighty_joker' &&
                            state.currentTrick.isEmpty &&
                            state.jokerHasPower &&
                            _jokerSuitChoice == null)
                        ? L10n.of(context).mtJokerSelectSuit
                        : L10n.of(context).mtSelectCard,
                    style: Cartoon.text(
                      size: TypeScale.bodyLarge,
                      color: scenicHandInk(game),
                    ),
                  ),
                  if (_remainingSeconds > 0) ...[
                    const SizedBox(width: 8),
                    Text(
                      '(${_remainingSeconds}s)',
                      style: Cartoon.text(
                        size: TypeScale.bodyLarge,
                        color: _remainingSeconds <= 5
                            ? scenicTeamThem
                            : scenicHandInk(game).withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          // Joker weak warning (first/last trick).
          // 6p kill-mighty: the killed player is excluded, so activePlayers
          // is players.length - excludedPlayers. Using the raw player count
          // here made the client think trick 8 was the last trick (50/6=8)
          // in 6p mode, mis-flagging the joker warning.
          if (isPlaying && _selectedCard == 'mighty_joker') ...[
            if (() {
              final active =
                  state.players.length - state.excludedPlayers.length;
              if (active <= 0) return false;
              final totalTricks = 50 ~/ active;
              return state.tricks.isEmpty ||
                  state.tricks.length == totalTricks - 1;
            }())
              Container(
                margin: const EdgeInsets.only(bottom: 6, left: 8, right: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: gamePillDecoration(
                  radius: 12,
                  color: Cartoon.surface(const Color(0xFFFFE8B0)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: Cartoon.orangeDeep,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      state.tricks.isEmpty
                          ? L10n.of(context).mtJokerLoses1st
                          : L10n.of(context).mtJokerLosesLast,
                      style: Cartoon.text(size: TypeScale.body),
                    ),
                  ],
                ),
              ),
          ],
          // Joker suit selector — 힘없는 조커(1트릭·막 트릭)에는 띄우지
          // 않는다. 그 조커는 무늬를 부르지 않고(리드 무늬는 다음 카드가
          // 정한다) 어차피 지는 카드라, 고르라고 물으면 의미 없는 선택을
          // 강요하는 셈이다.
          if (isPlaying &&
              _selectedCard == 'mighty_joker' &&
              state.currentTrick.isEmpty &&
              state.jokerHasPower)
            _buildJokerSuitSelector(),
          // Joker call toggle — hidden when joker has no power in this trick
          // (first/last trick with *JokerPower option disabled), since calling
          // the joker then is meaningless.
          if (isPlaying &&
              _selectedCard == state.jokerCallCard &&
              state.currentTrick.isEmpty &&
              state.jokerHasPower)
            _buildJokerCallToggle(),
          // Card rows
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _buildHandRows(
              cards,
              legalCards: legalCards,
              isPlaying: isPlaying || canPreselect,
              isKitty: isKitty,
              state: state,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactBiddingPanel(
    MightyGameStateData state,
    GameService game,
  ) {
    final currentBidder = state.currentBid['bidder']?.toString();
    final currentBidderName = currentBidder == null
        ? null
        : state.players
              .where((p) => p.id == currentBidder)
              .map((p) => p.name)
              .firstOrNull;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: gamePillDecoration(radius: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.gavel_rounded, size: 18, color: Cartoon.blue),
              const SizedBox(width: 6),
              Expanded(
                child: currentBidderName == null
                    ? Text(
                        L10n.of(context).mtBidInProgress,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cartoon.text(size: TypeScale.bodyLarge),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              L10n.of(context).mtCurrentBidPoints(
                                state.currentBid['points'].toString(),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Cartoon.text(size: TypeScale.bodyLarge),
                            ),
                          ),
                          const SizedBox(width: 5),
                          SuitIcon(
                            suit: state.currentBid['suit']?.toString() ?? '',
                            size: 15,
                            color: _bidAccentColor(
                              state.currentBid['suit']?.toString(),
                            ),
                          ),
                        ],
                      ),
              ),
              if (_remainingSeconds > 0)
                Text(
                  '${_remainingSeconds}s',
                  style: Cartoon.text(
                    size: TypeScale.body,
                    color: _remainingSeconds <= 5
                        ? Cartoon.red
                        : Cartoon.ink.withValues(alpha: 0.78),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildCompactBidControls(state, game),
        ],
      ),
    );
  }

  Widget _buildCompactBidControls(MightyGameStateData state, GameService game) {
    if (!state.isMyTurn) {
      final waitingName =
          state.players
              .where((p) => p.id == state.currentPlayer)
              .map((p) => p.name)
              .firstOrNull ??
          '...';
      final l10n = L10n.of(context);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.mtWaitingFor(waitingName),
            style: Cartoon.text(
              size: TypeScale.body,
              color: Cartoon.ink.withValues(alpha: 0.78),
            ),
          ),
          if (state.canReservePass) ...[
            const SizedBox(height: 6),
            Tooltip(
              message: l10n.mtReservePassHint,
              child: gameButton(
                state.reservedPass ? l10n.mtReservePassed : l10n.mtReservePass,
                () => game.mightyReservePass(),
                color: state.reservedPass ? Cartoon.green : Cartoon.blue,
                height: 40,
                size: TypeScale.bodyLarge,
                hPad: 16,
              ),
            ),
          ],
        ],
      );
    }

    final currentBidPoints = (state.currentBid['points'] as num?)?.toInt() ?? 0;
    final currentBidSuit = state.currentBid['suit'] as String?;
    final modeMin = state.mode == '6p' ? 14 : 13;
    final canBidSamePoints =
        currentBidSuit != null &&
        currentBidSuit != 'no_trump' &&
        _bidSuit == 'no_trump';
    final minBid = canBidSamePoints
        ? currentBidPoints.clamp(modeMin, 20)
        : (currentBidPoints + 1).clamp(modeMin, 20);
    if (_bidPoints < minBid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _bidPoints = minBid);
      });
    }

    int minBidFor(String suit) {
      if (currentBidPoints == 0) return modeMin;
      final raw =
          (suit == 'no_trump' &&
              currentBidSuit != null &&
              currentBidSuit != 'no_trump')
          ? currentBidPoints
          : currentBidPoints + 1;
      return raw < modeMin ? modeMin : raw;
    }

    bool suitAvailable(String suit) => minBidFor(suit) <= 20;

    void selectSuit(String suit) {
      final needed = minBidFor(suit);
      if (needed > 20) return;
      setState(() {
        if (suit == 'no_trump') {
          _bidPoints = needed;
        } else if (_bidPoints < needed) {
          _bidPoints = needed;
        }
        _bidSuit = suit;
      });
    }

    final isTrueCeiling =
        currentBidPoints >= 20 && currentBidSuit == 'no_trump';
    final canTieWithNT =
        currentBidPoints >= 20 &&
        currentBidSuit != null &&
        currentBidSuit != 'no_trump' &&
        _bidSuit == 'no_trump';
    final canBid = !isTrueCeiling && (currentBidPoints < 20 || canTieWithNT);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              L10n.of(context).mtPoints,
              style: Cartoon.text(size: TypeScale.body),
            ),
            if (minBid >= 20)
              const Spacer()
            else
              Expanded(
                child: Slider(
                  value: _bidPoints.toDouble().clamp(minBid.toDouble(), 20),
                  min: minBid.toDouble(),
                  max: 20,
                  divisions: 20 - minBid,
                  label: '${_bidPoints.clamp(minBid, 20)}',
                  onChanged: (v) => setState(() => _bidPoints = v.toInt()),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: gamePillDecoration(
                radius: 10,
                color: _bidAccentColor(_bidSuit),
              ),
              child: Text(
                '${_bidPoints.clamp(minBid, 20)}',
                style: Cartoon.text(size: TypeScale.title, color: Colors.white),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildSuitChip(
              'spade',
              '\u2660',
              Cartoon.onSurface(const Color(0xFF2B2B2B)),
              enabled: suitAvailable('spade'),
              onTap: () => selectSuit('spade'),
            ),
            _buildSuitChip(
              'diamond',
              '\u2666',
              const Color(0xFF6FB6E5),
              enabled: suitAvailable('diamond'),
              onTap: () => selectSuit('diamond'),
            ),
            _buildSuitChip(
              'heart',
              '\u2665',
              Cartoon.onSurface(const Color(0xFFD24B4B)),
              enabled: suitAvailable('heart'),
              onTap: () => selectSuit('heart'),
            ),
            _buildSuitChip(
              'club',
              '\u2663',
              Cartoon.onSurface(const Color(0xFF4BAA6A)),
              enabled: suitAvailable('club'),
              onTap: () => selectSuit('club'),
            ),
            _buildSuitChip(
              'no_trump',
              'NT',
              Cartoon.onSurface(const Color(0xFF7B1FA2)),
              enabled: suitAvailable('no_trump'),
              onTap: () => selectSuit('no_trump'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            gameButton(
              L10n.of(context).mtBidPoints(_bidPoints),
              canBid ? () => game.mightySubmitBid(_bidPoints, _bidSuit) : null,
              color: _bidAccentColor(_bidSuit),
              height: 44,
              size: TypeScale.bodyLarge,
              hPad: 18,
            ),
            gameButton(
              L10n.of(context).mtPass,
              () => game.mightyPass(),
              color: Cartoon.onSurface(const Color(0xFF9A8F86)),
              height: 44,
              size: TypeScale.bodyLarge,
              hPad: 18,
            ),
            if (state.canDeclareDealMiss)
              gameButton(
                L10n.of(context).mtDealMiss,
                () => _confirmDealMiss(game),
                color: Cartoon.red,
                height: 44,
                size: TypeScale.bodyLarge,
                hPad: 18,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCompactKillPanel(MightyGameStateData state, GameService game) {
    final l10n = L10n.of(context);
    final ownHand = state.myCards.toSet();
    const suits = ['spade', 'diamond', 'heart', 'club'];
    const ranks = [
      'A',
      'K',
      'Q',
      'J',
      '10',
      '9',
      '8',
      '7',
      '6',
      '5',
      '4',
      '3',
      '2',
    ];

    // Non-declarer players: show the "declarer is choosing a kill" note above
    // the hand (spectators see it in the centre trick box instead).
    if (!state.isMyTurn) {
      final declarerName =
          state.players
              .where((p) => p.id == state.declarer)
              .map((p) => p.name)
              .firstOrNull ??
          '...';
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: gamePillDecoration(radius: 18),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                l10n.mtKillPhaseWait(declarerName),
                textAlign: TextAlign.center,
                style: Cartoon.text(size: TypeScale.bodyLarge),
              ),
            ),
            if (_remainingSeconds > 0) ...[
              const SizedBox(width: 8),
              Text(
                '${_remainingSeconds}s',
                style: Cartoon.text(
                  size: TypeScale.body,
                  color: _remainingSeconds <= 5
                      ? Cartoon.red
                      : Cartoon.ink.withValues(alpha: 0.78),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: gamePillDecoration(radius: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.gps_fixed_rounded, size: 18, color: Cartoon.red),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.mtKillPhasePrompt,
                  style: Cartoon.text(
                    size: TypeScale.bodyLarge,
                    color: Cartoon.red,
                  ),
                ),
              ),
              if (_remainingSeconds > 0)
                Text(
                  '${_remainingSeconds}s',
                  style: Cartoon.text(
                    size: TypeScale.body,
                    color: _remainingSeconds <= 5
                        ? Cartoon.red
                        : Cartoon.ink.withValues(alpha: 0.78),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildKillCardChip(ownHand, 'mighty_joker'),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final suit in suits) ...[
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _killSuitTab = suit),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration:
                          gamePillDecoration(
                            radius: 12,
                            color: _killSuitTab == suit
                                ? Color.lerp(
                                    PlayingCard.suitColors[suit] ?? Cartoon.ink,
                                    Cartoon.paper,
                                    0.78,
                                  )
                                : Cartoon.cream,
                          ).copyWith(
                            border: Border.all(
                              color: _killSuitTab == suit
                                  ? (PlayingCard.suitColors[suit] ??
                                        Cartoon.ink)
                                  : Cartoon.ink.withValues(alpha: 0.4),
                              width: _killSuitTab == suit ? 2.8 : 1.8,
                            ),
                          ),
                      child: Center(child: SuitIcon(suit: suit, size: 20)),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final rank in ranks)
                _buildKillCardChip(ownHand, 'mighty_${_killSuitTab}_$rank'),
            ],
          ),
          const SizedBox(height: 10),
          gameButton(
            l10n.mtKillConfirm,
            _selectedKillCard == null
                ? null
                : () {
                    game.mightyDeclareKill(_selectedKillCard!);
                    setState(() => _selectedKillCard = null);
                  },
            color: Cartoon.red,
            height: 46,
            size: TypeScale.title,
            expand: true,
          ),
        ],
      ),
    );
  }

  /// Geometry the hand will lay itself out with, for a given box width and
  /// card count.
  ///
  /// Pulled out of the builder because the board has to reserve the hand's
  /// height BEFORE the hand exists (see _handReserveFor). The two used to
  /// disagree: the reserve was a flat 230 while this grew with the viewport,
  /// so on a wide window a two-row hand ran ~50px under the board, and a
  /// one-row hand left the same amount as dead space the seats never claimed.
  ({int rows, double cardWidth, double cardHeight, double cardPadding})
  _mightyHandGeometry(double boxWidth, int cardCount, {int playerCount = 4}) {
    final availableWidth = boxWidth - 24;
    final cardPadding = cardCount >= 8 ? 1.5 : 3.0;

    // Phone-sized caps: on a browser window the ten-card hand stayed small
    // however much room there was. Grow with the viewport against the same
    // 400pt design width the other boards use, web only.
    final media = MediaQuery.of(context);
    // 1.3, not 1.6 — see the Tichu board: 1.6 made every screen look
    // like a zoomed-in phone rather than a desktop layout.
    final scale = kIsWeb
        ? (media.size.shortestSide / 400).clamp(1.0, 1.3)
        : 1.0;
    final maxCardWidth = 50.0 * scale;

    // One row while the cards can stay full size; two the moment a single
    // line would force them to shrink. The card keeps a 1:1.4 ratio, so
    // narrower cards are also shorter — a hand that has to shrink to fit
    // one line reads worse than the same cards at full size over two.
    //
    // An earlier attempt allowed 60% of full size here, which on any
    // desktop window meant the hand never split at all.
    final oneRowWidth =
        (availableWidth - cardCount * cardPadding * 2) / cardCount;
    final perRow = (cardCount <= 7 || oneRowWidth >= maxCardWidth)
        ? cardCount
        : (cardCount / 2).ceil();
    final totalPadding = perRow * cardPadding * 2;
    var cardWidth = ((availableWidth - totalPadding) / perRow).clamp(
      0.0,
      maxCardWidth,
    );
    var cardHeight = (cardWidth * 1.4).clamp(50.0 * scale, 70.0 * scale);

    // 좌석 링과 하단 손패의 세로 배분: 화면 높이 대비 비율을 상한으로
    // 두는데, 5인 게임은 위쪽 좌석이 한 줄 더 커지는 대신 하단은 조금
    // 더 눌러줘야 전체 여백이 균형이 맞는다.
    final rows = perRow >= cardCount ? 1 : 2;
    final heightRatio = playerCount >= 5 ? 0.21 : 0.235;
    final maxCardHeight = (media.size.height * heightRatio) / rows;
    if (cardHeight > maxCardHeight) {
      cardHeight = maxCardHeight;
      cardWidth = cardHeight / 1.4;
    }
    return (
      rows: rows,
      cardWidth: cardWidth,
      cardHeight: cardHeight,
      cardPadding: cardPadding,
    );
  }

  Widget _buildHandRows(
    List<String> cards, {
    required Set<String> legalCards,
    required bool isPlaying,
    required bool isKitty,
    MightyGameStateData? state,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final geom = _mightyHandGeometry(
          constraints.maxWidth,
          cards.length,
          playerCount: state?.players.length ?? 4,
        );
        final cardPadding = geom.cardPadding;
        final cardWidth = geom.cardWidth;
        final cardHeight = geom.cardHeight;
        final perRow = geom.rows == 1
            ? cards.length
            : (cards.length / 2).ceil();

        Widget buildCard(String cardId) {
          final isLegal =
              !isPlaying || legalCards.isEmpty || legalCards.contains(cardId);
          // Kitty: block mighty, joker, and friend card from discard
          final isKittyBlocked = isKitty && _isKittyBlockedCard(cardId, state);
          final isSelected = isPlaying
              ? _selectedCard == cardId
              : isKitty
              ? _discardSelection.contains(cardId)
              : false;

          // Trump / mighty / joker-call previews. After bidding these come
          // straight from state; during bidding we derive them from the
          // current top bid's suit so the hand updates live.
          //   mighty     : trump=='spade' → ♦A, else → ♠A
          //   jokerCall  : trump=='club'  → ♠3, else → ♣3 (default; once
          //                bidding finishes, server-published value wins)
          String? effectiveTrump = state?.trumpSuit;
          String? effectiveMighty = state?.mightyCard;
          String? effectiveJokerCall = state?.jokerCallCard;
          if (state != null && state.phase == 'bidding') {
            final bidSuit = state.currentBid['suit'];
            if (bidSuit is String && bidSuit.isNotEmpty) {
              effectiveTrump = bidSuit;
              effectiveMighty = bidSuit == 'spade'
                  ? 'mighty_diamond_A'
                  : 'mighty_spade_A';
              // Joker-call only fires in suited bidding — skip the preview
              // in NT so the badge doesn't suggest a power that won't apply.
              effectiveJokerCall = bidSuit == 'no_trump'
                  ? null
                  : (bidSuit == 'club' ? 'mighty_spade_3' : 'mighty_club_3');
            }
          }

          // Badge: mighty card, joker call card, friend card, or kitty card
          final isMightyCard =
              effectiveMighty != null && cardId == effectiveMighty;
          final isJokerCallCard =
              !isMightyCard &&
              effectiveJokerCall != null &&
              cardId == effectiveJokerCall;
          final isFriendCard =
              !isMightyCard &&
              !isJokerCallCard &&
              state?.friendCard != null &&
              cardId == state!.friendCard;
          // Mark kitty (바닥) cards whenever we're viewing them during the
          // exchange — including spectators/other players, not just the
          // declarer (isKitty requires it to be my turn).
          final isKittyCard =
              !isMightyCard &&
              !isJokerCallCard &&
              !isFriendCard &&
              state?.phase == 'kitty_exchange' &&
              (state?.kittyCards.contains(cardId) ?? false);
          // Post-kill/suicide: cards received via redistribution get the move_up badge
          // for the receiving player (similar to declarer's kitty-pickup highlight).
          final isRedistCard =
              !isMightyCard &&
              !isJokerCallCard &&
              !isFriendCard &&
              !isKittyCard &&
              (state?.newlyReceivedCards.contains(cardId) ?? false);
          // Trump suit border.
          Color? trumpBorder;
          if (effectiveTrump != null && effectiveTrump != 'no_trump') {
            final cardSuit = _getCardSuit(cardId);
            if (cardSuit == effectiveTrump) {
              trumpBorder = PlayingCard.suitColors[cardSuit];
            }
          }

          return GestureDetector(
            onTap: () {
              setState(() {
                if (isPlaying) {
                  if (!isLegal) return;
                  _selectedCard = _selectedCard == cardId ? null : cardId;
                  // Joker suit is not pre-selected — the player must choose
                  // explicitly before they are allowed to lead the joker.
                  if (_selectedCard == 'mighty_joker') {
                    _jokerSuitChoice = null;
                  }
                } else if (isKitty) {
                  if (isKittyBlocked) return;
                  if (_discardSelection.contains(cardId)) {
                    _discardSelection.remove(cardId);
                  } else if (_discardSelection.length < 3) {
                    _discardSelection.add(cardId);
                  }
                }
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              child: Opacity(
                opacity: (isLegal && !isKittyBlocked) ? 1.0 : 0.4,
                child: Container(
                  color: Colors.transparent,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: cardPadding),
                    child: PlayingCard(
                      cardId: _displayCardId(cardId),
                      width: cardWidth,
                      height: cardHeight,
                      isSelected: isSelected,
                      isInteractive: false,
                      badgeIcon: isMightyCard
                          ? Icons.star
                          : isJokerCallCard
                          ? Icons.gps_fixed
                          : isFriendCard
                          ? Icons.people
                          : isKittyCard
                          ? Icons.move_up
                          : isRedistCard
                          ? Icons.move_up
                          : null,
                      badgeColor: isMightyCard
                          ? const Color(0xFFFFB300)
                          : isJokerCallCard
                          ? Cartoon.onSurface(const Color(0xFFE53935))
                          : isFriendCard
                          ? Cartoon.onSurface(const Color(0xFF4CAF50))
                          : isKittyCard
                          ? Cartoon.onSurface(const Color(0xFF7B1FA2))
                          : isRedistCard
                          ? Cartoon.onSurface(const Color(0xFF7B1FA2))
                          : null,
                      borderColor: trumpBorder,
                      tintColor: trumpBorder == null ? null : _trumpCardTint,
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        // Single row whenever perRow covers the whole hand. This used to test
        // `cards.length <= 7` on its own, so perRow only ever influenced the
        // card width and the split stayed at seven no matter how much room
        // there was — the two had to agree, or widening the window made the
        // cards bigger and still cut them in half.
        if (perRow >= cards.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: cards.map(buildCard).toList(),
            ),
          );
        }

        final half = perRow;
        final firstRow = cards.take(half).toList();
        final secondRow = cards.skip(half).toList();

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: firstRow.map(buildCard).toList(),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: secondRow.map(buildCard).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 조커 무늬·조커콜 같은 작은 선택 칩: 고르면 색이 차고 테두리가 진해진다.
  Widget _choiceChip({
    required Widget child,
    required bool selected,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return CartoonPressable(
      scale: 0.92,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration:
            gamePillDecoration(
              radius: 12,
              color: selected ? Cartoon.tint(accent, 0.72) : Cartoon.cream,
            ).copyWith(
              border: Border.all(
                color: selected ? accent : Cartoon.ink.withValues(alpha: 0.35),
                width: selected ? 2.6 : 1.8,
              ),
            ),
        child: child,
      ),
    );
  }

  Widget _buildJokerSuitSelector() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            L10n.of(context).mtJokerSuit,
            style: Cartoon.text(size: TypeScale.body),
          ),
          const SizedBox(width: 4),
          ...[
            ('spade', Cartoon.onSurface(const Color(0xFF2B2B2B))),
            ('diamond', const Color(0xFF6FB6E5)),
            ('heart', Cartoon.onSurface(const Color(0xFFD24B4B))),
            ('club', Cartoon.onSurface(const Color(0xFF4BAA6A))),
          ].map((e) {
            return _choiceChip(
              selected: _jokerSuitChoice == e.$1,
              accent: e.$2,
              onTap: () => setState(() => _jokerSuitChoice = e.$1),
              child: SuitIcon(suit: e.$1, size: 20, color: e.$2),
            );
          }),
        ],
      ),
    );
  }

  // ── Round End ──
  Widget _buildRoundEndUI(MightyGameStateData state) {
    final result = state.roundResult;
    final success = result?['success'] == true;
    Widget head(String t, {double w = 48}) => SizedBox(
      width: w,
      child: Text(
        t,
        textAlign: TextAlign.right,
        overflow: TextOverflow.ellipsis,
        style: Cartoon.text(
          size: TypeScale.caption,
          color: Cartoon.ink.withValues(alpha: 0.78),
        ),
      ),
    );
    return CartoonEntrance(
      from: const Offset(0, 28),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        margin: const EdgeInsets.all(16),
        decoration: Cartoon.panelDecoration(radius: 26, shadowOffset: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: gamePillDecoration(radius: 16, color: Cartoon.yellow),
              child: Text(
                L10n.of(context).mtRoundResult(state.round),
                style: Cartoon.text(
                  size: TypeScale.title,
                  color: Cartoon.inkOn(Cartoon.yellow),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (result != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 5,
                ),
                decoration: gamePillDecoration(
                  radius: 14,
                  color: success ? Cartoon.green : Cartoon.red,
                ),
                child: Text(
                  success
                      ? L10n.of(
                          context,
                        ).mtDeclarerWins(result['declarerPoints'])
                      : L10n.of(
                          context,
                        ).mtDeclarerFails(result['declarerPoints']),
                  style: Cartoon.text(
                    size: TypeScale.bodyLarge,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Container(
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: Cartoon.ink.withValues(alpha: 0.15),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  const Expanded(child: SizedBox()),
                  head(L10n.of(context).llRound),
                  head(L10n.of(context).mtTotal, w: 56),
                ],
              ),
            ),
            ...state.players.map((p) {
              final roundScore = (result?['scores']?[p.id] as num?)?.toInt();
              final totalScore = state.scores[p.id] ?? 0;
              final isDeclarer = p.id == state.declarer;
              final isSelf = p.position == 'self';
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                margin: const EdgeInsets.only(bottom: 2),
                decoration: BoxDecoration(
                  color: isSelf ? Cartoon.cream : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      child: isDeclarer
                          ? const Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: Cartoon.orange,
                            )
                          : null,
                    ),
                    Expanded(
                      child: Text(
                        p.name,
                        overflow: TextOverflow.ellipsis,
                        style: Cartoon.userText(
                          size: TypeScale.body,
                          weight: isSelf ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(
                        roundScore == null ? '' : '$roundScore',
                        textAlign: TextAlign.right,
                        style: Cartoon.text(
                          size: TypeScale.bodyLarge,
                          color: (roundScore ?? 0) < 0
                              ? Cartoon.red
                              : Cartoon.ink,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 56,
                      child: Text(
                        '$totalScore',
                        textAlign: TextAlign.right,
                        style: Cartoon.text(
                          size: TypeScale.title,
                          color: totalScore < 0 ? Cartoon.red : Cartoon.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
            Text(
              L10n.of(context).mtNextRound,
              style: Cartoon.text(
                size: TypeScale.body,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Game End ──
  Widget _buildGameEndUI(MightyGameStateData state, GameService game) {
    final l10n = L10n.of(context);
    int scoreOf(MightyPlayer p) => state.scores[p.id] ?? 0;
    final sorted = List<MightyPlayer>.from(state.players)
      ..sort((a, b) => scoreOf(b).compareTo(scoreOf(a)));
    const size = 34.0;

    return ScenicResult(
      title: l10n.mtGameOver,
      gameOver: true,
      won: sorted.isNotEmpty && sorted.first.id == game.playerId,
      rows: [
        for (final (i, p) in sorted.indexed)
          ResultRow(
            name: p.name,
            mine: p.id == game.playerId,
            rankLabel: l10n.gameFinishRank(i + 1),
            score: '${scoreOf(p)}',
            avatar: ProfileAvatar(
              photoUrl: game.blockedUsers.contains(p.name)
                  ? null
                  : game.resolvePhotoUrl(p.photoUrl),
              size: size,
              borderRadius: size / 2,
              blocked: game.blockedUsers.contains(p.name),
              fallback: p.isBot
                  ? BotAvatar(size: size, name: p.name)
                  : const DefaultAvatar(size: size),
            ),
          ),
      ],
      footer: _gameEndCountdown > 0
          ? l10n.mtReturningIn(_gameEndCountdown)
          : l10n.mtReturningToRoom,
    );
  }

  // ── Card View Request Popup ──
  Widget _buildCardViewRequestPopup(GameService game) {
    final request = game.firstIncomingCardViewRequest;
    if (request == null) return const SizedBox.shrink();
    final spectatorNickname =
        request['spectatorNickname'] ?? L10n.of(context).gameSpectator;
    final spectatorId = request['spectatorId'] ?? '';

    return Positioned(
      top: 60,
      left: 20,
      right: 20,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: Cartoon.panelDecoration(radius: 22, shadowOffset: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.visibility_rounded, color: Cartoon.blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    L10n.of(context).gameCardViewRequest(spectatorNickname),
                    style: Cartoon.userText(size: TypeScale.bodyLarge),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: gameButton(
                    L10n.of(context).gameReject,
                    () => game.respondCardViewRequest(spectatorId, false),
                    color: Cartoon.red,
                    height: 44,
                    size: TypeScale.bodyLarge,
                    expand: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: gameButton(
                    L10n.of(context).gameAllow,
                    () => game.respondCardViewRequest(spectatorId, true),
                    color: Cartoon.blue,
                    height: 44,
                    size: TypeScale.bodyLarge,
                    expand: true,
                  ),
                ),
              ],
            ),
            // Always-allow / always-deny moved to app settings + the
            // eye-icon viewers panel since it's a per-account policy
            // about "my cards", not a per-request choice.
          ],
        ),
      ),
    );
  }

  // ── Error Banner ──
  Widget _buildTimeoutResetChip(GameService game) {
    return CartoonPressable(
      scale: 0.94,
      onTap: () => game.resetTimeout(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: gamePillDecoration(radius: 14, color: Cartoon.yellow),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer_off_rounded, size: 16, color: Cartoon.ink),
            const SizedBox(width: 5),
            Text(
              '${game.myTimeoutCount}/3',
              style: Cartoon.text(
                size: TypeScale.body,
                color: Cartoon.inkOn(Cartoon.yellow),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              L10n.of(context).gameReset,
              style: Cartoon.text(
                size: TypeScale.caption,
                color: Cartoon.inkOn(Cartoon.yellow),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeoutBanner(String playerName) {
    return Positioned(
      bottom: 240,
      left: 20,
      right: 20,
      child: GameNoticeBar(
        icon: Icons.timer_off_rounded,
        color: Cartoon.yellow,
        text: L10n.of(context).gameTimeout(playerName),
      ),
    );
  }

  Widget _buildDesertionBanner(String playerName, String reason) {
    return Positioned(
      bottom: 240,
      left: 20,
      right: 20,
      child: GameNoticeBar(
        icon: Icons.person_off_rounded,
        text: reason == 'timeout'
            ? L10n.of(context).gameDesertionTimeout(playerName)
            : L10n.of(context).gameDesertionLeave(playerName),
      ),
    );
  }

  /// 공개 연출 팝업의 제목 알약: 색 바탕 + 진한 테두리 + 아이콘 + 흰 글자.
  Widget _revealTitle(
    IconData icon,
    String text,
    Color color, {
    double ts = 1,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: gamePillDecoration(radius: 18, color: color),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22 * ts, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: Cartoon.text(
                size: TypeScale.title * ts,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _revealHint(String text, {double ts = 1}) => Text(
    text,
    style: Cartoon.text(
      size: TypeScale.caption * ts,
      color: Cartoon.ink.withValues(alpha: 0.78),
    ),
  );

  Widget _buildDealMissRevealOverlay(MightyDealMissEvent event) {
    final l10n = L10n.of(context);
    return Positioned.fill(
      child: GestureDetector(
        onTap: () => setState(() {
          _dismissedDealMissKey = '${event.round}-${event.playerId}';
        }),
        behavior: HitTestBehavior.opaque,
        child: Container(
          color: Colors.black.withValues(alpha: 0.45),
          alignment: Alignment.center,
          child: CartoonEntrance(
            key: ValueKey('dm-${event.round}-${event.playerId}'),
            from: const Offset(0, 20),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              decoration: Cartoon.panelDecoration(radius: 26, shadowOffset: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _revealTitle(
                    Icons.warning_amber_rounded,
                    l10n.mtDealMiss,
                    Cartoon.red,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.mtDealMissReveal(
                      event.playerName,
                      _formatHandScore(event.handScore),
                    ),
                    textAlign: TextAlign.center,
                    style: Cartoon.userText(size: TypeScale.bodyLarge),
                  ),
                  const SizedBox(height: 12),
                  _buildDealMissCardRows(event.cards),
                  const SizedBox(height: 10),
                  _revealHint(l10n.mtDealMissTapToClose),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatHandScore(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(1);
  }

  /// Full-screen overlay shown to everyone when a player successfully
  /// declares 세팅. Reveals the declarer's hand + who they are + a close
  /// prompt. Dismissed by tapping; keyed on round+playerId so a later
  /// round's reveal re-shows even if the prior key matches.
  /// Board scale for overlays and dialogs, matching the hand and seats.
  ///
  /// Capped at 1.0 off the web so the app is untouched; on a browser the
  /// panels were drawn at phone sizes in the middle of a large window.
  double get _webScale => kIsWeb
      ? (MediaQuery.of(context).size.shortestSide / 400).clamp(1.0, 1.3)
      : 1.0;

  /// Text/chrome scale: half of _webScale's excess. Growing labels at the same
  /// rate as the cards is what made these panels look oversized on a browser.
  double get _webTextScale => 1 + (_webScale - 1) * 0.5;

  Widget _buildSettingRevealOverlay(
    MightySettingEvent event, {
    String? trumpSuit,
  }) {
    final l10n = L10n.of(context);
    final s = _webScale;
    // Labels grow at half the card rate — see _webTextScale.
    final ts = _webTextScale;
    // SizedBox.expand (not Positioned.fill) so this can be returned from a
    // Consumer placed at the top of the body Stack — above the round-result
    // overlay — without needing to be a direct Stack child.
    return SizedBox.expand(
      child: GestureDetector(
        onTap: () => setState(() {
          _dismissedSettingKey = '${event.round}-${event.playerId}';
        }),
        behavior: HitTestBehavior.opaque,
        child: Container(
          color: Colors.black.withValues(alpha: 0.5),
          alignment: Alignment.center,
          child: CartoonEntrance(
            key: ValueKey('set-${event.round}-${event.playerId}'),
            from: const Offset(0, 20),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                ConstrainedBox(
                  // Without a ceiling the box grows with its widest row, so on
                  // a wide window it ran from edge to edge for one line.
                  constraints: BoxConstraints(maxWidth: 460 * s),
                  child: Container(
                    margin: EdgeInsets.symmetric(horizontal: 16 * s),
                    padding: EdgeInsets.fromLTRB(
                      18 * s,
                      16 * s,
                      18 * s,
                      14 * s,
                    ),
                    decoration: Cartoon.panelDecoration(
                      color: Cartoon.surface(const Color(0xFFFFF6D0)),
                      radius: 26,
                      shadowOffset: 4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _revealTitle(
                          Icons.emoji_events_rounded,
                          l10n.mtSettingRevealTitle,
                          Cartoon.orange,
                          ts: ts,
                        ),
                        SizedBox(height: 10 * s),
                        Text(
                          l10n.mtSettingRevealBody(event.playerName),
                          textAlign: TextAlign.center,
                          style: Cartoon.userText(
                            size: TypeScale.bodyLarge * ts,
                          ),
                        ),
                        SizedBox(height: 12 * s),
                        _buildDealMissCardRows(
                          event.cards,
                          splitAt: 6,
                          trumpSuit: trumpSuit,
                        ),
                        SizedBox(height: 10 * s),
                        _revealHint(l10n.mtSettingTapToClose, ts: ts),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: CartoonConfetti(
                    key: ValueKey('set-fx-${event.round}-${event.playerId}'),
                    seed: 11,
                    count: 40,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContractChangeBanner(_ContractChangeInfo info) {
    final l10n = L10n.of(context);
    Widget suitChip(String suit) {
      if (suit == 'no_trump') {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: gamePillDecoration(
            radius: 8,
            color: Cartoon.surface(const Color(0xFFF3E5F5)),
          ),
          child: Text(
            'NT',
            style: Cartoon.text(
              size: TypeScale.bodyLarge,
              color: Cartoon.onSurface(const Color(0xFF7B1FA2)),
            ),
          ),
        );
      }
      final color = PlayingCard.suitColors[suit] ?? Cartoon.ink;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: gamePillDecoration(radius: 8, color: Colors.white),
        child: SuitIcon(suit: suit, size: 17, color: color),
      );
    }

    final rows = <Widget>[];
    if (info.oldTrump != null && info.newTrump != null) {
      rows.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.mtChangeTrump, style: Cartoon.text(size: TypeScale.body)),
            const SizedBox(width: 8),
            suitChip(info.oldTrump!),
            const SizedBox(width: 6),
            Icon(Icons.arrow_forward_rounded, size: 18, color: Cartoon.ink),
            const SizedBox(width: 6),
            suitChip(info.newTrump!),
          ],
        ),
      );
    }
    if (info.oldBid != null && info.newBid != null) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.trending_up_rounded, size: 18, color: Cartoon.red),
            const SizedBox(width: 6),
            Text(
              '${info.oldBid}',
              style: Cartoon.text(
                size: TypeScale.bodyLarge,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.arrow_forward_rounded, size: 18, color: Cartoon.ink),
            const SizedBox(width: 6),
            Text(
              '${info.newBid}',
              style: Cartoon.text(size: TypeScale.title, color: Cartoon.red),
            ),
          ],
        ),
      );
    }
    if (rows.isEmpty) return const SizedBox.shrink();

    return Positioned(
      top: 68,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: CartoonEntrance(
            from: const Offset(0, -14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: Cartoon.panelDecoration(
                color: Cartoon.myTurn,
                radius: 18,
                shadowOffset: 3,
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: rows),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettingButton(GameService game) {
    return CartoonPressable(
      scale: 0.94,
      onTap: () => _confirmSetting(game),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: gamePillDecoration(radius: 12, color: Cartoon.orange),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.emoji_events_rounded,
              size: 15,
              color: Colors.white,
            ),
            const SizedBox(width: 5),
            Text(
              L10n.of(context).mtSetting,
              style: Cartoon.text(size: TypeScale.caption, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSetting(GameService game) async {
    final l10n = L10n.of(context);
    final ok = await _confirmBidAction(
      title: l10n.mtSettingConfirmTitle,
      body: Text(l10n.mtSettingConfirmBody),
    );
    if (ok) game.mightyDeclareSetting();
  }

  Widget _buildPrevTrickButton(MightyGameStateData state) {
    return CartoonPressable(
      scale: 0.94,
      onTap: () => _showPrevTrickDialog(state),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: gamePillDecoration(radius: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.history_rounded, size: 15, color: Cartoon.blue),
            const SizedBox(width: 5),
            Text(
              L10n.of(context).mtPrevTrick,
              style: Cartoon.text(
                size: TypeScale.caption,
                color: Cartoon.inkOn(Cartoon.blue),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _prevTrickDot(Color color, IconData icon) => Container(
    width: 18,
    height: 18,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xFF3B2A20), width: 1.5),
    ),
    child: Icon(icon, size: 11, color: Colors.white),
  );

  Future<void> _showPrevTrickDialog(MightyGameStateData state) async {
    if (state.tricks.isEmpty) return;
    final prev = state.tricks.last;
    final l10n = L10n.of(context);
    final winnerName = state.players
        .firstWhere(
          (p) => p.id == prev.winner,
          orElse: () => MightyPlayer(id: prev.winner, name: prev.winner),
        )
        .name;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: Cartoon.ink, width: 2.5),
        ),
        surfaceTintColor: Colors.transparent,
        backgroundColor: Cartoon.paper,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.history_rounded,
                    size: 20,
                    color: Cartoon.blue,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l10n.mtPrevTrickTitle(state.tricks.length),
                    style: Cartoon.text(size: TypeScale.title),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 5장이면 폭이 다이얼로그 안쪽(244px)에 빠듯해 1px 넘쳤다.
              // 모자랄 때만 줄어들게 한다.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0; i < prev.cards.length; i++) ...[
                      if (i > 0) const SizedBox(width: 3),
                      Builder(
                        builder: (_) {
                          final play = prev.cards[i];
                          final isWinner = play.playerId == prev.winner;
                          final isMighty = play.cardId == state.mightyCard;
                          final isCallLead =
                              i == 0 &&
                              state.jokerCallCard != null &&
                              play.cardId == state.jokerCallCard;
                          final isTrumpCard =
                              state.trumpSuit != null &&
                              state.trumpSuit != 'no_trump' &&
                              _getCardSuit(play.cardId) == state.trumpSuit;
                          final name = state.players
                              .firstWhere(
                                (p) => p.id == play.playerId,
                                orElse: () => MightyPlayer(
                                  id: play.playerId,
                                  name: play.playerId,
                                ),
                              )
                              .name;
                          // 이긴 카드: 카드 자체 테두리를 주황으로 + 왕관 뱃지,
                          // 이름은 주황 알약. 진 카드는 살짝 흐리게.
                          return Opacity(
                            opacity: isWinner ? 1.0 : 0.72,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    4,
                                    4,
                                    0,
                                  ),
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      PlayingCard(
                                        cardId: _displayCardId(play.cardId),
                                        width: 38,
                                        height: 54,
                                        isInteractive: false,
                                        // 이긴 카드는 주황, 아니면 기루다 카드만 문양색 테두리.
                                        borderColor: isWinner
                                            ? Cartoon.orange
                                            : (isTrumpCard
                                                  ? PlayingCard.suitColors[state
                                                        .trumpSuit]
                                                  : null),
                                        tintColor: isTrumpCard
                                            ? _trumpCardTint
                                            : null,
                                        // 낸 패 화면과 같은 특수 카드 뱃지(오른쪽 위):
                                        // 마이티는 별, 조커콜 카드를 리드로 냈으면 조준.
                                        badgeIcon: isMighty
                                            ? Icons.star
                                            : isCallLead
                                            ? Icons.gps_fixed
                                            : null,
                                        badgeColor: isMighty
                                            ? const Color(0xFFFFB300)
                                            : isCallLead
                                            ? Cartoon.onSurface(
                                                const Color(0xFFE53935),
                                              )
                                            : null,
                                      ),
                                      // 이긴 카드: 왼쪽 위 트로피.
                                      if (isWinner)
                                        Positioned(
                                          left: -4,
                                          top: -4,
                                          child: _prevTrickDot(
                                            Cartoon.orange,
                                            Icons.emoji_events_rounded,
                                          ),
                                        ),
                                      // 리드(선) 표시: 왼쪽 아래 알약.
                                      if (i == 0)
                                        Positioned(
                                          left: -4,
                                          bottom: -3,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Cartoon.blue,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: const Color(0xFF3B2A20),
                                                width: 1.2,
                                              ),
                                            ),
                                            child: Text(
                                              l10n.mtLead,
                                              style: Cartoon.text(
                                                size: TypeScale.caption,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  width: 46,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 1,
                                  ),
                                  decoration: isWinner
                                      ? BoxDecoration(
                                          color: Cartoon.orange,
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                        )
                                      : null,
                                  child: Text(
                                    name,
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                    style: Cartoon.userText(
                                      size: TypeScale.caption,
                                      weight: isWinner
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                      color: isWinner
                                          ? Cartoon.inkOn(Cartoon.orange)
                                          : Cartoon.ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.mtPrevTrickWinner(winnerName),
                style: Cartoon.userText(size: TypeScale.body),
              ),
              const SizedBox(height: 12),
              gameButton(
                l10n.commonClose,
                () => Navigator.of(ctx).pop(),
                height: 42,
                size: TypeScale.bodyLarge,
                expand: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Render a small hand-preview. When [splitAt] is null or below the hand
  /// size, cards are laid out on a single row; otherwise they're split into
  /// two equal(ish) rows. Deal-miss always splits (full hand ≥ 8 cards is
  /// awkward in one row), while the setting reveal only splits past the
  /// ≥ 5-card threshold.
  Widget _buildDealMissCardRows(
    List<String> cards, {
    int? splitAt = 1,
    String? trumpSuit,
  }) {
    final highlightTrump = trumpSuit != null && trumpSuit != 'no_trump';
    Widget buildRow(List<String> ids) {
      final tiles = <Widget>[];
      for (int i = 0; i < ids.length; i++) {
        if (i > 0) tiles.add(SizedBox(width: 4 * _webScale));
        final id = ids[i];
        Widget card = PlayingCard(
          cardId: _displayCardId(id),
          width: 38 * _webScale,
          height: 54 * _webScale,
          isInteractive: false,
          tintColor: highlightTrump && _getCardSuit(id) == trumpSuit
              ? _trumpCardTint
              : null,
        );
        // Frame trump-suit cards so the 기루다 holdings stand out. Match the
        // PlayingCard corner radius ((w/48*14).clamp(4,14); w=38 → ~11) so the
        // border hugs the rounded card corners instead of cutting inside them.
        if (highlightTrump && _getCardSuit(id) == trumpSuit) {
          card = Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: _bidAccentColor(trumpSuit), width: 2.5),
            ),
            child: card,
          );
        }
        tiles.add(card);
      }
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: tiles,
      );
    }

    if (splitAt == null || cards.length < splitAt) {
      return buildRow(cards);
    }
    final splitIndex = (cards.length / 2).ceil();
    final row1 = cards.take(splitIndex).toList();
    final row2 = cards.skip(splitIndex).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        buildRow(row1),
        if (row2.isNotEmpty) ...[const SizedBox(height: 4), buildRow(row2)],
      ],
    );
  }

  Widget _buildKillCardChip(Set<String> ownHand, String cardId) {
    final inHand = ownHand.contains(cardId);
    final isSelected = _selectedKillCard == cardId;
    final isJoker = cardId == 'mighty_joker';
    final dead = Cartoon.ink.withValues(alpha: 0.25);

    String? rank;
    String? suit;
    Color textColor;
    if (isJoker) {
      textColor = Cartoon.onSurface(const Color(0xFF7B1FA2));
    } else {
      final parts = cardId.replaceFirst('mighty_', '').split('_');
      suit = parts[0];
      rank = parts[1];
      textColor = PlayingCard.suitColors[suit] ?? Cartoon.ink;
    }

    return CartoonPressable(
      scale: 0.93,
      onTap: inHand ? null : () => setState(() => _selectedKillCard = cardId),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: isJoker ? double.infinity : 52,
        constraints: const BoxConstraints(minHeight: 44),
        padding: EdgeInsets.symmetric(
          horizontal: isJoker ? 12 : 4,
          vertical: isJoker ? 12 : 8,
        ),
        alignment: Alignment.center,
        decoration:
            gamePillDecoration(
              radius: 12,
              color: inHand
                  ? Cartoon.surface(const Color(0xFFE6E0D6))
                  : isSelected
                  ? Cartoon.surface(const Color(0xFFFFD9D6))
                  : Cartoon.cream,
            ).copyWith(
              border: Border.all(
                color: isSelected
                    ? Cartoon.red
                    : Cartoon.ink.withValues(alpha: inHand ? 0.2 : 0.4),
                width: isSelected ? 2.8 : 1.8,
              ),
            ),
        child: isJoker
            ? Text(
                'JOKER',
                style:
                    Cartoon.text(
                      size: TypeScale.bodyLarge,
                      color: inHand ? dead : textColor,
                    ).copyWith(
                      decoration: inHand
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      letterSpacing: 1.5,
                    ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SuitIcon(
                    suit: suit!,
                    size: 15,
                    color: inHand ? dead : textColor,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    rank!,
                    style:
                        Cartoon.text(
                          size: TypeScale.bodyLarge,
                          color: inHand ? dead : textColor,
                        ).copyWith(
                          decoration: inHand
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                        ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildKillRevealOverlay(
    MightyGameStateData state,
    MightyKillEvent event,
  ) {
    final l10n = L10n.of(context);
    String? targetSuit;
    String cardLabel;
    if (event.targetCardId == 'mighty_joker') {
      cardLabel = 'JOKER';
    } else {
      final parts = event.targetCardId.replaceFirst('mighty_', '').split('_');
      targetSuit = parts.length > 1 ? parts[0] : null;
      cardLabel = parts.length > 1 ? parts[1] : event.targetCardId;
    }
    // Build the kill-result body as inline runs so the suit symbol can render
    // as a SuitIcon (consistent on Android) instead of a Unicode glyph.
    const cardSentinel = 'CARD';
    final body = event.wasKitty
        ? l10n.mtKillResultSuicide(event.declarerName, cardSentinel)
        : l10n.mtKillResultKilled(
            event.declarerName,
            cardSentinel,
            event.victimName ?? '?',
          );
    final bodyParts = body.split(cardSentinel);
    final bodyStyle = Cartoon.userText(size: TypeScale.bodyLarge);
    final bodyWidget = targetSuit == null
        ? Text(
            body.replaceAll(cardSentinel, cardLabel),
            textAlign: TextAlign.center,
            style: bodyStyle,
          )
        : RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              style: bodyStyle,
              children: [
                if (bodyParts.isNotEmpty) TextSpan(text: bodyParts[0]),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: SuitIcon(
                    suit: targetSuit,
                    size: 16,
                    color: _bidAccentColor(targetSuit),
                  ),
                ),
                TextSpan(text: cardLabel),
                if (bodyParts.length > 1) TextSpan(text: bodyParts[1]),
              ],
            ),
          );
    return Positioned.fill(
      child: GestureDetector(
        onTap: () => setState(() {
          _dismissedKillKey = '${state.round}-${event.targetCardId}';
        }),
        behavior: HitTestBehavior.opaque,
        child: Container(
          color: Colors.black.withValues(alpha: 0.5),
          alignment: Alignment.center,
          child: CartoonEntrance(
            key: ValueKey('kill-${state.round}-${event.targetCardId}'),
            from: const Offset(0, 20),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              decoration: Cartoon.panelDecoration(radius: 26, shadowOffset: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _revealTitle(
                    Icons.gps_fixed_rounded,
                    l10n.mtKillPhase,
                    Cartoon.red,
                  ),
                  const SizedBox(height: 12),
                  bodyWidget,
                  const SizedBox(height: 10),
                  _revealHint(l10n.mtDealMissTapToClose),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Positioned(
      top: 60,
      left: 16,
      right: 16,
      child: GameNoticeBar(icon: Icons.warning_rounded, text: message),
    );
  }

  // ── Helpers ──
  String _phaseLabel(String phase) {
    final l10n = L10n.of(context);
    switch (phase) {
      case 'bidding':
        return l10n.mtPhaseBidding;
      case 'kill_select':
        return l10n.mtKillPhase;
      case 'kitty_exchange':
        return l10n.mtPhaseKitty;
      case 'playing':
        return l10n.mtPhasePlaying;
      case 'trick_end':
        return l10n.mtPhasePlaying;
      case 'round_end':
        return l10n.mtPhaseRoundEnd;
      case 'game_end':
        return l10n.mtPhaseGameEnd;
      default:
        return phase;
    }
  }

  String? _getCardSuit(String cardId) {
    if (cardId == 'mighty_joker') return null;
    final stripped = cardId.replaceFirst('mighty_', '');
    final parts = stripped.split('_');
    if (parts.length >= 2) return parts[0];
    return null;
  }

  /// Client-side mirror of the server's trick-play legality so users can
  /// pre-select a card while waiting for their turn. Honours the "must
  /// follow lead suit when possible" rule; mighty and joker are always
  /// playable. Joker-call-forced-joker corner case is deliberately skipped
  /// — the server will still validate the actual play.
  Set<String> _previewLegalCards(MightyGameStateData state) {
    final hand = state.myCards;
    final trick = state.currentTrick;
    if (hand.isEmpty) return <String>{};
    if (trick.isEmpty) return hand.toSet();

    final leadSuit = state.leadSuit;
    if (leadSuit == null) return hand.toSet();

    final suitCards = hand.where((c) {
      if (c == 'mighty_joker') return false;
      return _getCardSuit(c) == leadSuit;
    }).toList();

    if (suitCards.isEmpty) return hand.toSet();
    // Must follow suit; mighty and joker can always be substituted.
    final legal = <String>{...suitCards};
    if (hand.contains('mighty_joker')) legal.add('mighty_joker');
    final mighty = state.mightyCard;
    if (mighty != null && hand.contains(mighty)) legal.add(mighty);
    return legal;
  }

  bool _isKittyBlockedCard(String cardId, MightyGameStateData? state) {
    if (state == null) return false;
    // Block mighty card
    if (state.mightyCard != null && cardId == state.mightyCard) return true;
    // Block joker
    if (cardId == 'mighty_joker') return true;
    // Block friend card (unless it's a special value)
    if (_friendCardSelection.isNotEmpty &&
        _friendCardSelection != 'no_friend' &&
        _friendCardSelection != 'first_trick' &&
        cardId == _friendCardSelection) {
      return true;
    }
    return false;
  }

  Widget _buildJokerCallToggle() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            L10n.of(context).mtJokerCall,
            style: Cartoon.text(size: TypeScale.body),
          ),
          const SizedBox(width: 4),
          _choiceChip(
            selected: _jokerCallChoice,
            accent: Cartoon.green,
            onTap: () => setState(() => _jokerCallChoice = true),
            child: Text(
              L10n.of(context).mtYes,
              style: Cartoon.text(
                size: TypeScale.bodyLarge,
                color: _jokerCallChoice ? Cartoon.green : Cartoon.ink,
              ),
            ),
          ),
          _choiceChip(
            selected: !_jokerCallChoice,
            accent: Cartoon.red,
            onTap: () => setState(() => _jokerCallChoice = false),
            child: Text(
              L10n.of(context).mtNo,
              style: Cartoon.text(
                size: TypeScale.bodyLarge,
                color: !_jokerCallChoice ? Cartoon.red : Cartoon.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showScoreHistoryDialog(MightyGameStateData state, GameService game) {
    final suitSymbol = {
      'spade': '♠',
      'heart': '♥',
      'diamond': '♦',
      'club': '♣',
      'no_trump': 'NT',
    };

    final cumulativeScores = <String, int>{
      for (final p in state.players) p.id: 0,
    };

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: Cartoon.ink, width: 2.5),
        ),
        backgroundColor: Cartoon.paper,
        surfaceTintColor: Colors.transparent,
        titlePadding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
        contentPadding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        title: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Cartoon.yellow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Cartoon.inkOn(Cartoon.yellow),
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      Icons.emoji_events_rounded,
                      size: 23,
                      color: Cartoon.inkOn(Cartoon.yellow),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    L10n.of(context).mtScoreHistory,
                    style: Cartoon.text(size: TypeScale.headline),
                  ),
                  const SizedBox(width: 8),
                  // Spelled out, the same way Tichu's history popup does it:
                  // "/50" beside a running total reads as a fraction.
                  Text(
                    L10n.of(context).spectatorTargetScore(game.roomTargetScore),
                    style: Cartoon.text(
                      size: TypeScale.body,
                      color: Cartoon.ink.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '${state.scoreHistory.length}R',
              style: Cartoon.text(
                size: TypeScale.bodyLarge,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
        content: state.scoreHistory.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  L10n.of(ctx).gameNoCompletedRounds,
                  textAlign: TextAlign.center,
                  style: Cartoon.text(
                    size: TypeScale.bodyLarge,
                    color: Cartoon.ink.withValues(alpha: 0.78),
                  ),
                ),
              )
            : SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      Widget cell(
                        String text, {
                        TextAlign align = TextAlign.center,
                        FontWeight fontWeight = FontWeight.w600,
                        Color? color,
                        double fontSize = TypeScale.caption,
                        EdgeInsets padding = const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 9,
                        ),
                      }) {
                        return Padding(
                          padding: padding,
                          child: Text(
                            text,
                            textAlign: align,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Cartoon.userText(
                              size: fontSize + 2,
                              color: color ?? Cartoon.ink,
                              weight: fontWeight,
                            ),
                          ),
                        );
                      }

                      // Bid cell renders the trump as a SuitIcon (Android-safe)
                      // alongside the bid value + success/fail mark.
                      Widget bidCell({
                        required String? trumpSuit,
                        required String label,
                        Color? color,
                        bool dealMiss = false,
                      }) {
                        if (dealMiss || trumpSuit == null) {
                          return cell(
                            label,
                            align: TextAlign.left,
                            fontWeight: FontWeight.w700,
                            color: color,
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SuitIcon(
                                suit: trumpSuit,
                                size: 12,
                                color: _bidAccentColor(trumpSuit),
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: TypeScale.caption,
                                    fontWeight: FontWeight.w800,
                                    color: color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return Table(
                        columnWidths: {
                          0: const FlexColumnWidth(0.6),
                          1: const FlexColumnWidth(1.5),
                          for (int i = 0; i < state.players.length; i++)
                            i + 2: const FlexColumnWidth(1),
                        },
                        defaultVerticalAlignment:
                            TableCellVerticalAlignment.middle,
                        children: [
                          TableRow(
                            decoration: BoxDecoration(
                              color: Cartoon.cream,
                              border: Border(
                                bottom: BorderSide(
                                  color: Cartoon.ink.withValues(alpha: 0.2),
                                  width: 1,
                                ),
                              ),
                            ),
                            children: [
                              cell(
                                'R',
                                fontWeight: FontWeight.w800,
                                fontSize: TypeScale.caption,
                                color: Cartoon.orangeDeep,
                              ),
                              cell(
                                L10n.of(context).mtBidShort,
                                fontWeight: FontWeight.w800,
                                fontSize: TypeScale.caption,
                                color: Cartoon.orangeDeep,
                              ),
                              ...state.players.map(
                                (p) => cell(
                                  p.name.length > 4
                                      ? p.name.substring(0, 4)
                                      : p.name,
                                  fontWeight: FontWeight.w800,
                                  fontSize: TypeScale.caption,
                                  color: p.position == 'self'
                                      ? Cartoon.blue
                                      : Cartoon.orangeDeep,
                                ),
                              ),
                            ],
                          ),
                          ...state.scoreHistory.asMap().entries.map((mapEntry) {
                            final entry = mapEntry.value;
                            final trump =
                                suitSymbol[entry.trumpSuit] ??
                                entry.trumpSuit ??
                                '?';
                            for (final p in state.players) {
                              cumulativeScores[p.id] =
                                  (cumulativeScores[p.id] ?? 0) +
                                  (entry.scores[p.id] ?? 0);
                            }
                            final dealMissLabel = L10n.of(context).mtDealMiss;
                            // For NT contracts, fall back to "NT" inline (no suit
                            // glyph). Other contracts render the suit via SuitIcon.
                            final trumpKey = entry.trumpSuit;
                            final showSuitIcon =
                                trumpKey != null && trumpKey != 'no_trump';
                            final bidLabel = entry.dealMiss
                                ? dealMissLabel
                                : showSuitIcon
                                ? '${entry.bid}${entry.success ? '✓' : '✗'}'
                                : '$trump${entry.bid}${entry.success ? '✓' : '✗'}';
                            // Colour the bid cell by outcome so a scan of the column
                            // reads success (green) / fail (red) / deal-miss (amber).
                            final bidColor = entry.dealMiss
                                ? Cartoon.orangeDeep
                                : entry.success
                                ? Cartoon.green
                                : Cartoon.red;
                            return TableRow(
                              decoration: BoxDecoration(color: null),
                              children: [
                                cell(
                                  '${entry.round}',
                                  fontWeight: FontWeight.w700,
                                  fontSize: TypeScale.caption,
                                  color: Cartoon.ink.withValues(alpha: 0.55),
                                ),
                                bidCell(
                                  trumpSuit: showSuitIcon ? trumpKey : null,
                                  label: bidLabel,
                                  color: bidColor,
                                  dealMiss: entry.dealMiss,
                                ),
                                ...state.players.map((p) {
                                  final diff = entry.scores[p.id] ?? 0;
                                  // For the declarer on a successful round, split
                                  // off the deal-miss pool bonus so the user can
                                  // tell the round's "raw" score from the leftover
                                  // pool payout — explains the (48 + 5) = 53 case.
                                  final isDeclarer = p.id == entry.declarer;
                                  final bonus = isDeclarer && entry.success
                                      ? entry.dealMissBonus
                                      : 0;
                                  final base = diff - bonus;
                                  final scoreColor = diff < 0
                                      ? Cartoon.red
                                      : Cartoon.ink;
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 6,
                                    ),
                                    child: bonus > 0
                                        ? Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                '$base',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: TypeScale.body,
                                                  fontWeight:
                                                      p.position == 'self'
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                                  color: scoreColor,
                                                  height: 1.1,
                                                ),
                                              ),
                                              Text(
                                                '+$bonus',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: TypeScale.caption,
                                                  fontWeight: FontWeight.w700,
                                                  color: Cartoon.orangeDeep,
                                                  height: 1.1,
                                                ),
                                              ),
                                            ],
                                          )
                                        : Text(
                                            '$diff',
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: TypeScale.body,
                                              fontWeight: p.position == 'self'
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              color: scoreColor,
                                              height: 1.2,
                                            ),
                                          ),
                                  );
                                }),
                              ],
                            );
                          }),
                          TableRow(
                            decoration: BoxDecoration(
                              color: Cartoon.cream,
                              border: Border(
                                top: BorderSide(
                                  color: Cartoon.ink.withValues(alpha: 0.2),
                                  width: 1.5,
                                ),
                              ),
                            ),
                            children: [
                              cell('', fontWeight: FontWeight.w800),
                              cell(
                                L10n.of(context).mtTotal,
                                align: TextAlign.left,
                                fontWeight: FontWeight.w800,
                                fontSize: TypeScale.caption,
                                color: Cartoon.ink,
                              ),
                              ...state.players.map((p) {
                                final total = cumulativeScores[p.id] ?? 0;
                                return cell(
                                  '$total',
                                  fontWeight: FontWeight.w900,
                                  fontSize: TypeScale.bodyLarge,
                                  color: total < 0 ? Cartoon.red : Cartoon.ink,
                                );
                              }),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(L10n.of(context).mtClose),
          ),
        ],
      ),
    );
  }

  // ── Player Profile Dialog ──
  void _showPlayerProfileDialog(
    String nickname,
    GameService game, {
    bool isBot = false,
  }) {
    showPlayerProfileDialog(
      context,
      nickname,
      game,
      initialGame: 'mighty',
      subtitle: L10n.of(context).gamePlayerProfile,
      isBot: isBot,
      dismissWhen: (g) =>
          g.mightyGameState == null || g.mightyGameState!.phase == 'game_end',
      placeholderBackground: Cartoon.surface(const Color(0xFFE8F5E9)),
      placeholderForeground: Cartoon.onSurface(const Color(0xFF2E7D32)),
    );
  }
}

class _ContractChangeInfo {
  final String? oldTrump;
  final String? newTrump;
  final int? oldBid;
  final int? newBid;
  _ContractChangeInfo({this.oldTrump, this.newTrump, this.oldBid, this.newBid});
}
