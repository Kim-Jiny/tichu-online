import '../theme/type_scale.dart';
import 'package:flutter/material.dart';
import '../theme/cartoon.dart';

import '../l10n/app_localizations.dart';
import '../services/game_service.dart';
import '../utils/banner_ink.dart';
import 'level_badge.dart';
import 'profile_avatar.dart';
import 'title_chip.dart';

/// One player, drawn the way the rest of the app draws a player: their banner
/// as the surface, their photo with the level on it, their title above the
/// nickname.
///
/// Friend search used to render a coloured circle with the first letter of the
/// nickname in it, which meant the one screen whose whole job is "find this
/// person" was the one screen that showed nothing about them — no photo, no
/// title, and no sign that an account is private.
class ProfileIdentityCell extends StatelessWidget {
  final GameService game;
  final String nickname;

  /// Already filtered by the server for this viewer (blocked, reported and
  /// privacy-hidden photos arrive as null).
  final String? photoUrl;
  final String? bannerKey;
  final String? titleKey;
  final String? titleName;

  /// Null for a private account — the level is part of the record.
  final int? level;

  /// Private to this viewer: shows the badge instead of the level.
  final bool isPrivate;

  /// Trailing action — the add-friend button in search, the invite/kick chips
  /// in the friends list.
  final Widget? trailing;

  /// A line under the nickname: what they are doing, or when they were last
  /// here. Search results have nothing to say there, so it is optional.
  final String? subtitle;

  /// Colour for [subtitle]. Ignored when the cell is showing a banner, whose
  /// own text colour wins — a green "online" on a dark gradient is unreadable.
  final Color? subtitleColor;

  /// Presence dot beside the avatar. Null hides it: in search, "is this
  /// stranger online" is neither known nor useful.
  final bool? isOnline;

  final VoidCallback? onTap;

  const ProfileIdentityCell({
    super.key,
    required this.game,
    required this.nickname,
    this.photoUrl,
    this.bannerKey,
    this.titleKey,
    this.titleName,
    this.level,
    this.isPrivate = false,
    this.trailing,
    this.subtitle,
    this.subtitleColor,
    this.isOnline,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    // Offline drains the banner. In a list sorted by presence the row itself
    // has to say which half you are looking at, and a full-strength banner on
    // someone who left yesterday reads as louder than a friend who is online
    // right now. Null (search results) keeps full colour — there is no
    // presence being claimed there.
    final away = isOnline == false;
    final gradient = away ? null : game.bannerGradient(bannerKey);
    // profileBannerInk, not the raw override: a banner whose admin left
    // text.color blank returns null, and the fallbacks below are the app's
    // brown — invisible on a dark gradient. The profile popup already goes
    // through this; the point of moving this list onto the shared cell was
    // that a player looks the same everywhere.
    final textColor = away || gradient == null
        ? null
        : profileBannerInk(gradient, game.bannerTextColor(bannerKey));
    final photo = game.resolvePhotoUrl(photoUrl);
    const avatarSize = 40.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              // 상자 없이 한 줄. 줄 사이 구분은 목록(친구 화면)이 선으로 한다.
              // 장착한 배너 그라데이션만 줄 배경으로 남는다.
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                gradient: gradient,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  // Its own column rather than a corner of the avatar: overlaid,
                  // it covered part of the face, and the opposite corner is
                  // already taken by the level badge.
                  if (isOnline != null) ...[
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: isOnline!
                            ? Cartoon.green
                            : const Color(0xFFC4BAB4),
                        shape: BoxShape.circle,
                        border: Border.all(color: Cartoon.ink, width: 1.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  SizedBox(
                    width: avatarSize,
                    height: avatarSize,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              avatarCornerRadius(avatarSize) + 2,
                            ),
                            border: Border.all(color: Cartoon.ink, width: 1.6),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              avatarCornerRadius(avatarSize),
                            ),
                            child: ProfileAvatar(
                              photoUrl: photo,
                              size: avatarSize - 4.4,
                              fallback: DefaultAvatar(size: avatarSize - 4.4),
                            ),
                          ),
                        ),
                        // A private account has no level to show, so the corner
                        // stays empty rather than claiming level 1.
                        if ((level ?? 0) > 0)
                          Positioned(
                            right: -3,
                            bottom: -3,
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Cartoon.ink,
                                  width: 1.4,
                                ),
                              ),
                              child: LevelBadge(level: level, size: 15),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if ((titleName ?? '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: TitleChip(
                              titleKey: titleKey,
                              titleName: titleName,
                              // Title colours are chosen against cream; several
                              // vanish on a dark banner without this.
                              onInk: textColor,
                            ),
                          ),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                nickname,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: TypeScale.bodyLarge,
                                  fontWeight: FontWeight.w900,
                                  color: textColor ?? Cartoon.ink,
                                ),
                              ),
                            ),
                            if (isPrivate) ...[
                              const SizedBox(width: 6),
                              _privateBadge(l10n.profilePrivateBadge),
                            ],
                          ],
                        ),
                        if ((subtitle ?? '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: TypeScale.caption,
                                // On a banner the caller's colour would be a
                                // guess about a surface it cannot see; the
                                // banner's own text colour is the one that reads.
                                color: textColor != null
                                    ? textColor.withValues(alpha: 0.85)
                                    : (subtitleColor ??
                                          Cartoon.onSurface(
                                            const Color(0xFF9A8E8A),
                                          )),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
        Divider(
          height: 1,
          thickness: 1.5,
          indent: 8,
          endIndent: 8,
          color: Cartoon.ink.withValues(alpha: 0.12),
        ),
      ],
    );
  }

  Widget _privateBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Cartoon.surface(Colors.white).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE0D8D4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.lock_outline,
            size: 11,
            color: Cartoon.onSurface(const Color(0xFF8A7A72)),
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: TypeScale.caption,
              fontWeight: FontWeight.w700,
              color: Cartoon.onSurface(const Color(0xFF8A7A72)),
            ),
          ),
        ],
      ),
    );
  }
}
