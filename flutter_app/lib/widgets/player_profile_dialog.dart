import '../theme/type_scale.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/cartoon.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/game_service.dart';
import '../utils/banner_ink.dart';
import 'player_profile_body.dart';
import 'player_profile_header.dart';

/// Opens the profile popup for [nickname].
///
/// The one popup every screen uses — lobby, the four game screens, the
/// spectator screen, friends and ranking. Each of those used to carry its own
/// copy of this dialog, identical apart from a subtitle and which game's
/// records open first, so a change to the popup had to be made six times and
/// usually wasn't.
///
/// [initialGame] picks which game's records open first — the screen you looked
/// someone up from. Left out, the popup opens on the combined record: from the
/// lobby or the friends list there is no game in play, and defaulting to
/// whichever one was last touched showed a Tichu-only record to someone who
/// only came to see how the player is doing. [dismissWhen] closes the popup
/// while it is open (the game screens use it to get out of the way when the
/// round ends). [isBot] shows the bot blurb instead of a profile nobody has.
///
/// The popup keeps one height while it is open, so switching tabs or opening a
/// game never moves what is under the finger.
void showPlayerProfileDialog(
  BuildContext context,
  String nickname,
  GameService game, {
  String? initialGame,
  String? subtitle,
  bool isBot = false,
  bool Function(GameService game)? dismissWhen,
  Color? placeholderBackground,
  Color? placeholderForeground,
}) {
  // A bot has no account, so the fetch would only ever come back empty and the
  // popup would render its "profile not found" error.
  if (!isBot) game.requestProfile(nickname);
  final l10n = L10n.of(context);

  showDialog(
    context: context,
    builder: (ctx) {
      // 호출한 화면에 카툰 테마가 없어도(게임 화면 등) 팝업과 그 안에서 여는
      // 시트·대화상자는 같은 결이 되도록 여기서 씌운다.
      return Theme(
        data: cartoonTheme(Theme.of(ctx)),
        child: Consumer<GameService>(
          builder: (ctx, game, _) {
            if (dismissWhen?.call(game) == true) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!ctx.mounted) return;
                final route = ModalRoute.of(ctx);
                if (route != null && route.isCurrent) Navigator.of(ctx).pop();
              });
            }
            final profile = game.profileFor(nickname);
            // Someone else's profile may still be in the store from a previous
            // look-up; wait for this one rather than showing theirs.
            final isLoading =
                !isBot && (profile == null || profile['nickname'] != nickname);

            // Take the width the screen has instead of letting the dialog shrink
            // to whatever the widest line happened to be.
            final media = MediaQuery.of(ctx);
            final dialogWidth = math.max(
              272.0,
              math.min(media.size.width - 32, 440.0),
            );
            final available = media.size.height - media.padding.vertical - 32;
            final height = math.min(available, 700.0);

            final inner = profile?['profile'] as Map?;
            // A bot, a private account and a name with no account have next to
            // nothing to show, so they take their own height. Everything else is
            // fixed, loading included, so the popup does not grow under a tap.
            final fixed =
                !isBot &&
                (isLoading || (inner != null && inner['isPrivate'] != true));
            // Too short to pin the header: the whole thing scrolls together.
            final compact = height < 520;

            // The banner they equipped paints the header. It is already the fill
            // behind their seat in the lobby and in all four games. The gradient
            // comes from the server's visual catalog, so an admin editing a
            // banner's stops changes this too.
            final bannerKey = isBot ? null : inner?['bannerKey'] as String?;
            final banner = game.bannerGradient(bannerKey);
            final ink = banner == null
                ? null
                : profileBannerInk(banner, game.bannerTextColor(bannerKey));
            final buttonColor = ink ?? Cartoon.ink;
            void close() => Navigator.pop(ctx);

            final header = Stack(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 46, 16, 14),
                  decoration: BoxDecoration(
                    gradient: banner,
                    color: banner == null ? Cartoon.cream : null,
                  ),
                  child: PlayerProfileHeader(
                    nickname: nickname,
                    profile: profile,
                    game: game,
                    subtitle: subtitle ?? l10n.lobbyPlayerProfile,
                    // A private profile sends no level, and the strip's fallback
                    // ("Lv.1 0/100") reads as a real level rather than as a
                    // blank.
                    subtitleBuilder: (p) => p?['level'] == null
                        ? Text(
                            subtitle ?? l10n.lobbyPlayerProfile,
                            style: TextStyle(
                              fontSize: TypeScale.body,
                              color:
                                  ink?.withValues(alpha: 0.78) ??
                                  Cartoon.ink.withValues(alpha: 0.78),
                            ),
                          )
                        : profileLevelStrip(
                            p!['level'] as int,
                            (p['expTotal'] as int?) ?? 0,
                            ink: ink,
                          ),
                    isBot: isBot,
                    placeholderBackground: placeholderBackground,
                    placeholderForeground:
                        placeholderForeground ??
                        Cartoon.onSurface(const Color(0xFF4F6B7A)),
                    ink: ink,
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 10,
                  child: Row(
                    spacing: 8,
                    children: [
                      if (!isBot &&
                          PlayerProfileMenuButton.shows(
                            game,
                            nickname,
                            profile,
                          ))
                        PlayerProfileMenuButton(
                          nickname: nickname,
                          profile: profile,
                          game: game,
                          onCloseDialog: close,
                          color: buttonColor,
                        ),
                      Semantics(
                        button: true,
                        label: l10n.commonClose,
                        child: CartoonPressable(
                          scale: 0.9,
                          onTap: close,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: buttonColor.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: buttonColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );

            Widget records({required bool fill}) {
              if (isBot) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                  child: botProfileBody(ctx),
                );
              }
              if (isLoading) {
                return const SizedBox(
                  height: 160,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: Cartoon.orange,
                      strokeWidth: 4,
                    ),
                  ),
                );
              }
              return PlayerProfileBody(
                data: profile!,
                game: game,
                initialGame: initialGame ?? kProfileAllGamesTab,
                fill: fill,
              );
            }

            final footer = PlayerProfileFooter(
              nickname: nickname,
              profile: profile,
              game: game,
              isBot: isBot,
              onCloseDialog: close,
            );

            return Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
              backgroundColor: Cartoon.popupPaper,
              surfaceTintColor: Colors.transparent,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              child: SizedBox(
                key: const ValueKey('profile-popup'),
                width: dialogWidth,
                height: fixed ? height : null,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (fixed && !compact) ...[
                      header,
                      Expanded(child: records(fill: true)),
                    ] else
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [header, records(fill: false)],
                          ),
                        ),
                      ),
                    if (fixed && compact) const Spacer(),
                    footer,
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
