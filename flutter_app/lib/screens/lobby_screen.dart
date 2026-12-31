import '../widgets/scenic_page.dart';
import '../widgets/app_sheet.dart';
import '../widgets/web_nav_bar.dart';
import '../utils/desktop_web.dart';
import '../widgets/friends_rail.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_toast.dart';
import '../theme/type_scale.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'mailbox_screen.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../services/app_assets_service.dart';
import '../services/game_service.dart';
import '../utils/spectator_line.dart';
import '../services/locale_service.dart';
import '../services/session_service.dart';
import '../models/player.dart';
import '../models/room.dart';
import 'missions_screen.dart';
import 'ranking_screen.dart';
import 'rules_screen.dart';
import 'shop_screen.dart';
import 'settings_screen.dart';
import 'friends_screen.dart';
import '../widgets/hint_bubble.dart';
import '../widgets/sk_expansion_guide.dart';
import '../widgets/token_cosmetics.dart';
import '../widgets/cartoon_icons.dart';
import '../widgets/ui_icon.dart';
import '../widgets/connection_overlay.dart';
import '../widgets/level_badge.dart';
import '../widgets/notice_body.dart';
import '../widgets/game_type_icon.dart';
import '../util/image_precache.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/bot_avatar.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/chat_panel_body.dart';
import '../widgets/seat_chat_bubble.dart';
import '../widgets/waiting_room.dart';
import '../widgets/player_profile_dialog.dart';
import '../widgets/title_chip.dart';
import '../theme/cartoon.dart';
import '../widgets/scenic_lobby.dart';
import '../widgets/scenic_table.dart';
import '../utils/banner_ink.dart';
import '../widgets/gold_history_dialog.dart';
import '../widgets/gold_icon.dart';
import '../services/ad_service.dart';
import '../services/kakao_invite_share_service.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../widgets/spectator_controls.dart';
import '../widgets/game_switch.dart';

/// The rooms to show for [gameType], or all of them when it is null.
///
/// Pulled out of the widget so the rule can be tested on its own. It reads as
/// trivial, and it is — but the version before it was a set of SWITCHED-OFF
/// types, so tapping the chip labelled 티츄 hid Tichu. Inverting this by
/// accident produces a screen that looks like it is working.
List<T> filterRoomsByGame<T>(
  List<T> rooms,
  String? gameType,
  String Function(T) typeOf,
) {
  if (gameType == null) return rooms;
  return rooms.where((r) => typeOf(r) == gameType).toList();
}

class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  bool _inRoom = false;
  bool _roomMoreOpen = false;

  // 오늘 미션을 아직 안 골랐으면 미션 탭 위에 "오늘의 미션을 선택하세요!" 말풍선을 한 번 띄운다.
  final LayerLink _missionLink = LayerLink();
  OverlayEntry? _missionHint;
  Timer? _missionHintTimer;
  DateTime? _missionsRequestedAt;

  /// 이미 안내를 보여 준 "계정@날" — 날은 미션 상태의 다음 리셋 시각.
  ///
  /// static 인 것은 의도다. 로비를 떠나면 이 State 가 사라지므로, 인스턴스
  /// 필드에 두면 로비를 오갈 때마다 다시 뜬다.
  ///
  /// 계정을 키에 넣는 이유: 리셋 시각은 전역 KST 라 날짜만으로는 같은 기기의
  /// 두 계정이 같은 키를 쓴다. 그러면 A 로 안내를 본 날 B 로 바꿔 들어온
  /// 사람은 그날 안내를 아예 못 본다.
  static String? _missionHintShownFor;

  /// Which game's rooms are showing, or null for all of them.
  ///
  /// Was a set of switched-OFF types, which meant tapping 티츄 hid Tichu —
  /// the opposite of what a coloured chip labelled with a game reads as, and
  /// it took three taps to see one game. Now the chips pick one, the way a tab
  /// bar does, with an explicit 전체 to come back to.
  ///
  /// Deliberately not persisted. A filter left on from last week is invisible
  /// on launch and turns a lobby with rooms in it into "방이 없어요".
  String? _roomGameFilter;

  /// The room list is being read: the panel is raised over most of the art.
  bool _lobbyRaised = false;

  // 채팅
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();
  int _lastChatMessageCount = 0;

  /// The waiting room's full chat panel; closed it is two lines under the table.
  bool _roomChatOpen = false;
  int _roomChatRead = 0;

  /// The last thing each player said, shown briefly over their seat so a
  /// message is visible without opening the panel at all.
  late final SeatChatBubbles _seatChat = SeatChatBubbles(() {
    if (mounted) setState(() {});
  });

  // 배너 광고 (대기방 전용 — 로비 목록 화면에는 배너를 달지 않는다)
  BannerAd? _roomBannerAd;
  bool _roomBannerLoaded = false;

  // 문의 답변 자동 팝업: 접속(로그인) 후 문의 목록이 로드됐을 때 미읽음 답변이
  // 있으면 답변 팝업을 1회 띄운다. 푸시를 누르고 들어온 경우든 일반 실행이든
  // 답변을 바로 보게 하고, 팝업을 닫으면 읽음처리되어 다시 뜨지 않는다.
  GameService? _inquiryGameRef;
  bool _inquiryReplyShown = false;

  @override
  void initState() {
    super.initState();
    // Bot faces, fetched now rather than when a waiting room first draws one.
    // Needs a context, so it waits for the first frame. See image_precache.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) precacheCommonImages(context);
    });
    // AdMob has no web implementation at all, so this can only fail there.
    // Leaving it to fail was working — the load callbacks null the banner
    // out — but it is a plugin exception per screen to get to the same
    // place. Web ads would be AdSense / H5 Games Ads, a separate product.
    _roomBannerAd = kIsWeb
        ? null
        : AdService.createBannerAd(
            AdService.skWaitingBannerId,
            onAdLoaded: (_) {
              if (mounted) setState(() => _roomBannerLoaded = true);
            },
            onAdFailedToLoad: (ad, error) {
              ad.dispose();
              if (mounted) {
                setState(() {
                  _roomBannerAd = null;
                  _roomBannerLoaded = false;
                });
              }
            },
          );
    _roomBannerAd?.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final game = context.read<GameService>();
      game.requestRoomList();
      game.requestSpectatableRooms();
      game.requestBlockedUsers();
      game.requestFriends();
      game.requestPendingFriendRequests();
      game.requestInquiries();
      game.loadMailbox();
      // Auto-show the reply popup once the inquiry list arrives (or already has
      // an unread reply). Listener so it fires when requestInquiries resolves.
      _inquiryGameRef = game;
      game.addListener(_onInquiryUpdate);
      _onInquiryUpdate();
    });
  }

  @override
  void dispose() {
    _hideMissionHint();
    _inquiryGameRef?.removeListener(_onInquiryUpdate);
    _seatChat.dispose();
    _chatController.dispose();
    _chatScrollController.dispose();
    _roomBannerAd?.dispose();
    super.dispose();
  }

  // Show the inquiry reply popup once, the moment an unread answered inquiry is
  // present. Removes its own listener after firing so it shows at most once per
  // lobby mount; closing the popup marks replies read (clears banner + badge).
  void _onInquiryUpdate() {
    if (!mounted || _inquiryReplyShown) return;
    final game = _inquiryGameRef;
    if (game == null) return;
    // Only on the lobby list — never over a waiting room or in-progress game.
    // Check AUTHORITATIVE server state (hasRoom / destination), not just the
    // local _inRoom flag, which flips to false optimistically on leave before
    // the server confirms the exit. Defer WITHOUT consuming: the listener stays
    // active and fires again on the server-confirm notify, once truly on lobby.
    if (_inRoom ||
        game.hasRoom ||
        game.currentDestination != AppDestination.lobby) {
      return;
    }
    Map<String, dynamic>? reply;
    for (final it in game.inquiries) {
      final status = it['status']?.toString() ?? '';
      final adminNote = it['admin_note']?.toString() ?? '';
      if (status == 'resolved' &&
          adminNote.isNotEmpty &&
          it['user_read'] != true) {
        reply = it;
        break;
      }
    }
    if (reply == null) return;
    _inquiryReplyShown = true;
    game.removeListener(_onInquiryUpdate);
    _showInquiryReplyPopup(reply, game);
  }

  void _showInquiryReplyPopup(Map<String, dynamic> item, GameService game) {
    if (!mounted) return;
    final l10n = L10n.of(context);
    final title = item['title']?.toString() ?? '';
    final adminNote = item['admin_note']?.toString() ?? '';
    showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        scrollable: true,
        // 문의 제목까지 제목에 넣으면 항상 길어서 잘렸다. 제목은 짧게 두고
        // 문의 제목은 본문에서 여러 줄로 보여 준다.
        title: _dialogTitle(
          Icons.mark_email_read_rounded,
          Cartoon.blue,
          l10n.serviceInquiryReplyHeadline,
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title.isEmpty ? l10n.serviceInquiryDefault : title,
              style: Cartoon.userText(size: TypeScale.bodyLarge),
            ),
            const SizedBox(height: 12),
            // 방 초대 팝업과 같은 크림색 상자 안에 답변을 담는다.
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Cartoon.tint(Cartoon.green, 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                l10n.inquiryAnswerLabel,
                style: Cartoon.text(size: TypeScale.caption),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Cartoon.cream,
                borderRadius: BorderRadius.circular(14),
              ),
              // The answer is written in markdown by the admin; a plain Text
              // showed the asterisks and ran every paragraph together.
              child: NoticeBody(content: adminNote),
            ),
          ],
        ),
        actions: [_dialogPrimary(l10n.commonClose, () => Navigator.pop(ctx))],
      ),
    ).then((_) {
      if (mounted) game.markInquiriesRead();
    });
  }

  /// 팝업 제목: 색 칩 + 제목 글자. 팝업마다 같은 머리를 쓴다.
  Widget _dialogTitle(IconData icon, Color color, String text) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: Cartoon.tint(color, 0.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: Cartoon.ink, size: 22),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            text,
            maxLines: 3,
            style: Cartoon.text(size: TypeScale.headline),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  /// 팝업 아래 주 버튼(작은 카툰 버튼).
  Widget _dialogPrimary(
    String label,
    VoidCallback? onPressed, {
    Color color = Cartoon.orange,
  }) {
    return CartoonButton(
      expand: false,
      height: 44,
      color: color,
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: CartoonButton.label(label, size: TypeScale.title),
      ),
    );
  }

  void _showRoomInviteDialog(Map<String, dynamic> invite, GameService game) {
    final fromNickname = invite['fromNickname'] as String? ?? '';
    final roomName = invite['roomName'] as String? ?? '';
    final isRanked = invite['isRanked'] == true;
    final l10n = L10n.of(context);

    showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        scrollable: true,
        title: _dialogTitle(
          Icons.mail_rounded,
          Cartoon.blue,
          l10n.lobbyRoomInviteTitle,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.lobbyRoomInviteMessage(fromNickname),
              style: Cartoon.userText(size: TypeScale.bodyLarge),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Cartoon.cream,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  if (isRanked) ...[
                    RankedIcon(width: 18, height: 15),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      roomName,
                      style: Cartoon.userText(size: TypeScale.bodyLarge),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.lobbyDecline),
          ),
          _dialogPrimary(l10n.lobbyJoin, () {
            Navigator.pop(ctx);
            game.acceptInvite(invite);
            setState(() => _inRoom = true);
          }, color: Cartoon.green),
        ],
      ),
    );
  }

  void _showInviteFriendsDialog(GameService game) {
    game.requestFriends();
    final l10n = L10n.of(context);
    showDialog(
      context: context,
      builder: (ctx) => Consumer<GameService>(
        builder: (ctx, game, _) {
          final onlineFriends = game.friendsData
              .where((f) => f['isOnline'] == true && f['roomId'] == null)
              .toList();
          return AppDialog(
            title: _dialogTitle(
              Icons.person_add_rounded,
              Cartoon.green,
              l10n.lobbyInviteFriendsTitle,
            ),
            content: onlineFriends.isEmpty
                ? SizedBox(
                    height: 70,
                    child: Center(
                      child: Text(
                        l10n.lobbyNoOnlineFriends,
                        style: Cartoon.text(
                          size: TypeScale.bodyLarge,
                          color: Cartoon.ink.withValues(alpha: 0.78),
                        ),
                      ),
                    ),
                  )
                : SizedBox(
                    width: double.maxFinite,
                    height: 260,
                    child: ListView.separated(
                      itemCount: onlineFriends.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        thickness: 1.5,
                        color: Cartoon.ink.withValues(alpha: 0.12),
                      ),
                      itemBuilder: (context, index) {
                        final friend = onlineFriends[index];
                        final nickname = friend['nickname'] as String? ?? '';
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Cartoon.green,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  nickname,
                                  overflow: TextOverflow.ellipsis,
                                  style: Cartoon.userText(
                                    size: TypeScale.bodyLarge,
                                    color: Cartoon.inkOn(Cartoon.green),
                                  ),
                                ),
                              ),
                              CartoonButton(
                                expand: false,
                                height: 36,
                                radius: 13,
                                onPressed: () {
                                  game.inviteToRoom(nickname);
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(
                                    this.context,
                                  ).showSnackBar(
                                    appToastBar(
                                      l10n.lobbyInviteSent(nickname),
                                      tone: ToastTone.good,
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  child: CartoonButton.label(
                                    l10n.lobbyInvite,
                                    size: TypeScale.bodyLarge,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.commonClose),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Small caps-ish heading that separates the settings dialog into "what the
  /// room is called" and "how it plays" — without it the switch read as an
  /// afterthought glued under the name field.
  Widget _settingsSectionLabel(String text) {
    return Text(
      text,
      style: Cartoon.text(
        size: TypeScale.body,
        color: Cartoon.ink.withValues(alpha: 0.78),
      ),
    );
  }

  void _showRoomSettingsDialog(GameService game) {
    final controller = TextEditingController(text: game.currentRoomName);
    final l10n = L10n.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        title: _dialogTitle(
          Icons.tune_rounded,
          Cartoon.orange,
          l10n.lobbyRoomSettingsTitle,
        ),
        contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 4),
        // Consumer, not StatefulBuilder: the switch reflects room state that
        // the SERVER owns, and it only changes when the room_state broadcast
        // comes back. A local setState repainted with the old value, so the
        // switch visibly snapped back before flicking across a moment later.
        content: Consumer<GameService>(
          builder: (ctx, gs, _) {
            // Ranked rooms can't hold bots, so there is never a seat to take
            // over and the server refuses the toggle — don't offer it.
            final canOfferMidJoin = !gs.isRankedRoom;
            return SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _settingsSectionLabel(l10n.lobbyRoomName),
                    const SizedBox(height: 6),
                    TextField(
                      controller: controller,
                      maxLength: 20,
                      style: Cartoon.userText(size: TypeScale.bodyLarge),
                      decoration: InputDecoration(
                        isDense: true,
                        // The 0/20 counter added a whole line of chrome under a
                        // field nobody is at risk of overrunning.
                        counterText: '',
                        hintText: l10n.lobbyEnterRoomTitle,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                      ),
                    ),
                    if (canOfferMidJoin) ...[
                      const SizedBox(height: 18),
                      _settingsSectionLabel(l10n.lobbyRoomRules),
                      const SizedBox(height: 6),
                      // Applied on the spot rather than on "변경", which only
                      // commits the name. A switch that silently needed a second
                      // button to take effect is the kind of thing you find out
                      // about after the game has already started — so the row
                      // says as much, right where the switch is.
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                        decoration: BoxDecoration(
                          color: gs.roomAllowMidGameJoin
                              ? Cartoon.surface(const Color(0xFFE3F4E8))
                              : Cartoon.cream,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            BotSwapIcon(width: 28, height: 28),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.midJoinCreateOption,
                                    style: Cartoon.text(
                                      size: TypeScale.bodyLarge,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    l10n.midJoinCreateOptionHint,
                                    style: Cartoon.text(
                                      size: TypeScale.caption,
                                      color: Cartoon.ink.withValues(
                                        alpha: 0.78,
                                      ),
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    l10n.lobbyAppliesImmediately,
                                    style: Cartoon.text(
                                      size: TypeScale.caption,
                                      color: Cartoon.orangeDeep,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GameSwitch(
                              value: gs.roomAllowMidGameJoin,
                              onChanged: (v) => gs.setMidGameJoin(v),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.commonCancel),
          ),
          _dialogPrimary(l10n.lobbyChange, () {
            final name = controller.text.trim();
            if (name.isEmpty) return;
            game.changeRoomName(name);
            Navigator.pop(ctx);
          }),
        ],
      ),
    );
  }

  /// Lobby header button that opens your own profile.
  ///
  /// The same box as _buildIconButton (26px glyph + 9px padding), but the photo
  /// *is* the box rather than a small square floating inside it — a bordered
  /// frame around an already-framed avatar read as two nested boxes. The
  /// fallback keeps the tinted plate and the inset glyph so an empty profile
  /// still matches the neighbouring buttons.
  ///
  /// [_headerButtonBox] is shared with those buttons on purpose: this sits in
  /// the same row, and a profile a few pixels short of its neighbours is the
  /// kind of thing you cannot unsee once noticed.
  Widget _buildMyProfileButton(GameService game, double box) {
    const accent = Color(0xFFFF8A65);
    final r = _headerRadiusFor(box);
    // 다른 하단 탭 아이콘과 같은 틀: 불투명 바탕 + 진한 테두리 + 단색 그림자.
    // (바탕이 반투명이면 단색 그림자가 비쳐 어두워지니 꼭 불투명으로.)
    return CartoonPressable(
      onTap: () => _showUserProfileDialog(game.playerName, game),
      scale: 0.86,
      child: Container(
        width: box,
        height: box,
        decoration: BoxDecoration(
          color: Cartoon.tint(accent, 0.55),
          borderRadius: BorderRadius.circular(r),
          border: Border.all(color: Cartoon.hairline),
          boxShadow: Cartoon.softShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(r - 1),
          child: ProfileAvatar(
            photoUrl: game.resolvePhotoUrl(game.myPhotoUrl),
            size: box - 5,
            borderRadius: 0,
            fallback: Icon(
              Icons.person_rounded,
              color: Cartoon.ink,
              size: _headerGlyphFor(box),
            ),
          ),
        ),
      ),
    );
  }

  /// Glyph and corner as a share of the box, so a shrunk button keeps its
  /// proportions instead of a big icon in a small plate.
  static double _headerGlyphFor(double box) => box * (26 / 44);
  static double _headerRadiusFor(double box) => box * (12 / 44);

  Widget _buildIconButton({
    required String art,
    required Color color,
    required VoidCallback onTap,
    required double box,
    bool flat = false,
  }) {
    if (flat) {
      return CartoonPressable(
        onTap: onTap,
        scale: 0.86,
        child: SizedBox(
          width: 48,
          height: box,
          child: Center(child: UiIcon(art, size: 30)),
        ),
      );
    }
    // 44 square (26 glyph + 9 either side). The header keeps its width by
    // giving back what the box padding and the gaps between buttons were
    // using — a tap target that reads as a button beats air around it.
    return CartoonPressable(
      onTap: onTap,
      scale: 0.86,
      child: Container(
        width: box,
        height: box,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Cartoon.tint(color, 0.55),
          borderRadius: BorderRadius.circular(_headerRadiusFor(box)),
          border: Border.all(color: Cartoon.hairline),
          boxShadow: Cartoon.softShadow,
        ),
        child: UiIcon(art, size: _headerGlyphFor(box) * 1.15),
      ),
    );
  }

  /// Suggested room name, e.g. "행운의 카드판".
  ///
  /// Words come from `|`-joined lists in the ARB rather than numbered keys, so
  /// adding one is a string edit instead of a new key in three locale files
  /// plus a codegen run. Each game gets its own pair of lists — Mighty and
  /// Love Letter used to borrow Tichu's, which is why a Love Letter room was
  /// called "무적 티츄방".
  final math.Random _nameRandom = math.Random();

  String _generateRandomRoomName({String gameType = 'tichu', L10n? l10n}) {
    final l = l10n ?? L10n.of(context);
    final (adjectives, nouns) = switch (gameType) {
      'skull_king' => (l.lobbyRandomAdjSk, l.lobbyRandomNounSk),
      'mighty' => (l.lobbyRandomAdjMighty, l.lobbyRandomNounMighty),
      'love_letter' => (l.lobbyRandomAdjLl, l.lobbyRandomNounLl),
      _ => (l.lobbyRandomAdjTichu, l.lobbyRandomNounTichu),
    };
    // Random, not the clock. Both halves used to be derived from
    // millisecondsSinceEpoch — the adjective simply walked forward one step
    // per tap, and the noun barely moved at all, so re-rolling felt broken.
    final adj = adjectives.split('|');
    final noun = nouns.split('|');
    return '${adj[_nameRandom.nextInt(adj.length)]} '
        '${noun[_nameRandom.nextInt(noun.length)]}';
  }

  void _showCreateRoomDialog() {
    final l10n = L10n.of(context);
    String randomName = _generateRandomRoomName(l10n: l10n);
    final controller = TextEditingController();
    final passwordController = TextEditingController();
    bool isPrivate = false;
    bool isRanked = false;
    bool allowSpectators = true;
    bool allowMidGameJoin = false;
    final timeLimitController = TextEditingController(text: '30');
    final targetScoreController = TextEditingController(text: '1000');
    String selectedGameType = 'tichu';
    final Set<String> skExpansionsSelected = <String>{};
    String? errorText;
    void Function(void Function())? dialogSetState;
    _presentForm(
      (context) => StatefulBuilder(
        builder: (context, setState) {
          dialogSetState = setState;

          InputDecoration fieldDecoration(
            String hintText, {
            String? suffixText,
          }) {
            OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: c, width: w),
            );
            return InputDecoration(
              hintText: hintText,
              hintStyle: Cartoon.text(
                size: TypeScale.bodyLarge,
                color: Cartoon.ink.withValues(alpha: 0.4),
              ),
              suffixText: suffixText,
              suffixStyle: Cartoon.text(size: TypeScale.body),
              filled: true,
              fillColor: Cartoon.popupCard,
              border: b(Cartoon.hairline, 1.4),
              enabledBorder: b(Cartoon.hairline, 1.4),
              focusedBorder: b(Cartoon.accent, 2),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13,
              ),
            );
          }

          Widget sectionTitle(String title) => Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text(title, style: Cartoon.text(size: TypeScale.bodyLarge)),
          );

          // A white group the related rows share.
          Widget group(List<Widget> children) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            decoration: BoxDecoration(
              color: Cartoon.popupCard,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Cartoon.hairline),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: Cartoon.hairline),
                  children[i],
                ],
              ],
            ),
          );

          // A number with its name on the left, typed on the right.
          Widget numberRow({
            required String label,
            required TextEditingController controller,
            required int maxDigits,
            required String hint,
            required String suffix,
            bool enabled = true,
          }) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: Cartoon.text(size: TypeScale.bodyLarge),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hint,
                          style: Cartoon.text(
                            size: TypeScale.caption,
                            weight: FontWeight.w600,
                            color: Cartoon.ink.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 116,
                    child: TextField(
                      style: Cartoon.text(size: TypeScale.bodyLarge),
                      controller: controller,
                      enabled: enabled,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(maxDigits),
                      ],
                      textAlign: TextAlign.center,
                      scrollPadding: const EdgeInsets.all(80),
                      decoration: fieldDecoration('', suffixText: suffix),
                    ),
                  ),
                ],
              ),
            );
          }

          Widget optionCard({
            required String title,
            String? description,
            required bool value,
            required ValueChanged<bool> onChanged,
            bool enabled = true,
            IconData? icon,
            Color? iconColor,

            /// Artwork instead of a glyph, for options that ship their own.
            Widget? art,
          }) {
            // A row with a divider, not a card. Each option used to be its own
            // bordered box whose border colour also encoded the value — a card
            // per switch inside a card inside the dialog, saying with a border
            // what the switch already says.
            //
            // The glyph is the same one the option produces out in the lobby
            // (the eye on a room card, the arrow on a mid-join room), so the
            // switch and its consequence are recognisably the same thing —
            // four near-identical text rows were easy to mix up.
            return Opacity(
              opacity: enabled ? 1 : 0.5,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    if (icon != null || art != null) ...[
                      // No plate behind them. The artwork carries its own
                      // colour, and a tinted square under it read as a button
                      // — which these rows are not; the switch on the right is.
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: art != null
                            // Loosened so the art scales up to the 28px slot.
                            ? FittedBox(child: art)
                            : Icon(
                                icon,
                                size: 20,
                                color:
                                    iconColor ??
                                    Cartoon.onSurface(const Color(0xFF7A6A62)),
                              ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Cartoon.text(
                              size: TypeScale.bodyLarge,
                              color: enabled
                                  ? Cartoon.ink
                                  : Cartoon.ink.withValues(alpha: 0.45),
                            ),
                          ),
                          // Only where the switch has consequences you cannot
                          // see (ranked pins the score and clears private).
                          if (description != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              description,
                              style: TextStyle(
                                fontSize: TypeScale.caption,
                                color: enabled
                                    ? Cartoon.onSurface(const Color(0xFF7E7069))
                                    : const Color(0xFFAAA09C),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    GameSwitch(
                      value: value,
                      onChanged: enabled ? onChanged : null,
                    ),
                  ],
                ),
              ),
            );
          }

          // Keyboard-first dismissal: while the keyboard is up, a tap on the
          // barrier (or the back button) closes the KEYBOARD, not the dialog —
          // losing half-entered settings to a mis-tap is worse than needing a
          // second tap to leave. Taps inside the dialog on non-interactive
          // space also just drop focus.
          final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;
          void selectGame(String type) {
            setState(() {
              selectedGameType = type;
              randomName = _generateRandomRoomName(
                gameType: selectedGameType,
                l10n: l10n,
              );
              if (selectedGameType == 'skull_king' ||
                  selectedGameType == 'love_letter' ||
                  selectedGameType == 'mighty') {
                isRanked = false;
              }
              if (selectedGameType == 'mighty') {
                targetScoreController.text = '50';
              } else if (selectedGameType == 'tichu') {
                targetScoreController.text = '1000';
              }
            });
          }

          return PopScope(
            canPop: !keyboardUp,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) FocusManager.instance.primaryFocus?.unfocus();
            },
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 520),
                  decoration: BoxDecoration(
                    color: AppDialog.paper,
                    borderRadius: isDesktopWeb
                        ? BorderRadius.circular(28)
                        : const BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n.lobbyCreateRoom,
                                  style: Cartoon.text(
                                    size: TypeScale.headline,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: l10n.commonCancel,
                                onPressed: () => Navigator.pop(context),
                                icon: Icon(
                                  Icons.close_rounded,
                                  color: Cartoon.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // 드롭다운 대신 네 게임을 한눈에 — 눌러서 바로 고른다.
                                // 펼쳐지는 목록이 아래 옵션 위로 겹치던 문제가 없어진다.
                                Row(
                                  children: [
                                    for (final (i, t) in const [
                                      'tichu',
                                      'mighty',
                                      'skull_king',
                                      'love_letter',
                                    ].indexed) ...[
                                      if (i > 0) const SizedBox(width: 6),
                                      Expanded(
                                        child: CartoonPressable(
                                          onTap: () => selectGame(t),
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 160,
                                            ),
                                            margin: const EdgeInsets.only(
                                              bottom: 4,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 10,
                                              horizontal: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: selectedGameType == t
                                                  ? gameTypeColor(t)
                                                  : Cartoon.popupCard,
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: Cartoon.hairline,
                                              ),
                                              boxShadow: Cartoon.softShadow,
                                            ),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                AnimatedScale(
                                                  scale: selectedGameType == t
                                                      ? 1.18
                                                      : 1.0,
                                                  duration: const Duration(
                                                    milliseconds: 380,
                                                  ),
                                                  curve: Curves.easeOutCubic,
                                                  child: gameTypeSymbol(
                                                    t,
                                                    size: 34,
                                                  ),
                                                ),
                                                const SizedBox(height: 5),
                                                // Shrinks: "Love Letter"
                                                // does not fit a quarter.
                                                FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    gameTypeLabel(l10n, t),
                                                    maxLines: 1,
                                                    style: Cartoon.text(
                                                      size: TypeScale.body,
                                                      color:
                                                          selectedGameType == t
                                                          ? Colors.white
                                                          : Cartoon.ink,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (selectedGameType == 'skull_king') ...[
                                  const SizedBox(height: 14),
                                  Text(
                                    l10n.lobbyExpansionOptional,
                                    style: TextStyle(
                                      color: Cartoon.ink,
                                      fontWeight: FontWeight.w700,
                                      fontSize: TypeScale.caption,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  // One row, three equal buttons; pressed = filled. The
                                  // switch rows this replaces read as three settings —
                                  // these are a pick-any-of-three, which is a button
                                  // group. The one-line effect stays as the caption.
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        for (final (i, entry) in [
                                          [
                                            'kraken',
                                            l10n.lobbyExpKraken,
                                            l10n.lobbyExpKrakenDesc,
                                          ],
                                          [
                                            'white_whale',
                                            l10n.lobbyExpWhiteWhale,
                                            l10n.lobbyExpWhiteWhaleDesc,
                                          ],
                                          [
                                            'loot',
                                            l10n.lobbyExpLoot,
                                            l10n.lobbyExpLootDesc,
                                          ],
                                          [
                                            'pirate_abilities',
                                            l10n.lobbyExpPirate,
                                            l10n.lobbyExpPirateDesc,
                                          ],
                                        ].indexed) ...[
                                          if (i > 0) const SizedBox(width: 6),
                                          Expanded(
                                            child: Builder(
                                              builder: (_) {
                                                final selected =
                                                    skExpansionsSelected
                                                        .contains(entry[0]);
                                                // 확장팩마다 자기 테마 색: 크라켄 보라,
                                                // 흰고래 하늘, 약탈 금색. 안 눌렀을 땐 회색,
                                                // 누르면 그 확장팩의 색이 찬다.
                                                final (
                                                  strong,
                                                  emoji,
                                                ) = switch (entry[0]) {
                                                  'kraken' => (
                                                    Cartoon.onSurface(
                                                      const Color(0xFF7B3FC4),
                                                    ),
                                                    '🐙',
                                                  ),
                                                  'white_whale' => (
                                                    Cartoon.onSurface(
                                                      const Color(0xFF1E88D6),
                                                    ),
                                                    '🐳',
                                                  ),
                                                  'pirate_abilities' => (
                                                    Cartoon.onSurface(
                                                      const Color(0xFFC0392B),
                                                    ),
                                                    '🏴‍☠️',
                                                  ),
                                                  _ => (
                                                    const Color(0xFFE29A00),
                                                    '💰',
                                                  ),
                                                };
                                                return CartoonPressable(
                                                  scale: 0.95,
                                                  onTap: () => setState(() {
                                                    if (selected) {
                                                      skExpansionsSelected
                                                          .remove(entry[0]);
                                                    } else {
                                                      skExpansionsSelected.add(
                                                        entry[0],
                                                      );
                                                    }
                                                  }),
                                                  child: AnimatedContainer(
                                                    duration: const Duration(
                                                      milliseconds: 150,
                                                    ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          vertical: 8,
                                                          horizontal: 4,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: selected
                                                          ? strong
                                                          : Cartoon.surface(
                                                              const Color(
                                                                0xFFE6E1DB,
                                                              ),
                                                            ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            14,
                                                          ),
                                                      border: Border.all(
                                                        color: Cartoon.hairline,
                                                      ),
                                                      boxShadow: selected
                                                          ? Cartoon.softShadow
                                                          : null,
                                                    ),
                                                    child: Column(
                                                      children: [
                                                        FittedBox(
                                                          fit: BoxFit.scaleDown,
                                                          child: Text(
                                                            '$emoji ${entry[1]}',
                                                            maxLines: 1,
                                                            style: Cartoon.userText(
                                                              size: TypeScale
                                                                  .body,
                                                              weight: FontWeight
                                                                  .w800,
                                                              color: selected
                                                                  ? Colors.white
                                                                  : Cartoon.ink
                                                                        .withValues(
                                                                          alpha:
                                                                              0.55,
                                                                        ),
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          height: 2,
                                                        ),
                                                        Text(
                                                          entry[2],
                                                          // German needs a
                                                          // third and fourth.
                                                          maxLines: 4,
                                                          textAlign:
                                                              TextAlign.center,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: Cartoon.userText(
                                                            size: TypeScale
                                                                .caption,
                                                            weight:
                                                                FontWeight.w600,
                                                            color: selected
                                                                ? Colors.white
                                                                      .withValues(
                                                                        alpha:
                                                                            0.9,
                                                                      )
                                                                : Cartoon.ink
                                                                      .withValues(
                                                                        alpha:
                                                                            0.45,
                                                                      ),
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
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                                sectionTitle(l10n.lobbyRoomName),
                                TextField(
                                  style: Cartoon.userText(
                                    size: TypeScale.bodyLarge,
                                  ),
                                  controller: controller,
                                  decoration: fieldDecoration(randomName)
                                      .copyWith(
                                        fillColor: Cartoon.popupCard,
                                        suffixIcon: IconButton(
                                          onPressed: () => setState(() {
                                            randomName =
                                                _generateRandomRoomName(
                                                  gameType: selectedGameType,
                                                  l10n: l10n,
                                                );
                                            controller.text = randomName;
                                          }),
                                          icon: Icon(
                                            Icons.casino,
                                            color: Cartoon.onSurface(
                                              const Color(0xFF6A5A52),
                                            ),
                                          ),
                                        ),
                                      ),
                                ),
                                sectionTitle(l10n.lobbyRoomRules),
                                group([
                                  optionCard(
                                    art: const LockIcon(),
                                    iconColor: Cartoon.onSurface(
                                      const Color(0xFF7A6A62),
                                    ),
                                    title: l10n.lobbyPrivateRoom,
                                    description: isRanked
                                        ? l10n.lobbyPrivateRoomDescRanked
                                        : null,
                                    value: isPrivate,
                                    enabled: !isRanked,
                                    onChanged: (v) =>
                                        setState(() => isPrivate = v),
                                  ),
                                  if (isPrivate)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: TextField(
                                        style: Cartoon.userText(
                                          size: TypeScale.bodyLarge,
                                        ),
                                        controller: passwordController,
                                        obscureText: true,
                                        decoration: fieldDecoration(
                                          l10n.lobbyPasswordHint,
                                        ),
                                      ),
                                    ),
                                  optionCard(
                                    art: const EyeIcon(),
                                    title: l10n.lobbyAllowSpectators,
                                    value: allowSpectators,
                                    onChanged: (v) => setState(() {
                                      allowSpectators = v;
                                      // Breaking in means breaking in from the
                                      // spectator seat, so the option below cannot
                                      // outlive spectating. The server enforces the
                                      // same dependency; dropping it here keeps the
                                      // switch from reading as on when it isn't.
                                      if (!v) allowMidGameJoin = false;
                                    }),
                                  ),
                                  optionCard(
                                    art: const BotSwapIcon(),
                                    iconColor: Cartoon.onSurface(
                                      const Color(0xFF4A4080),
                                    ),
                                    title: l10n.midJoinCreateOption,
                                    description: isRanked
                                        ? null
                                        : l10n.midJoinCreateOptionHint,
                                    value: allowMidGameJoin,
                                    // Ranked rooms hold no bots, so there is never
                                    // a seat to take over.
                                    enabled: !isRanked && allowSpectators,
                                    onChanged: (v) =>
                                        setState(() => allowMidGameJoin = v),
                                  ),
                                  if (selectedGameType != 'love_letter' &&
                                      context
                                              .read<GameService>()
                                              .authProvider !=
                                          'local')
                                    optionCard(
                                      art: const RankedIcon(),
                                      iconColor: const Color(0xFFD9A036),
                                      title: l10n.lobbyRanked,
                                      description:
                                          selectedGameType == 'skull_king'
                                          ? l10n.lobbyRankedDescSk
                                          : selectedGameType == 'mighty'
                                          ? l10n.lobbyRankedDescMighty
                                          : l10n.lobbyRankedDesc,
                                      value: isRanked,
                                      onChanged: (v) => setState(() {
                                        isRanked = v;
                                        if (isRanked) {
                                          isPrivate = false;
                                          passwordController.clear();
                                          targetScoreController.text =
                                              selectedGameType == 'mighty'
                                              ? '50'
                                              : '1000';
                                        }
                                      }),
                                    ),
                                ]),
                                sectionTitle(l10n.lobbyGameSettings),
                                group([
                                  numberRow(
                                    label: l10n.lobbyTimeLimit,
                                    controller: timeLimitController,
                                    maxDigits: 3,
                                    hint: l10n.lobbyTimeLimitRange,
                                    suffix: l10n.lobbySuffixSeconds,
                                  ),
                                  if (selectedGameType == 'tichu' ||
                                      selectedGameType == 'mighty')
                                    numberRow(
                                      label: l10n.lobbyTargetScore,
                                      controller: targetScoreController,
                                      maxDigits: 5,
                                      enabled: !isRanked,
                                      hint: isRanked
                                          ? (selectedGameType == 'mighty'
                                                ? l10n.lobbyTargetScoreFixedMighty
                                                : l10n.lobbyTargetScoreFixed)
                                          : (selectedGameType == 'mighty'
                                                ? l10n.lobbyTargetScoreRangeMighty
                                                : l10n.lobbyTargetScoreRange),
                                      suffix: l10n.lobbySuffixPoints,
                                    ),
                                ]),
                                // The info box that sat here restated things already on
                                // screen: the ranked rules are the ranked toggle's own
                                // description, and the valid ranges are the fields'
                                // placeholders (out-of-range input is clamped anyway).
                                if (errorText != null) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Cartoon.surface(
                                        const Color(0xFFFFECEC),
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: const Color(0xFFF2B3B3),
                                      ),
                                    ),
                                    child: Text(
                                      errorText!,
                                      style: TextStyle(
                                        fontSize: TypeScale.caption,
                                        color: Cartoon.onSurface(
                                          const Color(0xFFB54A4A),
                                        ),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                          child: SafeArea(
                            top: false,
                            child: CartoonButton(
                              height: 52,
                              color: Cartoon.popupAccent,
                              onPressed: () {
                                final name = controller.text.trim().isEmpty
                                    ? randomName
                                    : controller.text.trim();
                                final password = passwordController.text.trim();
                                if (name.isEmpty) {
                                  dialogSetState?.call(
                                    () => errorText = l10n.lobbyEnterRoomName,
                                  );
                                  return;
                                }
                                if (isPrivate && password.length < 4) {
                                  dialogSetState?.call(
                                    () =>
                                        errorText = l10n.lobbyPasswordTooShort,
                                  );
                                  return;
                                }
                                final turnTimeLimit =
                                    (int.tryParse(
                                              timeLimitController.text.trim(),
                                            ) ??
                                            30)
                                        .clamp(10, 999);
                                final targetScore = isRanked
                                    ? (selectedGameType == 'mighty' ? 50 : 1000)
                                    : selectedGameType == 'mighty'
                                    ? (int.tryParse(
                                                targetScoreController.text
                                                    .trim(),
                                              ) ??
                                              50)
                                          .clamp(10, 500)
                                    : (int.tryParse(
                                                targetScoreController.text
                                                    .trim(),
                                              ) ??
                                              1000)
                                          .clamp(100, 20000);
                                context.read<GameService>().createRoom(
                                  name,
                                  password: isPrivate ? password : '',
                                  isRanked: isRanked,
                                  turnTimeLimit: turnTimeLimit,
                                  targetScore: targetScore,
                                  gameType: selectedGameType,
                                  maxPlayers: selectedGameType == 'skull_king'
                                      ? 6
                                      : selectedGameType == 'mighty'
                                      ? 6
                                      : selectedGameType == 'love_letter'
                                      ? 4
                                      : 4,
                                  skExpansions: selectedGameType == 'skull_king'
                                      ? skExpansionsSelected.toList()
                                      : const [],
                                  allowSpectators: allowSpectators,
                                  allowMidGameJoin: allowMidGameJoin,
                                );
                                Navigator.pop(context);
                                setState(() => _inRoom = true);
                              },
                              child: CartoonButton.label(
                                l10n.lobbyCreateRoom,
                                size: TypeScale.title,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeColors = context.watch<GameService>().themeGradient;
    final missionGame = context.read<GameService>();
    // 로비가 그려질 때마다 한 프레임 뒤에 확인한다: 미션 상태 요청, 안내 말풍선 띄우기·치우기.
    final landscapeNow =
        !kIsWeb && MediaQuery.of(context).orientation == Orientation.landscape;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // The desktop bar is on top, as in landscape: the bubble points up.
      _syncMissionHint(missionGame, landscapeNow || isWideWeb(context));
    });
    // Same call the game screen makes: the landscape variants are built for a
    // tablet held sideways, and the app no longer rotates at all, so on the web
    // they are the only place that code runs — untested by everyone else. It
    // shows: the landscape lobby packs notices and errors into a bordered
    // utility box, which is not how the app has ever presented them.
    final isLandscape =
        !kIsWeb && MediaQuery.of(context).orientation == Orientation.landscape;
    return Theme(
      data: cartoonTheme(Theme.of(context)),
      child: ConnectionOverlay(
        child: PopScope(
          // Never let the pop through: on the web that would walk the browser
          // off the site mid-session, and on Android it would drop to the home
          // screen. What back MEANS is decided below instead.
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            // In a waiting room, back is the header's ← — the one thing on this
            // screen there is to back out of. Anywhere else (the lobby itself,
            // the login form) there is nothing behind, so it stays a no-op
            // rather than doing something surprising.
            //
            // Games and the spectator view are other screens with their own
            // PopScope; they still swallow it, so nobody leaves a live hand by
            // reaching for the back button.
            final game = context.read<GameService>();
            if (!_inRoom && game.currentDestination == AppDestination.lobby) {
              return;
            }
            _leaveRoom(game);
          },
          child: Scaffold(
            // On the web the engine has already shrunk its canvas to the visual
            // viewport by the time the keyboard is up, so letting the Scaffold
            // subtract viewInsets on top of that takes the keyboard height off
            // twice and leaves an empty band above the keyboard. Native keeps the
            // default, where the inset is the only thing doing the resizing.
            // Only the room types into the screen itself (its chat). The
            // lobby list behind a popup has nothing to lift, and squeezed by
            // the keyboard it overflows.
            resizeToAvoidBottomInset: kIsWeb || !_inRoom ? false : null,
            body: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: themeColors,
                ),
              ),
              // 아래 안전영역은 화면이 직접 채운다 — 로비 하단 탭이 그 영역까지
              // 이어져야 해서, 여기서 비워 두면 탭 밑에 배경색 띠가 보였다.
              child: Consumer<GameService>(
                builder: (context, game, _) {
                  // Handle duplicate login kick
                  if (game.duplicateLoginKicked) {
                    WidgetsBinding.instance.addPostFrameCallback((_) async {
                      if (!mounted) return;
                      if (!game.consumeDuplicateLoginKick()) return;
                      final session = context.read<SessionService>();
                      final messenger = ScaffoldMessenger.of(context);
                      final duplicateLoginMessage = L10n.of(
                        context,
                      ).lobbyDuplicateLoginKicked;
                      // Browser tabs share what is saved, so signing out here
                      // would also sign out the tab that just took over.
                      if (kIsWeb) {
                        session.resetToLoginState(suppressAutoRestore: true);
                      } else {
                        await session.logout();
                      }
                      if (!mounted) return;
                      messenger.showSnackBar(
                        appToastBar(
                          duplicateLoginMessage,
                          tone: ToastTone.error,
                        ),
                      );
                    });
                  }
                  // Show room invite dialog if any
                  if (game.hasRoomInvites) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      final invite = game.firstRoomInvite;
                      if (invite == null) return;
                      game.dismissInvite(0);
                      _showRoomInviteDialog(invite, game);
                    });
                  }

                  // Sync local room flag with server state
                  if (!game.hasRoom && _inRoom) {
                    _inRoom = false;
                    // Back on the lobby: re-check for a reply popup deferred
                    // while in a room (no further notify is guaranteed).
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => _onInquiryUpdate(),
                    );
                  }
                  // Spectators land here too now — the waiting room is one
                  // screen for both.
                  if (game.isInRoomWithoutGame && !_inRoom) {
                    _inRoom = true;
                  }

                  final destination = game.currentDestination;

                  if (destination != AppDestination.lobby || _inRoom) {
                    _inRoom = true;
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: WaitingRoomBackground(
                            image: context
                                .watch<AppAssetsService>()
                                .backgroundImage,
                          ),
                        ),
                        Positioned.fill(
                          child: SafeArea(
                            bottom: false,
                            child: _buildRoomView(game),
                          ),
                        ),
                      ],
                    );
                  }
                  if (isWideWeb(context)) return _buildWebLobby(game);
                  final lobby = _buildLobbyView(game, isLandscape: isLandscape);
                  Widget content = lobby;
                  if (kIsWeb) {
                    content = Center(
                      child: SizedBox(
                        width: math.min(MediaQuery.sizeOf(context).width, 720),
                        child: content,
                      ),
                    );
                  }
                  return Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: ScenicBackdrop(
                          image: context
                              .watch<AppAssetsService>()
                              .backgroundImage,
                          // Landscape: the art is the whole left side.
                          height: isLandscape
                              ? MediaQuery.sizeOf(context).height
                              : MediaQuery.paddingOf(context).top +
                                    _scenicSheetTop(context) +
                                    24,
                          fadeTo: _scenicPanel(game).first,
                        ),
                      ),
                      Positioned.fill(child: content),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A bottom sheet on a phone, a dialog in the middle of a computer screen.
  void _presentForm(WidgetBuilder builder) {
    if (isDesktopWeb) {
      showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          backgroundColor: Colors.transparent,
          child: builder(context),
        ),
      );
      return;
    }
    showSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Closed by the X or the barrier. A drag would skip the keyboard-first
      // dismissal in the form.
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: builder,
    );
  }

  // ───────────── desktop browser ─────────────

  /// The same art, paper panels and room cards as the phone lobby, laid out as
  /// a web page: navigation across the top, then filters, rooms and friends.
  Widget _buildWebLobby(GameService game) {
    final panel = _lobbyPanel(game, BorderRadius.circular(24));
    return Stack(
      children: [
        Positioned.fill(
          child: ScenicBackdrop(
            image: context.watch<AppAssetsService>().backgroundImage,
            height: MediaQuery.sizeOf(context).height,
            fadeTo: const Color(0x00000000),
          ),
        ),
        Positioned.fill(
          child: Column(
            children: [
              WebNavBar(
                current: WebTab.home,
                missionLink: _missionLink,
                onMissions: () {
                  _hideMissionHint();
                  WebNavBar.go(context, (_) => const MissionsScreen());
                },
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1320),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 230,
                            child: _buildWebSidebar(game, panel),
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: _buildWebRooms(game, panel)),
                          // Friends give way first as the window narrows.
                          if (MediaQuery.sizeOf(context).width >= 1180) ...[
                            const SizedBox(width: 16),
                            SizedBox(
                              width: 270,
                              child: _buildWebPanel(
                                panel,
                                title: L10n.of(context).friendsTitle,
                                child: FriendsRail(
                                  onTapName: (name) =>
                                      _showUserProfileDialog(name, game),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWebPanel(
    BoxDecoration decoration, {
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      decoration: decoration,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Cartoon.text(size: TypeScale.headline),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          Expanded(
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ],
      ),
    );
  }

  Widget _buildWebSidebar(GameService game, BoxDecoration panel) {
    final l10n = L10n.of(context);
    Widget filter(String? type, String label) {
      final selected = _roomGameFilter == type;
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: selected ? Cartoon.orange : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _roomGameFilter = type),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Image.asset(gameTypeAsset(type), width: 36, height: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: Cartoon.text(
                        size: TypeScale.title,
                        color: selected ? Colors.white : Cartoon.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: panel,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScenicPrimaryButton(
            label: l10n.lobbyCreateRoom,
            onTap: _showCreateRoomDialog,
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(
              children: [
                filter(null, l10n.lobbyFilterAll),
                filter('tichu', l10n.lobbyTichu),
                filter('mighty', l10n.rankingMighty),
                filter('skull_king', l10n.lobbySkullKing),
                filter('love_letter', l10n.lobbyLoveLetter),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebRooms(GameService game, BoxDecoration panel) {
    final rooms =
        filterRoomsByGame(game.roomList, _roomGameFilter, (r) => r.gameType)
          ..sort((a, b) {
            if (a.gameInProgress == b.gameInProgress) return 0;
            return a.gameInProgress ? 1 : -1;
          });
    final Widget list;
    if (!game.roomListReceived) {
      list = _buildRoomListLoading();
    } else if (rooms.isEmpty) {
      list = game.roomList.isEmpty
          ? _buildEmptyRoomList()
          : _buildEmptyState(L10n.of(context).lobbyNoRoomsForFilter);
    } else {
      list = LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= 640 ? 2 : 1;
          final width = (box.maxWidth - 28 - 12 * (columns - 1)) / columns;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final room in rooms)
                  SizedBox(
                    key: ValueKey('room-${room.id}'),
                    width: width,
                    child: _buildRoomItem(room, scenic: true),
                  ),
              ],
            ),
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._lobbyBanners(game),
        Expanded(
          child: _buildWebPanel(
            panel,
            title: L10n.of(context).lobbyWebRooms,
            trailing: _RefreshChip(onTap: game.requestRoomList),
            child: list,
          ),
        ),
      ],
    );
  }

  Widget _buildLobbyView(GameService game, {required bool isLandscape}) =>
      isLandscape ? _buildScenicLandscape(game) : _buildScenicLobby(game);

  List<Widget> _lobbyBanners(GameService game) => [
    if (game.matchIncoming) _buildMatchIncomingBanner(),
    if (game.hasMaintenanceNotice) _buildMaintenanceBanner(game),
    if (game.inquiryBannerMessage != null) _buildInquiryBanner(game),
    if (game.errorMessage != null) _buildErrorBanner(game.errorMessage!),
  ];

  /// Raises the panel when the list is dragged down it, and lowers it on a
  /// pull at the top. Only a finger moves it: raising the panel makes the list
  /// taller, and the scroll correction that follows must not undo it.
  bool _onRoomScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    bool? raise;
    if (n is ScrollUpdateNotification && n.dragDetails != null) {
      final delta = n.scrollDelta ?? 0;
      if (delta > 0 && n.metrics.pixels > 8) raise = true;
      if (delta < 0 && n.metrics.pixels <= 0) raise = false;
    } else if (n is OverscrollNotification &&
        n.dragDetails != null &&
        n.overscroll < 0) {
      raise = false;
    }
    if (raise != null && raise != _lobbyRaised) {
      setState(() => _lobbyRaised = raise!);
    }
    return false;
  }

  Widget _buildScenicRooms(GameService game) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: RefreshIndicator(
      onRefresh: () async {
        game.requestRoomList();
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: !game.roomListReceived
          ? _buildRoomListLoading()
          : (game.roomList.isEmpty
                ? _buildEmptyRoomList()
                : _buildRoomList(game.roomList, scenic: true)),
    ),
  );

  Widget _buildCreateRow(GameService game) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Row(
      children: [
        _RefreshChip(onTap: game.requestRoomList),
        const SizedBox(width: 12),
        Expanded(
          child: ScenicPrimaryButton(
            label: L10n.of(context).lobbyCreateRoom,
            onTap: _showCreateRoomDialog,
          ),
        ),
      ],
    ),
  );

  BoxDecoration _lobbyPanel(GameService game, BorderRadius radius) =>
      BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _scenicPanel(game),
        ),
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x473C1420),
            blurRadius: 24,
            offset: Offset(0, -6),
          ),
        ],
      );

  /// Sideways: the art, the HUD and the ways out on the left, the rooms in a
  /// panel on the right.
  Widget _buildScenicLandscape(GameService game) {
    final side = (MediaQuery.sizeOf(context).width * 0.42).clamp(330.0, 400.0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: side,
          child: Column(
            children: [
              SafeArea(
                bottom: false,
                right: false,
                child: _buildScenicHud(game),
              ),
              const Spacer(),
              _buildCreateRow(game),
              _buildLobbyBottomNav(game),
            ],
          ),
        ),
        Expanded(
          child: DecoratedBox(
            decoration: _lobbyPanel(
              game,
              const BorderRadius.horizontal(left: Radius.circular(28)),
            ),
            child: SafeArea(
              left: false,
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  _buildGameMedals(),
                  const SizedBox(height: 6),
                  ..._lobbyBanners(game),
                  Expanded(child: _buildScenicRooms(game)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Where the panel starts, measured from under the status bar.
  double _scenicSheetTop(BuildContext context) =>
      (MediaQuery.sizeOf(context).height * 0.34).clamp(200.0, 340.0);

  /// An equipped theme colours the panel; without one it is plain paper.
  List<Color> _scenicPanel(GameService game) =>
      game.equippedTheme == null ? scenicPaper : game.themeGradient;

  Widget _buildScenicLobby(GameService game) {
    return Column(
      children: [
        Expanded(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildScenicHud(game),
                // The image shows through this gap. 72 is the HUD, 30 the
                // half of the medals that sits above the panel.
                AnimatedContainer(
                  key: const ValueKey('lobby-art-gap'),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  height: _lobbyRaised ? 8 : _scenicSheetTop(context) - 72 - 30,
                ),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        top: 30,
                        child: DecoratedBox(
                          decoration: _lobbyPanel(
                            game,
                            const BorderRadius.vertical(
                              top: Radius.circular(28),
                            ),
                          ),
                        ),
                      ),
                      Column(
                        children: [
                          _buildGameMedals(),
                          const SizedBox(height: 6),
                          ..._lobbyBanners(game),
                          Expanded(
                            child: NotificationListener<ScrollNotification>(
                              onNotification: _onRoomScroll,
                              child: _buildScenicRooms(game),
                            ),
                          ),
                          _buildCreateRow(game),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _buildLobbyBottomNav(game),
      ],
    );
  }

  Widget _buildScenicHud(GameService game) {
    // Its place has a fixed size; very large text is capped there.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: Builder(builder: (context) => _buildScenicHudBody(game)),
    );
  }

  Widget _buildScenicHudBody(GameService game) {
    void open(Widget screen) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    final l10n = L10n.of(context);
    return SizedBox(
      height: 72,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        // Measured here: in landscape the header gets only part of the screen.
        child: LayoutBuilder(
          builder: (context, box) {
            // What is left once the buttons and the smallest avatar chip have
            // had theirs.
            final goldRoom = math.max(48.0, box.maxWidth - 212);
            return Row(
              children: [
                Expanded(
                  // On a very narrow phone there is no room for the name beside the
                  // avatar, and an empty stub of a pill is worse than none.
                  child: LayoutBuilder(
                    builder: (_, c) {
                      // Avatar, gap and the level line: about 110 at the least.
                      final named = c.maxWidth >= 112;
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: ScenicHudChip(
                          semanticLabel: l10n.lobbyMyProfile,
                          onTap: () =>
                              _showUserProfileDialog(game.playerName, game),
                          padding: EdgeInsets.fromLTRB(3, 0, named ? 14 : 3, 0),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipOval(
                                child: ColoredBox(
                                  color: const Color(0xFFFFE2A8),
                                  child: ProfileAvatar(
                                    photoUrl: game.resolvePhotoUrl(
                                      game.myPhotoUrl,
                                    ),
                                    size: 36,
                                    borderRadius: 0,
                                    fallback: Image.asset(
                                      'assets/dragon_head.webp',
                                      width: 36,
                                      height: 36,
                                    ),
                                  ),
                                ),
                              ),
                              if (named) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: ScenicNameAndLevel(
                                    name: game.playerName,
                                    level: game.level,
                                    expTotal: game.expTotal,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (game.unreadMailCount > 0) ...[
                  const SizedBox(width: 8),
                  ScenicHudChip(
                    width: 44,
                    semanticLabel: l10n.mailboxTitle,
                    onTap: () => open(const MailboxScreen()),
                    child: Badge(
                      label: Text(
                        game.unreadMailCount > 9
                            ? '9+'
                            : '${game.unreadMailCount}',
                      ),
                      child: const UiIcon('mail', size: 28),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                ScenicHudChip(
                  width: 44,
                  semanticLabel: l10n.rulesTitle,
                  onTap: () => openRules(context),
                  child: const RulebookIcon(size: 28),
                ),
                const SizedBox(width: 8),
                ScenicHudChip(
                  onTap: () => showGoldHistoryDialog(context, game),
                  padding: const EdgeInsets.fromLTRB(8, 0, 14, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GoldIcon(size: 26, amount: game.gold),
                      const SizedBox(width: 6),
                      // The rest of the row is fixed, so a long balance shrinks
                      // rather than pushing past the edge.
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: goldRoom),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            game.walletLoaded ? _headerGold(game.gold) : '…',
                            maxLines: 1,
                            style: Cartoon.text(
                              size: TypeScale.title,
                              color: scenicHudInk,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildGameMedals() {
    final l10n = L10n.of(context);
    Widget medal(String? type, String label) => Expanded(
      child: GameMedal(
        asset: gameTypeAsset(type),
        label: label,
        selected: _roomGameFilter == type,
        // Tapping the selected game again goes back to 전체.
        onTap: () => setState(
          () => _roomGameFilter = _roomGameFilter == type ? null : type,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          medal(null, l10n.lobbyFilterAll),
          medal('tichu', l10n.lobbyTichu),
          medal('mighty', l10n.rankingMighty),
          medal('skull_king', l10n.lobbySkullKing),
          medal('love_letter', l10n.lobbyLoveLetter),
        ],
      ),
    );
  }

  String _headerGold(int n) => n.abs() < 1000000
      ? _withCommas(n)
      : '${(n / 1000000).toStringAsFixed(n.abs() < 10000000 ? 2 : 1)}M';

  String _withCommas(int n) => n.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  /// 하단 탭: 상점 · 친구 · 랭킹 · 미션 · 설정. 내 프로필은 위쪽 아바타. 아이콘만 있던 헤더 버튼에
  /// 글자를 붙여, 처음 온 사람도 무엇인지 알 수 있게 했다. 누르는 동작과 배지는
  /// 예전 헤더 버튼을 그대로 가져온다.
  Widget _buildLobbyBottomNav(GameService game) {
    // Its place has a fixed size; very large text is capped there.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: Builder(builder: (context) => _buildLobbyBottomNavBody(game)),
    );
  }

  Widget _buildLobbyBottomNavBody(GameService game) {
    final l10n = L10n.of(context);
    final buttons = _buildLobbyActionButtons(game, 40, dock: true);
    final labels = [
      l10n.shopTitle,
      l10n.friendsTitle,
      l10n.rankingTitle,
      l10n.missionsTitle,
      l10n.settingsTitle,
    ];
    // Always there: it is the floor of the lobby, not something that arrives.
    return Container(
      padding: EdgeInsets.fromLTRB(
        2,
        8,
        2,
        6 + MediaQuery.paddingOf(context).bottom,
      ),
      color: scenicDock,
      child: Row(
        children: [
          for (var i = 0; i < buttons.length; i++)
            Expanded(
              // A long word gets a wider slot, so it is not the one shrunk
              // until it cannot be read.
              flex: labels[i].length.clamp(8, 13),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  buttons[i],
                  // Shrinks rather than cuts: "Einstellungen" is long.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        style: Cartoon.text(
                          size: TypeScale.caption,
                          color: scenicDockInk,
                        ),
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

  // ───────────── 오늘의 미션 안내(뱃지 + 말풍선) ─────────────

  void _hideMissionHint() {
    _missionHintTimer?.cancel();
    _missionHintTimer = null;
    _missionHint?.remove();
    _missionHint = null;
  }

  /// 미션 상태를 받아 오고, 오늘 미션을 안 골랐으면 안내를 띄우고, 조건이 사라지면 치운다.
  void _syncMissionHint(GameService game, bool landscape) {
    if (!game.isLoggedIn) return;
    final inLobby =
        !_inRoom &&
        !game.hasRoom &&
        game.currentDestination == AppDestination.lobby;
    // 상태가 없거나 날이 바뀌었으면 (너무 자주는 말고) 다시 받는다.
    if (inLobby && game.missionsNeedRefresh && !game.missionsLoading) {
      final last = _missionsRequestedAt;
      if (last == null || DateTime.now().difference(last).inSeconds >= 30) {
        _missionsRequestedAt = DateTime.now();
        game.requestMissions();
      }
    }
    final resetKey = game.missionsState?.resetAtUtc?.toIso8601String();
    // 계정이 바뀌면 다른 키가 되어야 한다 — 위 선언 머리말 참고.
    final dayKey = resetKey == null ? null : '${game.playerName}@$resetKey';
    final wanted =
        inLobby &&
        game.hasUnpickedMissionsToday &&
        dayKey != null &&
        _missionHintShownFor != dayKey;
    if (_missionHint != null && !(inLobby && game.hasUnpickedMissionsToday)) {
      _hideMissionHint(); // 골랐거나 로비를 떠났다
      return;
    }
    if (!wanted || _missionHint != null) return;
    _missionHintShownFor = dayKey;
    final l10n = L10n.of(context);
    _missionHint = OverlayEntry(
      builder: (_) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _missionLink,
          showWhenUnlinked: false,
          // 세로: 하단 탭 위에서 꼬리가 아래를 가리킨다. 가로: 상단 버튼 아래에서 위를 가리킨다.
          targetAnchor: landscape
              ? Alignment.bottomCenter
              : Alignment.topCenter,
          followerAnchor: landscape
              ? Alignment.topCenter
              : Alignment.bottomCenter,
          offset: Offset(0, landscape ? 8 : -8),
          child: HintBubble(
            text: l10n.missionsPickHint,
            pointsDown: !landscape,
            onTap: () {
              _hideMissionHint();
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MissionsScreen()),
              );
            },
          ),
        ),
      ),
    );
    Overlay.of(context).insert(_missionHint!);
    _missionHintTimer = Timer(const Duration(seconds: 7), _hideMissionHint);
  }

  List<Widget> _buildLobbyActionButtons(
    GameService game,
    double box, {
    bool dock = false,
  }) {
    final attendance = game.attendanceState;
    // Never on the web: the attendance banner inside the shop is hidden there
    // (the daily reward needs a rewarded ad, and AdMob has no web build), so a
    // dot pointing at it would send players to a screen with nothing to claim.
    // Same condition as _shouldShowAttendanceBanner in shop_screen.
    final attendanceUnclaimed =
        !kIsWeb && attendance != null && attendance['claimedToday'] != true;
    return [
      Stack(
        children: [
          _buildIconButton(
            art: 'shop',
            color: const Color(0xFFFFB74D),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ShopScreen()),
              );
            },
            box: box,
            flat: dock,
          ),
          if (attendanceUnclaimed)
            Positioned(
              right: 4,
              top: 4,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Cartoon.onSurface(const Color(0xFFE53935)),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Cartoon.surface(Colors.white),
                    width: 1.5,
                  ),
                ),
              ),
            ),
        ],
      ),
      Stack(
        children: [
          _buildIconButton(
            art: 'people',
            color: Cartoon.onSurface(const Color(0xFF7E57C2)),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FriendsScreen()),
              );
            },
            box: box,
            flat: dock,
          ),
          if ((game.pendingFriendRequestCount + game.totalUnreadDmCount) > 0)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Cartoon.onSurface(const Color(0xFFE53935)),
                  shape: BoxShape.circle,
                ),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                child: Text(
                  '${game.pendingFriendRequestCount + game.totalUnreadDmCount}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: TypeScale.caption,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
      _buildIconButton(
        art: 'trophy',
        color: const Color(0xFF81C784),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const RankingScreen()),
          );
        },
        box: box,
        flat: dock,
      ),
      // 미션 — 토큰을 모아 토큰 상점에서 꾸미기를 산다.
      // 뱃지: 새로 깬 미션이 있으면 숫자, 오늘 미션을 아직 안 골랐으면 빨간 점.
      CompositedTransformTarget(
        link: _missionLink,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            _buildIconButton(
              art: 'mission',
              color: const Color(0xFFFF8A65),
              onTap: () {
                _hideMissionHint();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MissionsScreen()),
                );
              },
              box: box,
              flat: dock,
            ),
            if (game.missionBadgeCount > 0)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Cartoon.onSurface(const Color(0xFFE53935)),
                    borderRadius: const BorderRadius.all(Radius.circular(999)),
                    border: Border.all(
                      color: Cartoon.surface(Colors.white),
                      width: 1.5,
                    ),
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 18,
                    minHeight: 18,
                  ),
                  child: Text(
                    game.missionBadgeCount > 9
                        ? '9+'
                        : '${game.missionBadgeCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: TypeScale.caption,
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else if (game.hasUnpickedMissionsToday)
              Positioned(
                right: 2,
                top: 2,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: Cartoon.onSurface(const Color(0xFFE53935)),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Cartoon.surface(Colors.white),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      // Own profile, in the slot the rulebook used to sit in. The rulebook
      // moved into settings: it is read once and then never again, while your
      // own profile is the thing you actually reach for from the lobby.
      // Shows the player's photo when they have one so the row reads as
      // "you" rather than as another generic icon.
      if (!dock) _buildMyProfileButton(game, box),
      Stack(
        clipBehavior: Clip.none,
        children: [
          _buildIconButton(
            art: 'settings',
            color: Cartoon.onSurface(const Color(0xFF9E9E9E)),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(
                    onShowMyProfile: (settingsCtx) {
                      final game = context.read<GameService>();
                      _showUserProfileDialog(
                        game.playerName,
                        game,
                        dialogContext: settingsCtx,
                      );
                    },
                  ),
                ),
              );
            },
            box: box,
            flat: dock,
          ),
          // Badge covers BOTH unread notices and unread inquiry replies, so an
          // answered inquiry is discoverable on the room-list page (settings →
          // 문의내역) instead of relying on the transient banner.
          if (game.unreadNoticeCount +
                  game.unreadInquiryReplyCount +
                  game.unreadMailCount >
              0)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: Cartoon.onSurface(const Color(0xFFE53935)),
                  borderRadius: BorderRadius.all(Radius.circular(999)),
                ),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                child: Text(
                  (game.unreadNoticeCount +
                              game.unreadInquiryReplyCount +
                              game.unreadMailCount) >
                          9
                      ? '9+'
                      : '${game.unreadNoticeCount + game.unreadInquiryReplyCount + game.unreadMailCount}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: TypeScale.caption,
                    fontWeight: FontWeight.w800,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
    ];
  }

  Widget _buildMatchIncomingBanner() {
    // A deploy is moving our match to this server. It lands here when the
    // round in progress on the old one finishes, and the server puts us back
    // in automatically — so say that rather than leave the lobby looking like
    // the game disappeared.
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Cartoon.surface(const Color(0xFFDEDBFA)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF9A8FE8)),
      ),
      child: Row(
        children: [
          // Not a spinner: nothing is loading here and the wait is on the
          // other server finishing its round. This says "your game is being
          // moved here", which is what is actually happening.
          Icon(
            Icons.swap_horiz_rounded,
            size: 20,
            color: Cartoon.onSurface(const Color(0xFF4A4080)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              L10n.of(context).lobbyMatchIncoming,
              style: TextStyle(
                fontSize: TypeScale.body,
                fontWeight: FontWeight.w600,
                color: Cartoon.onSurface(const Color(0xFF4A4080)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMaintenanceBanner(GameService game) {
    String timeText = '';
    if (game.maintenanceStart != null && game.maintenanceEnd != null) {
      try {
        final start = DateTime.parse(game.maintenanceStart!).toLocal();
        final end = DateTime.parse(game.maintenanceEnd!).toLocal();
        String fmt(DateTime d) =>
            '${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
        timeText = '${fmt(start)} ~ ${fmt(end)}';
      } catch (_) {}
    }
    return _noticeBar(
      icon: Icons.construction_rounded,
      color: Cartoon.yellow,
      text: game.maintenanceMessage.isNotEmpty
          ? game.maintenanceMessage
          : L10n.of(context).lobbyMaintenanceDefault,
      subText: timeText,
      userText: game.maintenanceMessage.isNotEmpty,
    );
  }

  /// 로비 위쪽 알림 줄(점검·문의 답변·오류) 공통 모양: 색 아이콘 칩 + 글자, 옅은 바탕에
  /// 얇은 테두리. 상자를 늘리지 않으려고 그림자는 없다.
  Widget _noticeBar({
    required IconData icon,
    required Color color,
    required String text,
    String subText = '',
    bool userText = false,
    Widget? trailing,
  }) {
    final style = userText
        ? Cartoon.userText(size: TypeScale.bodyLarge)
        : Cartoon.text(size: TypeScale.bodyLarge, height: 1.25);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: BoxDecoration(
        color: Cartoon.tint(color, 0.75),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Cartoon.hairline),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: Cartoon.hairline),
            ),
            child: Icon(icon, color: Cartoon.ink, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: style),
                if (subText.isNotEmpty)
                  Text(
                    subText,
                    style: Cartoon.text(
                      size: TypeScale.body,
                      color: Cartoon.ink.withValues(alpha: 0.78),
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _buildInquiryBanner(GameService game) {
    return _noticeBar(
      icon: Icons.mark_email_read_rounded,
      color: Cartoon.blue,
      text: localizeInquiryBanner(game.inquiryBannerMessage, L10n.of(context)),
      trailing: CartoonPressable(
        scale: 0.85,
        onTap: () => game.requestInquiries(),
        child: Padding(
          padding: EdgeInsets.all(4),
          child: Icon(Icons.refresh_rounded, size: 22, color: Cartoon.ink),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return _noticeBar(
      icon: Icons.warning_rounded,
      color: Cartoon.red,
      text: localizeServiceMessage(message, L10n.of(context)),
    );
  }

  // removed separate spectate list; in-progress rooms are shown inline

  // Scrollable so RefreshIndicator can pull even when the content doesn't fill
  // the viewport.
  Widget _fillScrollable(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(child: child),
        ),
      ),
    );
  }

  Widget _buildRoomListLoading() {
    return _fillScrollable(
      Padding(
        padding: EdgeInsets.all(24),
        child: CircularProgressIndicator(
          color: Cartoon.onSurface(const Color(0xFF8A7A72)),
        ),
      ),
    );
  }

  Widget _buildEmptyRoomList() =>
      _buildEmptyState(L10n.of(context).lobbyEmptyRoomList);

  /// 방이 없을 때: 졸고 있는 마스코트. 방 만들기 버튼은 목록 아래에 이미 있으니
  /// 여기엔 따로 두지 않는다 (같은 버튼이 두 개 보이던 문제).
  Widget _buildEmptyState(String message) {
    return _fillScrollable(
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CartoonFloat(
              amplitude: 8,
              child: Image.asset(
                'assets/dragon_head.webp',
                width: 96,
                height: 96,
                color: Colors.white.withValues(alpha: 0.35),
                colorBlendMode: BlendMode.modulate,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Zzz…',
              style: Cartoon.text(
                size: TypeScale.headline,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Cartoon.text(size: TypeScale.title, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomList(List<Room> allRooms, {bool scenic = false}) {
    final rooms = filterRoomsByGame(
      allRooms,
      _roomGameFilter,
      (r) => r.gameType,
    );
    if (rooms.isEmpty) {
      return _buildEmptyState(L10n.of(context).lobbyNoRoomsForFilter);
    }
    // Waiting rooms on top, in-progress rooms at the bottom.
    // Stable sort so server-provided order is preserved within each group.
    final sorted = [...rooms]
      ..sort((a, b) {
        if (a.gameInProgress == b.gameInProgress) return 0;
        return a.gameInProgress ? 1 : -1;
      });
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      // 떠 있는 방 만들기 버튼 밑으로 마지막 카드가 가려지지 않게.
      padding: EdgeInsets.only(top: 4, bottom: scenic ? 4 : 92),
      itemCount: sorted.length,
      // 줄 아래 구분선은 각 줄이 직접 그린다 — 방이 하나뿐이어도 아래 선이 남도록.
      separatorBuilder: (_, _) => const SizedBox.shrink(),
      itemBuilder: (context, index) {
        final room = sorted[index];
        // 새로 나타난 방만 통통 등장한다 (id 로 구분). 처음 목록이 뜰 때는
        // 위에서부터 차례로.
        return CartoonEntrance(
          key: ValueKey('room-${room.id}'),
          delay: Duration(milliseconds: 45 * index.clamp(0, 6)),
          from: const Offset(0, 22),
          child: scenic
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildRoomItem(room, scenic: true),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildRoomItem(room),
                    Divider(
                      height: 1,
                      thickness: 1.5,
                      indent: 8,
                      endIndent: 8,
                      color: Cartoon.ink.withValues(alpha: 0.12),
                    ),
                  ],
                ),
        );
      },
    );
  }

  /// 스컬킹 확장팩의 테마 색(크라켄 보라·흰고래 파랑·약탈 금색)과 이모지.
  Color _skExpansionStrongColor(String expansionId) {
    switch (expansionId) {
      case 'kraken':
        return Cartoon.onSurface(const Color(0xFF7B3FC4));
      case 'white_whale':
        return Cartoon.onSurface(const Color(0xFF1E88D6));
      case 'loot':
        return const Color(0xFFE29A00);
      case 'pirate_abilities':
        return Cartoon.onSurface(const Color(0xFFC0392B));
      default:
        return Cartoon.onSurface(const Color(0xFF6A5A52));
    }
  }

  String _skExpansionEmoji(String expansionId) {
    switch (expansionId) {
      case 'kraken':
        return '🐙';
      case 'white_whale':
        return '🐳';
      case 'loot':
        return '💰';
      case 'pirate_abilities':
        return '🏴‍☠️';
      default:
        return '';
    }
  }

  String _skExpansionShortLabel(String expansionId, L10n l10n) {
    switch (expansionId) {
      case 'kraken':
        return l10n.lobbyExpKrakenShort;
      case 'white_whale':
        return l10n.lobbyExpWhaleShort;
      case 'loot':
        return l10n.lobbyExpLootShort;
      case 'pirate_abilities':
        return l10n.lobbyExpPirateShort;
      default:
        return expansionId;
    }
  }

  Widget _buildRoomItem(Room room, {bool scenic = false}) {
    final isInProgress = room.gameInProgress;
    final isSK = room.isSkullKing;
    final isLL = room.gameType == 'love_letter';
    final isMighty = room.gameType == 'mighty';
    final l10n = L10n.of(context);

    // Only the left strip and the game badge carry the game's colour. Every game
    // used to repaint the whole row — background, border, name, subtitle, and a
    // second variant for in-progress — so eight colour sets turned the list into
    // a swatch chart and nothing stood out inside a row.
    final Color stripColor;
    final Color badgeBgColor;
    final String badgeText;
    const badgeTextColor = Colors.white;

    // Both take the shared palette — these were a fourth hand-written copy of
    // the same four colours.
    stripColor = gameTypeColor(room.gameType);
    badgeBgColor = stripColor;
    if (isLL) {
      badgeText = l10n.lobbyLoveLetterBadge;
    } else if (isMighty) {
      badgeText = l10n.lobbyMightyBadge;
    } else if (isSK) {
      badgeText = l10n.lobbySkullKingBadge;
    } else {
      badgeText = l10n.lobbyTichuBadge;
    }

    // 토큰 상점 '방 목록 강조' — 방장이 장착했으면 줄에 틀과 표식이 붙는다.
    final highlight = roomHighlightFor(room.highlight);

    final item = Material(
      // A match already running greys the whole cell instead of wearing a
      // "게임 중" chip. The state belongs to the room, not to one corner of
      // it, and saying it with the surface costs no width — which is what the
      // row had run out of.
      // 상자 없이 한 줄씩 — 줄 사이는 구분선이 나눈다.
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () {
          if (isInProgress) {
            _spectateWithPasswordCheck(room);
            return;
          }
          if (room.isRanked &&
              context.read<GameService>().authProvider == 'local') {
            _showRankedSocialRequiredDialog();
            return;
          }
          if (room.isPrivate) {
            _showJoinPrivateRoomDialog(room);
            return;
          }
          context.read<GameService>().joinRoom(room.id);
          setState(() => _inRoom = true);
        },
        borderRadius: BorderRadius.circular(16),
        child: MaybeRoomHighlight(
          style: highlight,
          child: Container(
            // 진행 중인 방은 옅게 가라앉힌다. 그림자가 없으니 반투명이어도 된다.
            decoration: BoxDecoration(
              color: highlight == null && isInProgress
                  ? const Color(0x14000000)
                  : null,
              borderRadius: BorderRadius.circular(16),
            ),
            // Clip the contents to the card's INNER curve instead of asking the
            // strip to round itself. A 16px radius on a 6px-wide box is not a
            // shape Flutter can draw — it scales the corners down to fit, so the
            // strip's curve came out tighter than the card's and read as
            // misaligned. And the radius here is 15, not 16: the border is 1px
            // wide and the strip sits inside it.
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left color strip — stretches to cell height. Square-cornered
                    // on purpose; the ClipRRect above gives it the card's curve.
                    if (!scenic) Container(width: 7, color: stripColor),
                    Expanded(
                      child: Padding(
                        // Tightened again (was 11/9). What the padding gives
                        // up goes into the type and the icons below: the row is
                        // read at arm's length in a list of a dozen, so legible
                        // content beats air around it.
                        padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        margin: const EdgeInsets.only(right: 7),
                                        decoration: BoxDecoration(
                                          color: badgeBgColor,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          badgeText,
                                          style: Cartoon.text(
                                            size: TypeScale.body,
                                            color: badgeTextColor,
                                          ),
                                        ),
                                      ),
                                      // Was emoji glued onto the front of the name
                                      // string ('🔒 🏆 이름'). Real widgets instead:
                                      // the trophy is now the same artwork as the
                                      // ranked switch in the create dialog, and an
                                      // emoji rendered next to it would read as a
                                      // different badge from a different set.
                                      if (room.isPrivate) ...[
                                        const _LockChip(size: 24),
                                        const SizedBox(width: 6),
                                      ],
                                      if (room.isRanked) ...[
                                        RankedIcon(width: 20, height: 18),
                                        const SizedBox(width: 4),
                                      ],
                                      Expanded(
                                        child: Text(
                                          room.name,
                                          // 방 이름은 사용자가 정한 글자라 userText 를
                                          // 쓴다.
                                          style: Cartoon.userText(
                                            size: TypeScale.title,
                                            color: highlight?.inkOn,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  // 관전 눈 아이콘(탭 영역 30px)이 있는 방과 없는 방의
                                  // 셀 높이가 달랐다. 이 줄에 최소 높이를 줘서 같게 한다.
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 30,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Wrap(
                                        spacing: 4,
                                        runSpacing: 2,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              right: 2,
                                            ),
                                            child: Text(
                                              (isSK || isLL)
                                                  ? l10n.lobbyRoomTimeSec(
                                                      room.turnTimeLimit,
                                                    )
                                                  : l10n.lobbyRoomTimeAndScore(
                                                      room.turnTimeLimit,
                                                      room.targetScore,
                                                    ),
                                              style: Cartoon.text(
                                                size: TypeScale.body,
                                                // 강조 아이템을 쓴 방은 바탕이 그
                                                // 상품 색이다. 팔레트 잉크를 쓰면
                                                // 어두운 한 벌에서 밝은 바탕 위에
                                                // 밝은 글자가 된다.
                                                color:
                                                    (highlight?.inkOn ??
                                                            Cartoon.ink)
                                                        .withValues(
                                                          alpha: 0.78,
                                                        ),
                                              ),
                                            ),
                                          ),
                                          if (isSK &&
                                              room.skExpansions.isNotEmpty)
                                            for (final exp in room.skExpansions)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      _skExpansionStrongColor(
                                                        exp,
                                                      ),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: Cartoon.hairline,
                                                  ),
                                                ),
                                                child: Text(
                                                  _skExpansionEmoji(exp).isEmpty
                                                      ? _skExpansionShortLabel(
                                                          exp,
                                                          l10n,
                                                        )
                                                      : _skExpansionEmoji(exp),
                                                  style: Cartoon.userText(
                                                    size: TypeScale.caption,
                                                    color: Colors.white,
                                                    weight: FontWeight.w800,
                                                    height: 1.0,
                                                  ),
                                                ),
                                              ),
                                          if (room.allowMidGameJoin)
                                            Tooltip(
                                              message: l10n.midJoinRoomBadge,
                                              // Geometry copied from the spectate button beside
                                              // it (8/7 padding, 16px glyph, radius 10) so the
                                              // two read as one pair of room actions rather than
                                              // two unrelated marks. Only the colour differs, and
                                              // that difference is the whole message: purple =
                                              // you can get in, not just watch.
                                              child: Container(
                                                // Tighter than the eye button's 8/7 because this
                                                // glyph is wider than tall: same outer box, more
                                                // of it spent on the artwork.
                                                // Bare artwork — no plate, no border. Four
                                                // boxed chips in a row read as a toolbar; the
                                                // icons alone read as what the room is.
                                                padding: const EdgeInsets.only(
                                                  left: 4,
                                                ),
                                                // Availability rides on opacity, since artwork
                                                // can't be recoloured and a second symbol would
                                                // undo the point of using this one: full when a
                                                // seat is free right now, faded when it is only
                                                // the room's rule.
                                                child: Opacity(
                                                  opacity:
                                                      room.canJoinInProgress
                                                      ? 1.0
                                                      : 0.4,
                                                  child: BotSwapIcon(
                                                    width: 28,
                                                    height: 23,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (room.allowSpectators)
                                            GestureDetector(
                                              onTap: () =>
                                                  _spectateWithPasswordCheck(
                                                    room,
                                                  ),
                                              child: Container(
                                                // Still the tap target that opens spectating —
                                                // the padding keeps it thumb-sized without a
                                                // border drawing a button around it.
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                      2,
                                                      4,
                                                      8,
                                                      4,
                                                    ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    const EyeIcon(
                                                      width: 28,
                                                      height: 22,
                                                    ),
                                                    if (room.spectatorCount >
                                                        0) ...[
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        '${room.spectatorCount}',
                                                        style: TextStyle(
                                                          fontSize:
                                                              TypeScale.body,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          // 관전자 수도 같은 바탕
                                                          // 위에 있다.
                                                          color:
                                                              highlight?.inkOn
                                                                  .withValues(
                                                                    alpha: 0.75,
                                                                  ) ??
                                                              Cartoon.onSurface(
                                                                const Color(
                                                                  0xFF7A6A62,
                                                                ),
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // The eye used to mean two different things: a button
                            // that takes you into spectating (waiting rooms) and a
                            // read-out of how many people are already watching
                            // (running games). Now the button is always the button,
                            // and the count only appears when there is one.
                            // A running game you can actually get into, not just
                            // watch. Sits next to the "playing" chip because that
                            // is the chip it qualifies — without it, a match in
                            // progress reads as closed.
                            // Marks every room running this rule, not only the ones
                            // you could jump into this second — it is what the room
                            // IS, and it decides whether you want to sit down here
                            // at all (leaving hands your seat to a bot and counts
                            // against you). Filled when a seat is actually free to
                            // take right now, outlined when it is just the rule:
                            // same fact, two different invitations.
                            // Glyph only. Spelled out it was the widest thing in a
                            // row that already carries the playing chip, the eye
                            // and the seat count — and it was pushing the room name
                            // out of a card whose whole job is showing the name.
                            // The label lives on the tooltip and on the badge in
                            // the waiting room, where there is space for it.
                            // Shown whatever the room is doing: it is a property of
                            // the room, and it decides whether you want to sit down
                            // here at all — leaving hands your seat to a bot and
                            // counts against you. Filled when a seat is free to take
                            // this second, outlined when it is only the rule.
                            // Seats only. Whether the match is running is carried
                            // by the cell's own background now, so nothing here
                            // has to spend width repeating it.
                            Tooltip(
                              message: isInProgress
                                  ? l10n.lobbyRoomPlaying
                                  : l10n.lobbyRoomWaiting,
                              child: _SeatDots(
                                filled: room.playerCount,
                                total: room.effectiveMaxPlayers,
                                color: stripColor,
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
          ),
        ),
      ),
    );
    if (!scenic) return item;
    // A highlight bought in the token shop paints its own surface.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highlight != null
            ? null
            : Cartoon.paper.withValues(alpha: isInProgress ? 0.6 : 1),
        borderRadius: BorderRadius.circular(16),
        border: room.isRanked && highlight == null
            ? Border.all(color: const Color(0xFFF0B73B), width: 2)
            : null,
        boxShadow: isInProgress
            ? null
            : const [
                BoxShadow(
                  color: Color(0x21784620),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
      ),
      child: item,
    );
  }

  void _showRankedSocialRequiredDialog() {
    final l10n = L10n.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        title: _dialogTitle(
          Icons.lock_rounded,
          Cartoon.yellow,
          l10n.lobbySocialLinkRequired,
        ),
        content: Text(
          l10n.lobbySocialLinkRequiredDesc,
          style: Cartoon.text(size: TypeScale.bodyLarge, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.commonOk),
          ),
        ],
      ),
    );
  }

  void _showJoinPrivateRoomDialog(Room room) {
    final l10n = L10n.of(context);
    _showPasswordDialog(
      title: l10n.lobbyJoinPrivateRoom,
      buttonText: l10n.lobbyEnter,
      onSubmit: (password) {
        context.read<GameService>().joinRoom(room.id, password: password);
        setState(() => _inRoom = true);
      },
    );
  }

  void _spectateWithPasswordCheck(Room room) {
    if (room.isPrivate) {
      final l10n = L10n.of(context);
      _showPasswordDialog(
        title: l10n.lobbySpectatePrivateRoom,
        buttonText: l10n.lobbySpectate,
        onSubmit: (password) {
          context.read<GameService>().spectateRoom(room.id, password: password);
        },
      );
    } else {
      context.read<GameService>().spectateRoom(room.id);
    }
  }

  void _showPasswordDialog({
    required String title,
    required String buttonText,
    required void Function(String password) onSubmit,
  }) {
    final controller = TextEditingController();
    final l10n = L10n.of(context);
    void submit(BuildContext ctx) {
      final password = controller.text.trim();
      if (password.isEmpty) return;
      Navigator.pop(ctx);
      onSubmit(password);
    }

    showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        scrollable: true,
        title: Row(
          children: [
            const _LockChip(size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title, style: Cartoon.text(size: TypeScale.headline)),
            ),
          ],
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          style: Cartoon.userText(size: TypeScale.title),
          onSubmitted: (_) => submit(ctx),
          decoration: Cartoon.inputDecoration(
            hint: l10n.lobbyPassword,
            icon: Icons.vpn_key_rounded,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              l10n.commonCancel,
              style: Cartoon.text(size: TypeScale.title),
            ),
          ),
          CartoonButton(
            expand: false,
            height: 46,
            onPressed: () => submit(ctx),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: CartoonButton.label(buttonText, size: TypeScale.title),
            ),
          ),
        ],
      ),
    );
  }

  /// Seats, and under them the docked chat.
  ///
  /// The chat is a sibling of the scroll area, not the last thing inside it:
  /// inside, it would scroll away exactly when someone is typing, and its own
  /// list would be a scroller in a scroller.
  ///
  /// The seats take only the height they need, so the chat starts right under
  /// the start button rather than at the bottom of the screen with a field of
  /// nothing between them, and then fills everything left. Only when the seats
  /// would need more than that leaves do they scroll, and the chat keeps its
  /// floor — which rises while the keyboard is up.
  /// Leave the waiting room. Shared by the header's ← and the back button, so
  /// the two can't drift into meaning different things.
  void _leaveRoom(GameService game) {
    game.leaveRoom();
    setState(() {
      _inRoom = false;
      _roomChatOpen = false;
      _roomChatRead = 0;
    });
    // No immediate re-check here: _inRoom flips to false before the server
    // confirms, so the strengthened _onInquiryUpdate guard would defer
    // anyway. The server-confirm notify re-fires the listener once truly on
    // the lobby.
  }

  Widget _buildRoomView(GameService game) {
    final isKoreanUser =
        context.read<LocaleService>().effectiveLocale.languageCode == 'ko';
    _seatChat.consume(game);
    // A wide window shows the chat beside the table all the time.
    final wide = isWideWeb(context);
    if (wide || _roomChatOpen || _roomChatRead > game.chatMessages.length) {
      _roomChatRead = game.chatMessages.length;
    }
    return GestureDetector(
      onTap: () {
        // Tapping the room closes the drop menu, the way tapping outside a
        // popup does, and folds the chat away once the keyboard is gone.
        final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
        FocusScope.of(context).unfocus();
        if (_roomMoreOpen || (_roomChatOpen && !typing)) {
          setState(() {
            _roomMoreOpen = false;
            if (!typing) _roomChatOpen = false;
          });
        }
      },
      child: Stack(
        children: [
          if (wide)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // The menu hangs from the ⋯ button, which sits at the
                      // edge of this column, not of the window.
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: _buildRoomContent(game, wide: true),
                            ),
                            if (_roomMoreOpen)
                              _buildRoomMoreMenu(game, isKoreanUser),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 360,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xE6201630),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: scenicGlassEdge),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _buildRoomChatPanel(game, docked: true),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: _buildRoomContent(game),
              ),
            ),
          if (_roomMoreOpen && !wide) _buildRoomMoreMenu(game, isKoreanUser),
        ],
      ),
    );
  }

  Widget _buildRoomContent(GameService game, {bool wide = false}) {
    // While typing into the chat, what sits below it gives up its room.
    final typing = _roomChatOpen && MediaQuery.viewInsetsOf(context).bottom > 0;
    return Column(
      children: [
        _buildRoomHeader(game),
        // Maintenance notice banner (in waiting room)
        if (game.hasMaintenanceNotice) _buildMaintenanceBanner(game),

        // Error message banner
        if (game.errorMessage != null) _buildErrorBanner(game.errorMessage!),

        _buildRoomBadges(game),
        Expanded(
          child: LayoutBuilder(
            builder: (context, area) => Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    children: [
                      Expanded(child: _buildRoomTable(game)),
                      _buildRoomLegend(game),
                      // The chat drawer lies over this gap.
                      if (!wide)
                        const SizedBox(
                          height: WaitingChatDrawer.restHeight + 6,
                        ),
                    ],
                  ),
                ),
                if (!wide)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 0,
                    child: WaitingChatDrawer(
                      open: _roomChatOpen,
                      openHeight: math.max(
                        180,
                        math.min(440, area.maxHeight - 8),
                      ),
                      strip: _buildRoomChatStrip(game),
                      panel: _buildRoomChatPanel(game),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (typing)
          const SizedBox(height: 8)
        else
          Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              10,
              12,
              12 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: _buildRoomActions(game),
              ),
            ),
          ),
        if (!typing && _roomBannerAd != null && _roomBannerLoaded)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Center(
              child: SizedBox(
                height: _roomBannerAd!.size.height.toDouble(),
                width: _roomBannerAd!.size.width.toDouble(),
                child: AdWidget(
                  ad: _roomBannerAd!,
                  key: ValueKey(_roomBannerAd!.hashCode),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Share the room: copy the invite link, or hand it to KakaoTalk.
  ///
  /// The button used to go straight to Kakao, which is a dead end for anyone not
  /// sharing there — the link itself works anywhere.
  void _showShareRoomSheet(GameService game, bool isKoreanUser) {
    final l10n = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    showSheet(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Cartoon.ink.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.lobbyShareSheetTitle,
                style: Cartoon.text(size: TypeScale.headline),
              ),
              const SizedBox(height: 8),
              _shareSheetTile(
                icon: Icons.link,
                label: l10n.lobbyShareCopyLink,
                onTap: () async {
                  Navigator.pop(ctx);
                  final url = await game.createShareInviteLink();
                  if (!mounted) return;
                  if (url == null || url.isEmpty) {
                    messenger.showSnackBar(
                      appToastBar(l10n.commonError, tone: ToastTone.error),
                    );
                    return;
                  }
                  await Clipboard.setData(ClipboardData(text: url));
                  if (!mounted) return;
                  messenger.showSnackBar(
                    appToastBar(l10n.lobbyShareCopied, tone: ToastTone.good),
                  );
                },
              ),
              if (isKoreanUser)
                _shareSheetTile(
                  icon: Icons.chat_bubble,
                  label: l10n.lobbyShareKakao,
                  onTap: () async {
                    Navigator.pop(ctx);
                    try {
                      await KakaoInviteShareService.instance.shareRoomInvite(
                        game,
                      );
                    } catch (error) {
                      if (!mounted) return;
                      messenger.showSnackBar(
                        appToastBar(error.toString(), tone: ToastTone.error),
                      );
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _shareSheetTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Cartoon.cream,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: Cartoon.ink),
      ),
      title: Text(label, style: Cartoon.text(size: TypeScale.title)),
      trailing: Icon(Icons.chevron_right_rounded, color: Cartoon.ink),
      onTap: onTap,
    );
  }

  /// Icon-only action in the waiting room header.
  /// What [nickname] just said, or null once it has timed out.
  Widget _roomIconButton({
    required IconData icon,
    required VoidCallback onTap,
    bool active = false,
    int badge = 0,
  }) {
    return CartoonPressable(
      scale: 0.88,
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            margin: const EdgeInsets.only(left: 6, bottom: 3),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: active ? Cartoon.orange : scenicGlass,
              borderRadius: BorderRadius.circular(19),
            ),
            child: Icon(
              icon,
              size: 21,
              color: active ? Colors.white : scenicHudInk,
            ),
          ),
          if (badge > 0)
            Positioned(
              right: -5,
              top: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Cartoon.red,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: Cartoon.inkOn(Cartoon.red),
                    width: 1.4,
                  ),
                ),
                child: Text(
                  badge > 99 ? '99+' : '$badge',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: TypeScale.caption,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The icon row that drops out from under the header's ⋯.
  ///
  /// This replaces the "room tools" bottom sheet: a modal list for three
  /// shortcuts was heavier than the shortcuts. Each entry keeps a small caption —
  /// four bare icons would be a guessing game, and two of them (switch to
  /// spectating vs. see who is spectating) used to both be an eye.
  Widget _buildRoomMoreMenu(GameService game, bool isKoreanUser) {
    final l10n = L10n.of(context);
    final unread = game.pendingFriendRequestCount + game.totalUnreadDmCount;
    return Positioned(
      top: 70,
      right: 12,
      child: AnimatedOpacity(
        opacity: _roomMoreOpen ? 1 : 0,
        duration: const Duration(milliseconds: 160),
        child: AnimatedScale(
          scale: _roomMoreOpen ? 1 : 0.95,
          duration: const Duration(milliseconds: 160),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: Cartoon.panelDecoration(radius: 20, shadowOffset: 2.5),
            // Three to a line, so that a caption has room to be read.
            constraints: const BoxConstraints(maxWidth: 316),
            child: Wrap(
              alignment: WrapAlignment.center,
              runSpacing: 10,
              children: [
                _roomMoreItem(
                  icon: Icons.menu_book_rounded,
                  label: l10n.rulesTitle,
                  onTap: () =>
                      openRules(context, initialGame: game.currentGameType),
                ),
                _roomMoreItem(
                  icon: Icons.share_rounded,
                  label: l10n.lobbyShareSheetTitle,
                  onTap: () => _showShareRoomSheet(game, isKoreanUser),
                ),
                _roomMoreItem(
                  icon: Icons.forum_outlined,
                  label: l10n.lobbyFriendsDm,
                  badgeCount: unread,
                  onTap: () =>
                      openSubPage(context, (_) => const FriendsScreen()),
                ),
                // Changes what YOU are in the room. A spectator is already
                // one, and their way back is the 착석 button on a seat.
                if (!game.isSpectator)
                  _roomMoreItem(
                    icon: Icons.swap_horiz,
                    label: l10n.lobbySwitchToSpectator,
                    onTap: () => game.switchToSpectator(),
                  ),
                // Shows who else is watching.
                _roomMoreItem(
                  icon: Icons.people_outline,
                  label: l10n.lobbySpectatorListTitle,
                  badgeCount: game.spectators.length,
                  onTap: () => showSpectatorListDialog(context, game),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One entry in the ⋯ row: icon button with a small caption under it.
  Widget _roomMoreItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    int badgeCount = 0,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _roomMoreOpen = false);
          onTap();
        },
        child: SizedBox(
          width: 96,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Cartoon.cream,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: Cartoon.hairline),
                    ),
                    child: Icon(icon, size: 21, color: Cartoon.ink),
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 16),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Cartoon.red,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Cartoon.inkOn(Cartoon.red),
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: TypeScale.caption,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Cartoon.userText(
                  size: TypeScale.caption,
                  weight: FontWeight.w800,
                  color: Cartoon.ink.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoomHeader(GameService game) {
    // Flat bar, not a floating card — same treatment as the spectator header.
    // Three stacked cards (header, players, chat) put three elevations on one
    // screen, and the 16dp margin on every side cost width the room title needs.
    const titleInk = scenicHudInk;
    return Container(
      // 상자 없이 화면 위에 바로 — 헤더까지 상자면 대기실이 상자투성이였다.
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 2),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      // One row: back, a title block (room name + its rules underneath), then
      // icon-only actions. It was two rows — title with two chips and a share
      // button, then four labelled pastel chips — which spent ~110dp of height
      // and still truncated the room name. Labels moved into the icons' own
      // affordance; switch-to-spectator moved into the ⋯ sheet.
      child: Row(
        children: [
          CartoonPressable(
            scale: 0.88,
            onTap: () => _leaveRoom(game),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scenicGlass,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(Icons.arrow_back_rounded, color: titleInk),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(
                color: scenicGlass,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Builder(
                builder: (_) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        game.currentRoomName,
                        style: Cartoon.userText(
                          size: TypeScale.title,
                          weight: FontWeight.w900,
                          color: titleInk,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      // 방 정보는 이 한 줄로 — 알약 줄을 따로 두면 화면을 너무 먹었다.
                      Builder(
                        builder: (_) {
                          final l10n = L10n.of(context);
                          final type = game.currentGameType;
                          final hasScore = type == 'tichu' || type == 'mighty';
                          final info = [
                            gameTypeLabel(l10n, type),
                            '${game.roomTurnTimeLimit}${l10n.lobbySuffixSeconds}',
                            if (hasScore)
                              '${game.roomTargetScore}${l10n.lobbySuffixPoints}',
                          ].join(' · ');
                          return FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              info,
                              maxLines: 1,
                              style: Cartoon.userText(
                                size: TypeScale.caption,
                                weight: FontWeight.w700,
                                color: titleInk.withValues(alpha: 0.8),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(width: 6),
          // 이 방에 들어간 확장팩 카드를 미리 본다.
          //
          // 확장팩은 방을 만들 때 정해지고 바꿀 수 없다. 처음 보는 카드가
          // 무슨 일을 하는지는 그 카드가 트릭을 가져간 뒤가 아니라 그 전에
          // 알아야 쓸모가 있어서, 게임 화면에만 있던 안내를 여기서도 연다.
          //
          // 확장팩이 없는 방(또는 스컬킹이 아닌 방)에서는 버튼도 없다 —
          // 눌러도 빈 시트가 뜨는 버튼은 없느니만 못하다.
          if (game.currentGameType == 'skull_king' &&
              game.roomSkExpansions.isNotEmpty)
            _roomIconButton(
              icon: Icons.style_rounded,
              onTap: () => showSkExpansionGuide(context, game.roomSkExpansions),
            ),
          // Host-only anyway, so it belongs in the row — hiding it behind ⋯ did
          // not save a non-host anything.
          if (game.isHost)
            _roomIconButton(
              icon: Icons.settings,
              onTap: () => _showRoomSettingsDialog(game),
            ),
          _roomIconButton(
            icon: Icons.more_horiz,
            active: _roomMoreOpen,
            onTap: () => setState(() => _roomMoreOpen = !_roomMoreOpen),
          ),
        ],
      ),
    );
  }

  // ── The table ─────────────────────────────────────────────────────────

  int _mySlot(GameService game) =>
      game.roomPlayers.indexWhere((p) => p != null && p.id == game.playerId);

  /// Ranked Tichu shuffles the seats when it starts, whatever the room says.
  bool _isRandomTeams(GameService game) =>
      game.roomRandomSeating || game.isRankedRoom;

  /// Partners are worth pointing at only when the seats decide them.
  bool _showsTeams(GameService game) =>
      game.currentGameType == 'tichu' &&
      game.roomPlayers.length == 4 &&
      !_isRandomTeams(game);

  /// What has to be true of the headcount before the host can start.
  int _playersNeeded(GameService game) => switch (game.currentGameType) {
    'skull_king' || 'love_letter' => 2,
    'mighty' => 5,
    _ => game.effectiveRoomMaxPlayers,
  };

  Widget _buildRoomBadges(GameService game) {
    final l10n = L10n.of(context);
    final badges = <Widget>[
      if (game.isRankedRoom)
        WaitingPill(
          label: game.currentGameType == 'skull_king'
              ? l10n.lobbySkullKingRanked
              : game.currentGameType == 'mighty'
              ? l10n.lobbyMightyRanked
              : l10n.lobbyTichuRanked,
          icon: Icons.emoji_events_rounded,
          color: scenicGold,
        ),
      if (game.currentGameType == 'skull_king')
        for (final exp in game.roomSkExpansions) _buildSkExpansionChip(exp),
      _buildMidGameJoinBadge(game),
    ];
    if (badges.length == 1 && !game.roomAllowMidGameJoin) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 4,
        children: badges,
      ),
    );
  }

  Widget _buildRoomTable(GameService game) {
    final slots = game.roomPlayers;
    final count = slots.length;
    final mine = _mySlot(game);
    // My seat at the bottom; a spectator sees the room from the first seat.
    final first = mine < 0 ? 0 : mine;
    return WaitingTable(
      readyLabel: L10n.of(context).waitingReadyMark,
      chatOpen: _roomChatOpen,
      enlarge: isWideWeb(context),
      center: _buildRoomCenter(game),
      seats: [
        for (var i = 0; i < count; i++)
          _seatData(game, (first + i) % count, mine),
      ],
    );
  }

  Widget _buildRoomCenter(GameService game) {
    final l10n = L10n.of(context);
    final need = _playersNeeded(game) - game.playerCount;
    final String status;
    if (need > 0) {
      status = game.currentGameType == 'tichu'
          ? l10n.waitingForFriends
          : l10n.lobbyNeedMorePlayers(need);
    } else if (_allNonHostReady(game)) {
      status = l10n.waitingAllReady;
    } else {
      status = l10n.waitingForReady;
    }
    return SizedBox(
      width: 190,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${game.playerCount} / ${game.effectiveRoomMaxPlayers}',
            style: Cartoon.text(size: TypeScale.score, color: scenicGold),
          ),
          Text(
            status,
            textAlign: TextAlign.center,
            style: Cartoon.userText(size: TypeScale.body, color: scenicHudInk),
          ),
          if (game.currentGameType == 'tichu' && !_teamToggleBelow) ...[
            const SizedBox(height: 10),
            _buildTeamToggle(game),
          ],
        ],
      ),
    );
  }

  /// The seats of a narrow phone leave under 100pt between them, where the two
  /// choices stacked and shrank until they could not be read.
  bool get _teamToggleBelow => MediaQuery.sizeOf(context).width < 360;

  Widget _buildTeamToggle(GameService game) {
    final l10n = L10n.of(context);
    return WaitingTeamToggle(
      fixedLabel: l10n.lobbyRandomSeatingOff,
      randomLabel: l10n.lobbyRandomSeatingOn,
      random: _isRandomTeams(game),
      onChanged: game.isHost && !game.isRankedRoom
          ? (value) => game.setRandomSeating(value)
          : null,
    );
  }

  Widget _buildRoomLegend(GameService game) {
    final l10n = L10n.of(context);
    final List<Widget> pills;
    if (_showsTeams(game)) {
      final spectating = _mySlot(game) < 0;
      pills = [
        WaitingPill(
          label: spectating ? 'TEAM A' : l10n.waitingTeamUs,
          icon: Icons.circle,
          color: scenicTeamUs,
        ),
        WaitingPill(
          label: spectating ? 'TEAM B' : l10n.waitingTeamThem,
          icon: Icons.circle,
          color: scenicTeamThem,
        ),
      ];
    } else if (game.currentGameType == 'tichu') {
      pills = [
        WaitingPill(
          label: l10n.waitingRandomPartner,
          icon: Icons.shuffle_rounded,
        ),
      ];
    } else {
      return const SizedBox.shrink();
    }
    final legend = Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: pills,
    );
    if (!_teamToggleBelow || game.currentGameType != 'tichu') return legend;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [_buildTeamToggle(game), const SizedBox(height: 6), legend],
    );
  }

  WaitingSeatData _seatData(GameService game, int slot, int mine) {
    final l10n = L10n.of(context);
    final player = game.roomPlayers[slot];
    // Spectators count the teams from the first seat.
    final side = !_showsTeams(game)
        ? SeatSide.none
        : (slot - (mine < 0 ? 0 : mine)).isEven
        ? SeatSide.us
        : SeatSide.them;

    if (player == null) {
      final locked = game.roomBlockedSlots.contains(slot);
      final VoidCallback? onTap;
      if (locked) {
        onTap = game.isHost ? () => game.unblockSlot(slot) : null;
      } else if (game.isSpectator) {
        // A spectator has no seat to move, so an empty one is an invitation
        // to sit down.
        onTap = () => game.switchToPlayer(slot);
      } else {
        onTap = () => _showEmptySeatSheet(game, slot);
      }
      final partner = _showsTeams(game) && mine >= 0 && slot == (mine + 2) % 4;
      return WaitingSeatData(
        id: locked ? 'locked' : 'empty',
        label: locked
            ? l10n.waitingSeatLocked
            : game.isSpectator
            ? l10n.lobbyTakeSeat
            : partner
            ? l10n.waitingSeatPartner
            : l10n.waitingSeatEmpty,
        empty: true,
        locked: locked,
        side: side,
        onTap: onTap,
      );
    }

    final isMe = slot == mine;
    final isBot = player.id.startsWith('bot_');
    final blocked = !isBot && !isMe && game.blockedUsers.contains(player.name);
    final banner = isBot ? null : game.bannerGradient(player.bannerKey);
    final strategy = player.botStrategy;
    final showStrategy =
        isBot &&
        strategy != null &&
        strategy != BotStrategy.heuristic &&
        strategy != BotStrategy.winrate &&
        strategy != BotStrategy.mixOracle &&
        strategy != BotStrategy.legacyMixExpectimax;

    final VoidCallback? onTap;
    if (game.isHost && !isMe && !game.isSpectator) {
      onTap = () => _showPlayerSeatSheet(game, slot, player);
    } else if (!isBot) {
      onTap = () => _showUserProfileDialog(player.name, game);
    } else {
      onTap = null;
    }

    return WaitingSeatData(
      id: player.id,
      label: isMe ? l10n.waitingSeatMe(player.name) : player.name,
      side: side,
      host: player.isHost && !isBot,
      ready: !isBot && !player.isHost && player.isReady,
      disconnected: !player.connected,
      blockedUser: blocked,
      plate: banner,
      plateInk: banner == null
          ? null
          : profileBannerInk(banner, game.bannerTextColor(player.bannerKey)),
      title: isBot || (player.titleName ?? '').isEmpty
          ? null
          : TitleChip(
              titleKey: player.titleKey,
              titleName: player.titleName,
              onInk: scenicHudInk,
            ),
      avatar: (size) => isBot
          ? BotAvatar(
              size: size,
              name: player.name,
              showBadge: true,
              speed: player.botSpeed,
              borderRadius: size * 0.3,
            )
          : ProfileAvatar(
              photoUrl: game.resolvePhotoUrl(player.photoUrl),
              size: size,
              blocked: blocked,
              borderRadius: size * 0.3,
              fallback: DefaultAvatar(size: size),
            ),
      corner: isBot || player.level == null
          ? null
          : LevelBadge(level: player.level, size: 18),
      tag: showStrategy ? _shortStrategyLabel(strategy) : null,
      rating: !isBot && game.isRankedRoom ? player.seasonRating : null,
      bubble: _seatChat.textFor(player.name),
      bubbleStyle: _seatChat.styleFor(player.name),
      onTap: onTap,
    );
  }

  // ── Under the table ───────────────────────────────────────────────────

  Widget _buildRoomChatStrip(GameService game) {
    final l10n = L10n.of(context);
    final lines = <({String sender, String message})>[];
    for (var i = game.chatMessages.length - 1; i >= 0; i--) {
      if (lines.length == 2) break;
      final msg = game.chatMessages[i];
      final sender = msg['sender'] as String? ?? '';
      if (sender.isNotEmpty && game.isBlocked(sender)) continue;
      var message = msg['message'] as String? ?? '';
      if (message == 'chat_banned') {
        final mins = msg['remainingMinutes'] as int? ?? 0;
        message = localizeChatBanned(mins, l10n);
      }
      lines.insert(0, (sender: sender, message: message));
    }
    return WaitingChatStrip(
      lines: lines,
      placeholder: l10n.lobbyMessageHint,
      unread: math.max(0, game.chatMessages.length - _roomChatRead),
      onTap: () {
        setState(() {
          _roomChatOpen = true;
          _roomChatRead = game.chatMessages.length;
          _roomMoreOpen = false;
        });
        _scrollChatToBottom();
      },
    );
  }

  /// One button for what there is to do now; filling with bots sits beside it
  /// for the host.
  Widget _buildRoomActions(GameService game) {
    final l10n = L10n.of(context);
    if (game.isSpectator) {
      return Center(child: WaitingPill(label: l10n.waitingSpectatorHint));
    }
    if (!game.isHost) {
      final ready = _isMyReady(game);
      return Row(
        children: [
          Expanded(
            child: WaitingButton(
              label: ready ? l10n.lobbyReadyDone : l10n.waitingReadyUp,
              kind: ready ? WaitingButtonKind.plain : WaitingButtonKind.ready,
              icon: ready ? Icons.check_circle_rounded : null,
              onTap: () => game.toggleReady(),
            ),
          ),
        ],
      );
    }

    final Widget main;
    if (game.playerCount < _playersNeeded(game)) {
      main = WaitingButton(
        label: l10n.lobbyInviteFriendsTitle,
        onTap: () => _showInviteFriendsDialog(game),
      );
    } else if (!_allNonHostReady(game)) {
      final others = game.roomPlayers
          .whereType<Player>()
          .where((p) => !p.isHost)
          .toList();
      final ready = others
          .where((p) => p.id.startsWith('bot_') || p.isReady)
          .length;
      main = WaitingButton(
        label: l10n.waitingForReadyCount(ready, others.length),
        kind: WaitingButtonKind.waiting,
        onTap: null,
      );
    } else {
      // 모두 준비되면 시작 버튼이 숨 쉬듯 움직여 "지금 눌러" 를 알린다.
      main = CartoonPulse(
        child: WaitingButton(
          label: l10n.lobbyStartGame,
          onTap: () => game.startGame(),
        ),
      );
    }
    final canFill = !game.isRankedRoom && _hasFillableEmptySlot(game);
    return Row(
      children: [
        if (canFill) ...[
          Expanded(
            child: WaitingButton(
              label: l10n.waitingFillBots,
              kind: WaitingButtonKind.plain,
              onTap: () => _showFillBotsSheet(game),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(child: main),
      ],
    );
  }

  // ── Sheets ────────────────────────────────────────────────────────────

  /// A sheet about the room as it is right now. It closes itself once
  /// [stillApplies] stops being true — the seat was taken, the player left,
  /// the game began — so no choice is ever made about something that is gone.
  void _showRoomSheet({
    required bool Function(GameService game) stillApplies,
    required Widget Function(BuildContext sheet, GameService game) builder,
  }) {
    setState(() => _roomMoreOpen = false);
    var closing = false;
    showSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Consumer<GameService>(
        builder: (ctx, game, _) {
          if (!game.isInRoomWithoutGame || !stillApplies(game)) {
            if (!closing) {
              closing = true;
              final route = ModalRoute.of(ctx);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (route != null && route.isActive) {
                  route.navigator?.removeRoute(route);
                }
              });
            }
            return const SizedBox.shrink();
          }
          return builder(ctx, game);
        },
      ),
    );
  }

  Map<String, String> _botSpeedLabels(L10n l10n) => {
    'fast': l10n.lobbyBotSpeedFast,
    'normal': l10n.lobbyBotSpeedNormal,
    'slow': l10n.lobbyBotSpeedSlow,
  };

  String _defaultBotStrategy(GameService game) =>
      switch (game.currentGameType) {
        'tichu' => BotStrategy.winrate,
        'mighty' => BotStrategy.mixOracle,
        _ => BotStrategy.heuristic,
      };

  void _showEmptySeatSheet(GameService game, int slot) {
    final l10n = L10n.of(context);
    _showRoomSheet(
      stillApplies: (game) =>
          slot < game.roomPlayers.length &&
          game.roomPlayers[slot] == null &&
          !game.roomBlockedSlots.contains(slot),
      builder: (sheet, game) {
        final mine = _mySlot(game);
        final partner =
            _showsTeams(game) && mine >= 0 && slot == (mine + 2) % 4;
        final canBot = game.isHost && !game.isRankedRoom;
        // Skull King's seats are not for choosing.
        final canMove = game.currentGameType != 'skull_king' && mine >= 0;
        // Never lock away so many that the game could not start.
        final canLock =
            game.isHost &&
            const [
              'skull_king',
              'love_letter',
              'mighty',
            ].contains(game.currentGameType) &&
            game.effectiveRoomMaxPlayers - 1 >=
                (game.currentGameType == 'mighty' ? 5 : 2);
        return WaitingSheet(
          title: partner ? l10n.waitingSeatPartner : l10n.waitingSeatEmpty,
          subtitle: partner ? l10n.waitingSeatPartnerAsk : null,
          children: [
            WaitingSheetRow(
              title: l10n.lobbyInviteFriendsTitle,
              hint: l10n.waitingInviteHint,
              onTap: () {
                Navigator.pop(sheet);
                _showInviteFriendsDialog(game);
              },
            ),
            if (canBot)
              WaitingSheetRow(
                title: l10n.waitingAddBot,
                hint: l10n.waitingAddBotHint,
                trailing: WaitingSpeedChoices(
                  labels: _botSpeedLabels(l10n),
                  onPick: (speed) {
                    Navigator.pop(sheet);
                    game.addBot(
                      targetSlot: slot,
                      speed: speed,
                      strategy: _defaultBotStrategy(game),
                    );
                  },
                ),
              ),
            if (canMove)
              WaitingSheetRow(
                title: l10n.waitingMoveHere,
                onTap: () {
                  Navigator.pop(sheet);
                  game.changeTeam(slot);
                },
              ),
            if (canLock)
              WaitingSheetRow(
                title: l10n.waitingLockSeat,
                hint: l10n.waitingLockSeatHint,
                onTap: () {
                  Navigator.pop(sheet);
                  game.blockSlot(slot);
                },
              ),
          ],
        );
      },
    );
  }

  /// The host's choices about someone else's seat.
  void _showPlayerSeatSheet(GameService game, int slot, Player player) {
    final l10n = L10n.of(context);
    final isBot = player.id.startsWith('bot_');
    _showRoomSheet(
      stillApplies: (game) =>
          game.isHost &&
          slot < game.roomPlayers.length &&
          game.roomPlayers[slot]?.id == player.id,
      builder: (sheet, game) {
        final String? subtitle;
        if (isBot) {
          subtitle = _botSpeedLabels(l10n)[player.botSpeed ?? 'normal'];
        } else if (_showsTeams(game)) {
          subtitle = (slot - _mySlot(game)).isEven
              ? l10n.waitingTeamUs
              : l10n.waitingTeamThem;
        } else {
          subtitle = null;
        }
        return WaitingSheet(
          title: player.name,
          subtitle: subtitle,
          children: [
            if (!isBot)
              WaitingSheetRow(
                title: l10n.waitingViewProfile,
                hint: l10n.waitingViewProfileHint,
                onTap: () {
                  Navigator.pop(sheet);
                  _showUserProfileDialog(player.name, game);
                },
              ),
            WaitingSheetRow(
              title: l10n.lobbyKick,
              hint: l10n.waitingKickHint,
              danger: true,
              onTap: () {
                Navigator.pop(sheet);
                if (isBot) {
                  game.kickPlayer(player.id);
                } else {
                  _showKickConfirmDialog(player.name, player.id, game);
                }
              },
            ),
          ],
        );
      },
    );
  }

  void _showFillBotsSheet(GameService game) {
    final l10n = L10n.of(context);
    _showRoomSheet(
      stillApplies: (game) => game.isHost && _hasFillableEmptySlot(game),
      builder: (sheet, game) => WaitingSheet(
        title: l10n.lobbyFillEmptyWithBots,
        subtitle: l10n.waitingAddBotHint,
        children: [
          WaitingSpeedChoices(
            labels: _botSpeedLabels(l10n),
            onPick: (speed) {
              Navigator.pop(sheet);
              _fillEmptySlotsWithBots(game, speed);
            },
          ),
        ],
      ),
    );
  }

  /// The chat grown out of the strip at the foot of the room.
  Widget _buildRoomChatPanel(GameService game, {bool docked = false}) {
    if (_roomChatOpen || docked) _followNewChatMessages(game);
    final l10n = L10n.of(context);
    return GestureDetector(
      // Taps inside stay inside; only the room around it folds the chat.
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: WaitingChatPanel(
        title: l10n.lobbyChat,
        onClose: docked
            ? null
            : () {
                FocusScope.of(context).unfocus();
                setState(() => _roomChatOpen = false);
              },
        banner: _buildSpectatorStrip(game),
        body: ChatPanelBody(
          scrollController: _chatScrollController,
          controller: _chatController,
          hintText: l10n.lobbyMessageHint,
          onSend: () => _sendRoomChatMessage(game),
          itemCount: game.chatMessages.length,
          itemBuilder: (context, index) => _buildRoomChatItem(game, index),
          onTapMessages: () => FocusScope.of(context).unfocus(),
        ),
      ),
    );
  }

  /// Who is watching, pinned under the chat header.
  ///
  /// A label and then names, comma-separated and small. A spectator is not at
  /// the table — giving them seats or avatars made the waiting room look like
  /// a ten-player game, which is what the old spectator-only waiting rooms
  /// did. A name is enough to know who is there, and tapping one opens the
  /// same profile popup a seat does.
  ///
  /// A popular room is the case that decides the shape: twenty names would
  /// push the chat off the screen, so the line is cut to a character budget
  /// and the rest becomes "외 N명", which opens the full list. Two lines is
  /// the most this can ever take.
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
        border: Border(
          bottom: BorderSide(color: scenicGlassEdge.withValues(alpha: 0.25)),
        ),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              L10n.of(context).lobbySpectatorLabel,
              style: TextStyle(
                fontSize: TypeScale.caption,
                height: 1.35,
                fontWeight: FontWeight.w800,
                color: scenicHudInk.withValues(alpha: 0.75),
              ),
            ),
          ),
          // Separate names rather than one joined string: each has to be
          // tappable on its own. The comma travels with the name before it, so
          // it still reads as one flowing line.
          for (var i = 0; i < shown.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _showUserProfileDialog(shown[i], game),
              child: Text(
                '${shown[i]}${i < shown.length - 1 || hidden > 0 ? ', ' : ''}',
                style: TextStyle(
                  fontSize: TypeScale.caption,
                  height: 1.35,
                  color: scenicHudInk,
                ),
              ),
            ),
          if (hidden > 0)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showSpectatorListDialog(context, game),
              child: Text(
                L10n.of(context).lobbySpectatorMore(hidden),
                style: TextStyle(
                  fontSize: TypeScale.caption,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: scenicGold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Keep the view pinned to the newest message. Called from whichever panel
  /// is on screen; the count guard makes the duplicate call a no-op.
  void _followNewChatMessages(GameService game) {
    if (game.chatMessages.length == _lastChatMessageCount) return;
    _lastChatMessageCount = game.chatMessages.length;
    _scrollChatToBottom();
  }

  /// One message row, newest first (both panels run their list reversed).
  Widget _buildRoomChatItem(GameService game, int index) {
    final msg = game.chatMessages[game.chatMessages.length - 1 - index];
    final sender = msg['sender'] as String? ?? '';
    String message = msg['message'] as String? ?? '';
    if (message == 'chat_banned') {
      final mins = msg['remainingMinutes'] as int? ?? 0;
      message = localizeChatBanned(mins, L10n.of(context));
    }
    final isMe = sender == game.playerName;
    if (sender.isNotEmpty && game.isBlocked(sender)) {
      return const SizedBox.shrink();
    }
    return _buildChatMessage(sender, message, isMe, game);
  }

  Widget _buildChatMessage(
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
      onTap: sender.isEmpty ? null : () => _showUserProfileDialog(sender, game),
      bottomSpacing: 6,
      avatarRadius: 12,
      senderFontSize: 10,
      messageFontSize: 13,
      bubbleRadius: 12,
    );
  }

  void _scrollChatToBottom() {
    // ListView is reverse:true so offset 0 == bottom.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_chatScrollController.hasClients) return;
      _chatScrollController.jumpTo(0);
    });
  }

  void _sendRoomChatMessage(GameService game) {
    final message = _chatController.text.trim();
    if (message.isEmpty) return;
    game.sendChatMessage(message);
    _chatController.clear();
    _scrollChatToBottom();
  }

  // Pick + upload a new profile photo for the current user, then surface the
  // outcome. Eligibility (owning an active photo item) is already gated by the
  // caller and re-checked server-side at token issuance.
  /// Blocks the whole screen while the photo is in flight. Deliberately opaque
  /// to touches: a second tap during the upload would burn the one-time token
  /// and start a competing request.
  /// Camera or gallery. Returns null when the sheet is dismissed, which is a
  /// cancel rather than a failure — no snackbar for it.
  // Show user profile dialog with stats.
  // [dialogContext] lets callers (e.g. the Settings screen) open the dialog
  // on top of their own route instead of the lobby — the default falls back
  // to the lobby state's own context.
  void _showUserProfileDialog(
    String nickname,
    GameService game, {
    BuildContext? dialogContext,
  }) {
    showPlayerProfileDialog(
      dialogContext ?? context,
      nickname,
      game,
      subtitle: L10n.of(dialogContext ?? context).lobbyPlayerProfile,
    );
  }

  bool _isMyReady(GameService game) {
    final me = game.roomPlayers.firstWhere(
      (p) => p != null && p.id == game.playerId,
      orElse: () => null,
    );
    return me?.isReady ?? false;
  }

  // Empty (player == null) and not host-blocked → eligible to be filled
  // by the bulk "fill empty seats" button.
  bool _hasFillableEmptySlot(GameService game) {
    for (int i = 0; i < game.roomPlayers.length; i++) {
      if (game.roomPlayers[i] == null && !game.roomBlockedSlots.contains(i)) {
        return true;
      }
    }
    return false;
  }

  // Bulk-fill all eligible empty slots with bots at the given speed. Uses
  // the game-specific default strategy that matches the per-slot popup.
  void _fillEmptySlotsWithBots(GameService game, String speed) {
    for (int i = 0; i < game.roomPlayers.length; i++) {
      if (game.roomPlayers[i] == null && !game.roomBlockedSlots.contains(i)) {
        game.addBot(
          targetSlot: i,
          speed: speed,
          strategy: _defaultBotStrategy(game),
        );
      }
    }
  }

  // True when every seated non-host, non-bot player has toggled ready.
  // Bots count as always-ready; the host is implicitly ready.
  bool _allNonHostReady(GameService game) {
    for (final p in game.roomPlayers) {
      if (p == null) continue;
      if (p.id.startsWith('bot_')) continue;
      if (p.isHost) continue;
      if (!p.isReady) return false;
    }
    return true;
  }

  Widget _buildSkExpansionChip(String expansionKey) {
    final l10n = L10n.of(context);
    // 방 목록 알약과 같은 테마색 바탕에 흰 글자.
    final emoji = _skExpansionEmoji(expansionKey);
    final name = _skExpansionShortLabel(expansionKey, l10n);
    final label = emoji.isEmpty ? name : '$emoji $name';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _skExpansionStrongColor(expansionKey),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: Cartoon.hairline),
      ),
      child: Text(
        label,
        style: Cartoon.userText(
          size: TypeScale.caption,
          weight: FontWeight.w900,
          color: Cartoon.inkOn(Cartoon.ink),
        ),
      ),
    );
  }

  /// Marks the waiting room as one you can be broken into — and walk out of.
  ///
  /// A mark, not a control: the switch lives in the host's room settings. But
  /// everyone at the table needs to see this, because it changes what leaving
  /// means for them (their seat goes to a bot and it is recorded) and what a
  /// missing player means (a bot may quietly take over mid-hand). Same wording
  /// and colours as the badge on the room list, so it reads as the same fact.
  ///
  /// Only rendered when the option is on — there is nothing to say about a
  /// room that behaves the way every other room does.
  Widget _buildMidGameJoinBadge(GameService game) {
    if (!game.roomAllowMidGameJoin) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Cartoon.surface(const Color(0xFFE8E0F8)),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: Cartoon.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BotSwapIcon(width: 20, height: 16),
          const SizedBox(width: 5),
          Text(
            L10n.of(context).midJoinRoomBadge,
            style: Cartoon.userText(
              size: TypeScale.caption,
              weight: FontWeight.w900,
              color: Cartoon.onSurface(const Color(0xFF4A4080)),
            ),
          ),
        ],
      ),
    );
  }

  String _shortStrategyLabel(String strategy) {
    switch (strategy) {
      case BotStrategy.winrate:
        return 'WR';
      case BotStrategy.pimcPlay:
        return 'PIMC·P';
      case BotStrategy.pimcFull:
        return 'PIMC·F';
      case BotStrategy.expectimax:
        return 'EXMX';
      case BotStrategy.expectimaxSmart:
        return 'EXMX+';
      case BotStrategy.mixOracle:
      case BotStrategy.legacyMixExpectimax:
        return 'MIX';
      default:
        return '';
    }
  }

  void _showKickConfirmDialog(
    String playerName,
    String playerId,
    GameService game,
  ) {
    final l10n = L10n.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        title: _dialogTitle(Icons.logout_rounded, Cartoon.red, l10n.lobbyKick),
        content: Text(
          l10n.lobbyKickConfirm(playerName),
          style: Cartoon.userText(size: TypeScale.bodyLarge, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.commonCancel),
          ),
          _dialogPrimary(l10n.lobbyKick, () {
            Navigator.pop(ctx);
            game.kickPlayer(playerId);
          }, color: Cartoon.red),
        ],
      ),
    );
  }
}

/// Full-screen "uploading" barrier, shown as an OverlayEntry above whatever
/// route is current (including the profile dialog).

/// 방 카드의 자리 현황: 앉은 자리는 게임 색으로 채우고 빈 자리는 비워 둔다.
/// 한 자리만 남았으면 그 빈 자리가 깜빡여서 "지금 들어가면 시작" 을 알려 준다.
class _SeatDots extends StatefulWidget {
  const _SeatDots({
    required this.filled,
    required this.total,
    required this.color,
  });

  final int filled;
  final int total;
  final Color color;

  @override
  State<_SeatDots> createState() => _SeatDotsState();
}

class _SeatDotsState extends State<_SeatDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void initState() {
    super.initState();
    _syncBlink();
  }

  @override
  void didUpdateWidget(_SeatDots old) {
    super.didUpdateWidget(old);
    _syncBlink();
  }

  void _syncBlink() {
    final lastSeat = widget.total - widget.filled == 1;
    if (lastSeat && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!lastSeat && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final full = widget.filled >= widget.total;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.total; i++)
              Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 2),
                child: _dot(
                  i < widget.filled,
                  blink:
                      i == widget.filled && widget.total - widget.filled == 1,
                  full: full,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _dot(bool filled, {required bool blink, required bool full}) {
    final glow = blink ? _c.value : 0.0;
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled
            ? (full ? Cartoon.green : widget.color)
            : Color.lerp(Colors.white, Cartoon.yellow, glow),
        border: Border.all(color: Cartoon.hairline),
        boxShadow: blink
            ? [
                BoxShadow(
                  color: Cartoon.yellow.withValues(alpha: 0.7 * glow),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
    );
  }
}

/// 비밀방 자물쇠: 노란 알약 안의 자물쇠가 가끔 달각거린다.
class _LockChip extends StatefulWidget {
  const _LockChip({required this.size});

  final double size;

  @override
  State<_LockChip> createState() => _LockChipState();
}

class _LockChipState extends State<_LockChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        // 앞 20% 에서만 좌우로 달각, 나머지는 가만히.
        final t = (_c.value / 0.2).clamp(0.0, 1.0);
        final angle = _c.value < 0.2
            ? math.sin(t * math.pi * 4) * 0.28 * (1 - t)
            : 0.0;
        return Transform.rotate(angle: angle, child: child);
      },
      child: Container(
        width: s,
        height: s,
        padding: EdgeInsets.all(s * 0.2),
        decoration: BoxDecoration(
          color: Cartoon.yellow,
          borderRadius: BorderRadius.circular(s * 0.34),
          border: Border.all(
            color: Cartoon.inkOn(Cartoon.yellow),
            width: s >= 30 ? 2.5 : 2,
          ),
        ),
        child: LockIcon(width: s * 0.6, height: s * 0.6),
      ),
    );
  }
}

/// 필터 칩과 같은 결의 새로고침 버튼. 누르면 한 바퀴 돈다.
class _RefreshChip extends StatefulWidget {
  const _RefreshChip({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_RefreshChip> createState() => _RefreshChipState();
}

class _RefreshChipState extends State<_RefreshChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CartoonPressable(
      onTap: () {
        _c.forward(from: 0);
        widget.onTap();
      },
      child: Container(
        width: 38,
        height: 34,
        margin: const EdgeInsets.only(bottom: 3, left: 4),
        decoration: BoxDecoration(
          color: Cartoon.paper,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Cartoon.hairline),
          boxShadow: Cartoon.softShadow,
        ),
        child: RotationTransition(
          turns: CurvedAnimation(parent: _c, curve: Curves.easeInOutCubic),
          child: Icon(Icons.refresh_rounded, color: Cartoon.ink, size: 22),
        ),
      ),
    );
  }
}
