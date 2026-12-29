import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'scenic_lobby.dart';
import 'scenic_table.dart';
import 'token_cosmetics.dart';
import 'profile_avatar.dart';

/// One chat line: sender avatar, name, and the message bubble.
///
/// Five screens drew this — the four game screens, the spectator screen, and
/// the lobby — and once whitespace is normalised four of them are 96-98%
/// identical. Every chat is now the same dark glass, so the colours live here;
/// the lobby's smaller size and whether tapping a line opens the user menu are
/// parameters.
class ChatBubble extends StatelessWidget {
  final String sender;
  final String message;
  final bool isMe;
  final GameService game;

  /// Tapping the line. Null makes it inert — the spectator and Love Letter
  /// panels have no user menu to open.
  final VoidCallback? onTap;

  final double bottomSpacing;
  final double avatarRadius;
  final double senderFontSize;
  final double messageFontSize;
  final double bubbleRadius;
  final EdgeInsets bubblePadding;

  const ChatBubble({
    super.key,
    required this.sender,
    required this.message,
    required this.isMe,
    required this.game,
    this.onTap,
    this.bottomSpacing = 8,
    this.avatarRadius = 14,
    this.senderFontSize = 11,
    this.messageFontSize = 14,
    this.bubbleRadius = 16,
    this.bubblePadding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 8,
    ),
  });

  static const Color mineColor = scenicGold;
  static const Color theirsColor = Color(0x2EFFF4DF);
  static const Color _mineInk = Color(0xFF3A2A40);

  /// 말풍선 몸통. 토큰 상점 모양이 있으면 그 색·테두리, 없으면 유리창에 맞춘
  /// 기본 모양 — 내 것은 금색, 남의 것은 옅은 크림.
  Widget _bubble(BubbleStyle? style) {
    final radius = Radius.circular(bubbleRadius);
    const tail = Radius.circular(4);
    return Container(
      padding: bubblePadding,
      decoration: style != null
          ? style.decoration(radius: bubbleRadius, borderWidth: 1.8)
          : BoxDecoration(
              color: isMe ? mineColor : theirsColor,
              borderRadius: BorderRadius.only(
                topLeft: isMe ? radius : tail,
                topRight: isMe ? tail : radius,
                bottomLeft: radius,
                bottomRight: radius,
              ),
            ),
      child: Text(
        message,
        style: Cartoon.userText(
          size: messageFontSize,
          weight: FontWeight.w600,
          color: style?.inkOn ?? (isMe ? _mineInk : scenicHudInk),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // System lines arrive with an empty sender; they get no avatar and no menu.
    final hasSender = sender.isNotEmpty;
    if (!hasSender) {
      return Padding(
        padding: EdgeInsets.only(bottom: bottomSpacing),
        child: Center(
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: Cartoon.userText(
              size: TypeScale.caption,
              weight: FontWeight.w600,
              color: scenicHudInk.withValues(alpha: 0.75),
            ),
          ),
        ),
      );
    }
    // 보낸 사람이 장착한 말풍선 모양(없으면 null).
    final style = bubbleStyleFor(game.chatBubbleFor(sender));

    final row = Row(
      mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!isMe) ...[
          // Chat lines carry only a nickname, so the photo comes from whatever
          // roster is loaded. No photo → the same default-avatar silhouette the
          // seats use, rather than an initial letter, so one person looks like
          // one person everywhere.
          ProfileAvatar(
            photoUrl: game.chatPhotoUrlFor(sender),
            size: avatarRadius * 2,
            blocked: game.blockedUsers.contains(sender),
            fallback: Container(
              width: avatarRadius * 2,
              height: avatarRadius * 2,
              decoration: BoxDecoration(
                color: const Color(0xFF6B5480),
                borderRadius: BorderRadius.circular(
                  avatarCornerRadius(avatarRadius * 2),
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.person,
                size: avatarRadius * 1.15,
                color: scenicHudInk,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Column(
            crossAxisAlignment: isMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (!isMe)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    sender,
                    style: Cartoon.userText(
                      size: senderFontSize + 1,
                      weight: FontWeight.w800,
                      color: scenicGold,
                    ),
                  ),
                ),
              _bubble(style),
            ],
          ),
        ),
      ],
    );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: onTap == null ? row : GestureDetector(onTap: onTap, child: row),
    );
  }
}
