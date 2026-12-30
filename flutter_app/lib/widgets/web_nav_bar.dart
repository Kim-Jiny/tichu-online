import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../screens/friends_screen.dart';
import '../screens/mailbox_screen.dart';
import '../screens/missions_screen.dart';
import '../screens/ranking_screen.dart';
import '../screens/rules_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/shop_screen.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'cartoon_icons.dart';
import 'gold_history_dialog.dart';
import 'gold_icon.dart';
import 'player_profile_dialog.dart';
import 'profile_avatar.dart';
import 'scenic_lobby.dart';
import 'ui_icon.dart';

enum WebTab { home, shop, friends, ranking, missions, settings }

/// The bar across the top of every page on a computer screen.
class WebNavBar extends StatelessWidget {
  const WebNavBar({super.key, this.current, this.missionLink, this.onMissions});

  final WebTab? current;

  /// Where the lobby hangs its "pick today's missions" bubble.
  final LayerLink? missionLink;
  final VoidCallback? onMissions;

  /// Pages replace one another over the lobby, so back always means home.
  static void go(BuildContext context, WidgetBuilder page) {
    // One step, so the lobby does not show between the two pages.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: page),
      (route) => route.isFirst,
    );
  }

  static void home(BuildContext context) =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    final l10n = L10n.of(context);
    final friends = game.pendingFriendRequestCount + game.totalUnreadDmCount;
    final news =
        game.unreadNoticeCount +
        game.unreadInquiryReplyCount +
        game.unreadMailCount;

    Widget item(
      WebTab tab,
      String art,
      String label,
      VoidCallback onTap, {
      int badge = 0,
      bool dot = false,
    }) {
      final selected = current == tab;
      return CartoonPressable(
        scale: 0.94,
        onTap: onTap,
        child: Badge(
          isLabelVisible: badge > 0 || dot,
          label: badge > 0 ? Text(badge > 9 ? '9+' : '$badge') : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: selected ? const Color(0x33FFD86B) : null,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                UiIcon(art, size: 26),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Cartoon.text(
                    size: TypeScale.title,
                    color: selected ? const Color(0xFFFFD86B) : scenicDockInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final missions = item(
      WebTab.missions,
      'mission',
      l10n.missionsTitle,
      onMissions ?? () => go(context, (_) => const MissionsScreen()),
      badge: game.missionBadgeCount,
      dot: game.hasUnpickedMissionsToday,
    );

    return Material(
      color: scenicDock,
      child: SafeArea(
        bottom: false,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                CartoonPressable(
                  onTap: () => home(context),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/dragon_head.webp',
                        width: 40,
                        height: 40,
                      ),
                      // The name gives way to the menu on a narrower window.
                      if (MediaQuery.sizeOf(context).width >= 1180) ...[
                        const SizedBox(width: 8),
                        Text(
                          'Tichu Online',
                          style: Cartoon.text(
                            size: TypeScale.headline,
                            color: scenicHudInk,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          item(
                            WebTab.shop,
                            'shop',
                            l10n.shopTitle,
                            () => go(context, (_) => const ShopScreen()),
                          ),
                          item(
                            WebTab.friends,
                            'people',
                            l10n.friendsTitle,
                            () => go(context, (_) => const FriendsScreen()),
                            badge: friends,
                          ),
                          item(
                            WebTab.ranking,
                            'trophy',
                            l10n.rankingTitle,
                            () => go(context, (_) => const RankingScreen()),
                          ),
                          missionLink == null
                              ? missions
                              : CompositedTransformTarget(
                                  link: missionLink!,
                                  child: missions,
                                ),
                          item(
                            WebTab.settings,
                            'settings',
                            l10n.settingsTitle,
                            () => go(
                              context,
                              (_) => SettingsScreen(
                                onShowMyProfile: (c) => showPlayerProfileDialog(
                                  c,
                                  game.playerName,
                                  game,
                                ),
                              ),
                            ),
                            badge: news,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (game.unreadMailCount > 0) ...[
                  const SizedBox(width: 8),
                  ScenicHudChip(
                    width: 44,
                    semanticLabel: l10n.mailboxTitle,
                    onTap: () => go(context, (_) => const MailboxScreen()),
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
                      Text(
                        game.walletLoaded ? _gold(game.gold) : '…',
                        style: Cartoon.text(
                          size: TypeScale.title,
                          color: scenicHudInk,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ScenicHudChip(
                  semanticLabel: l10n.lobbyMyProfile,
                  onTap: () =>
                      showPlayerProfileDialog(context, game.playerName, game),
                  padding: const EdgeInsets.fromLTRB(3, 0, 14, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipOval(
                        child: ProfileAvatar(
                          photoUrl: game.resolvePhotoUrl(game.myPhotoUrl),
                          size: 36,
                          borderRadius: 0,
                          fallback: Image.asset(
                            'assets/dragon_head.webp',
                            width: 36,
                            height: 36,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ScenicNameAndLevel(
                        name: game.playerName,
                        level: game.level,
                        expTotal: game.expTotal,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _gold(int n) => n.abs() < 1000000
      ? n.toString().replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (_) => ',',
        )
      : '${(n / 1000000).toStringAsFixed(n.abs() < 10000000 ? 2 : 1)}M';
}
