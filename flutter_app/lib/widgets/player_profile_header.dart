import '../theme/type_scale.dart';
import 'dart:async';
import '../theme/cartoon.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;

import '../l10n/app_localizations.dart';
import '../screens/photo_crop_screen.dart';
import '../services/game_service.dart';
import '../services/profile_photo_service.dart';
import '../utils/level_curve.dart';
import '../utils/banner_ink.dart';
import 'bot_avatar.dart';
import 'choice_pill.dart';
import 'game_chrome.dart' show gameButton;
import 'profile_avatar.dart';
import 'title_chip.dart';
import '../screens/shop_screen.dart';

/// The server answered and there is no account by that name.
///
/// Names outlive accounts — an old season's ranking, a match row, a chat line —
/// and the popup opens on those too. There is nobody to add, block or report, so
/// the actions come off rather than writing rows against a name that no longer
/// belongs to anyone. Null means still loading, which is not a missing account.
bool _accountMissing(Map<String, dynamic>? profile, String nickname) =>
    profile != null &&
    profile['nickname'] == nickname &&
    profile['profile'] == null;

/// Whether this viewer may swap the photo: their own, and only while the paid
/// item is active and unexpired. The server re-checks at token issuance, so
/// this only decides what is offered.
bool _canEditPhoto(GameService game, String nickname, Map? inner) {
  if (nickname != game.playerName) return false;
  if (inner?['profilePhotoStatus'] != 'active') return false;
  final expires = inner?['profilePhotoExpiresAt'] as String?;
  if (expires == null) return true;
  return DateTime.tryParse(expires)?.isAfter(DateTime.now()) ?? false;
}

/// Our own photo comes from the live value rather than the fetched profile:
/// right after an upload the profile payload is still the old one.
String? _photoOf(GameService game, String nickname, Map? inner) =>
    game.resolvePhotoUrl(
      nickname == game.playerName
          ? (game.myPhotoUrl ?? inner?['photoUrl'] as String?)
          : inner?['photoUrl'] as String?,
    );

/// Who the popup is about: photo, title, nickname and level.
///
/// One for all six screens that open a profile popup. The copies it replaced had
/// drifted: the paid profile photo reached only the lobby's, and Skull King's
/// lost its report button somewhere along the way. The actions live in
/// [PlayerProfileFooter] and [PlayerProfileMenuButton].
///
/// Tapping the avatar enlarges it, or opens the change flow when it is your own.
class PlayerProfileHeader extends StatelessWidget {
  final String nickname;

  /// `game.profileFor(nickname)` — the popup already has it, and re-reading it
  /// here would race the load.
  final Map<String, dynamic>? profile;

  final GameService game;

  /// Line under the nickname, e.g. "플레이어 프로필". Ignored when
  /// [subtitleBuilder] is given.
  final String subtitle;

  /// Four of the six screens show a level/exp strip there instead of a plain
  /// caption, built from the loaded profile. Kept as a builder so this widget
  /// doesn't need to know how any of them render it.
  final Widget Function(Map? innerProfile)? subtitleBuilder;

  /// Bots have no account, so none of the actions apply.
  final bool isBot;

  /// Placeholder colours behind the person icon when there is no photo.
  /// Mighty's popup is green where the others are blue.
  final Color? placeholderBackground;
  final Color? placeholderForeground;

  /// Text colour when this header is sitting on someone's equipped banner.
  ///
  /// Null means the plain white popup, which keeps the brown palette the rest
  /// of the app uses. A banner can be anything from pastel to near-black, so
  /// on one the header has to be told what will read against it — see
  /// [profileBannerInk].
  final Color? ink;

  const PlayerProfileHeader({
    super.key,
    required this.nickname,
    required this.profile,
    required this.game,
    required this.subtitle,
    this.subtitleBuilder,
    this.isBot = false,
    this.placeholderBackground,
    this.placeholderForeground,
    this.ink,
  });

  /// The photo is the one thing in this popup people look at first, and at 38
  /// it was smaller than the avatar in the room list it was opened from.
  static const double _avatarSize = 80;

  /// A narrow phone gives some of it back to the name and level beside it.
  static double _sizeFor(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 360 ? 68 : _avatarSize;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final inner = profile?['profile'] as Map?;
    final resolved = _photoOf(game, nickname, inner);
    final isBlockedUser = game.isBlocked(nickname);
    final editable = _canEditPhoto(game, nickname, inner);
    final nameColor = ink ?? Cartoon.onSurface(const Color(0xFF3E312A));
    final mutedColor =
        ink?.withValues(alpha: 0.78) ??
        Cartoon.onSurface(const Color(0xFF84766E));
    final titleName = isBot ? null : inner?['titleName'] as String?;

    return Row(
      children: [
        _buildAvatar(context, resolved, isBlockedUser, editable),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Above the nickname, the way the lobby seat and the four
              // game screens place it — a title read as part of the name
              // when it sat beside one.
              if (titleName != null && titleName.isNotEmpty) ...[
                _titleLine(inner?['titleKey'] as String?, titleName, ink),
              ],
              Text(
                nickname,
                style: TextStyle(
                  fontSize: TypeScale.headline,
                  fontWeight: FontWeight.w900,
                  color: nameColor,
                  // The title sits directly above with no gap of its own.
                  // At the default line height the font's own leading put
                  // a title's worth of air between the two, which read as
                  // a stray label rather than as this person's title.
                  height: titleName != null ? 1.15 : null,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              // Bots get the plain label in every screen: four of the six
              // build a level/exp strip here, and for a bot that strip is
              // rendered from a profile that will never arrive.
              if (isBot)
                Text(
                  l10n.profileBotSubtitle,
                  style: Cartoon.userText(
                    size: TypeScale.body,
                    weight: FontWeight.w500,
                    color: mutedColor,
                  ),
                )
              else if (subtitleBuilder != null)
                subtitleBuilder!(inner)
              else
                Text(
                  subtitle,
                  style: Cartoon.userText(
                    size: TypeScale.body,
                    weight: FontWeight.w500,
                    color: mutedColor,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The equipped title, above the nickname.
  ///
  /// No plate behind it — a title is the person's, not a badge the popup
  /// issues, and boxing it made the header read as two chips stacked. Bold and
  /// in the title's own colour is enough separation from the nickname under it.
  /// On a banner the chip is told what reads against it, and lightens itself
  /// if the fill is dark — the title colours were all chosen against cream,
  /// and several (the near-black pirate) vanish on a dark gradient.
  Widget _titleLine(String? titleKey, String titleName, Color? ink) {
    return TitleChip(
      titleKey: titleKey,
      titleName: titleName,
      fontSize: TypeScale.caption,
      iconSize: 12.5,
      fontWeight: FontWeight.w800,
      onInk: ink,
    );
  }

  Widget _buildAvatar(
    BuildContext context,
    String? resolved,
    bool blocked,
    bool editable,
  ) {
    final size = _sizeFor(context);
    if (isBot) {
      // Bots never have a photo, so the shared placeholder left every bot popup
      // opening on the same anonymous person icon. Rounded square to match the
      // human avatars beside it.
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8)],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: BotAvatar(size: size, name: nickname, borderRadius: 0),
        ),
      );
    }
    Widget framed(Widget child) => Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8)],
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(17), child: child),
    );
    final avatar = ProfileAvatar(
      photoUrl: resolved,
      size: size,
      borderRadius: 14,
      blocked: blocked,
      fallback: SizedBox(
        width: size,
        height: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color:
                placeholderBackground ??
                Cartoon.surface(const Color(0xFFE8F0F7)),
            borderRadius: const BorderRadius.all(Radius.circular(14)),
          ),
          child: Icon(
            Icons.person_outline,
            size: size * 0.55,
            color: placeholderForeground,
          ),
        ),
      ),
    );

    // Nothing to tap when there is neither a photo to enlarge nor a right to
    // replace one — a dead tap target reads as a broken button.
    final showsPhoto = resolved != null && !blocked;
    if (!showsPhoto && !editable) return framed(avatar);

    return GestureDetector(
      onTap: () {
        if (editable) {
          changeProfilePhoto(
            context,
            game,
            photoUrl: showsPhoto ? resolved : null,
            nickname: nickname,
          );
        } else {
          showEnlargedProfilePhoto(context, resolved!, nickname);
        }
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          framed(avatar),
          Positioned(
            right: -3,
            bottom: -3,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: editable
                    ? Cartoon.blue
                    : Colors.black.withValues(alpha: 0.55),
                shape: BoxShape.circle,
                border: Border.all(color: Cartoon.hairline),
              ),
              child: Icon(
                editable ? Icons.edit : Icons.zoom_in,
                size: 13,
                color: Cartoon.inkOn(Cartoon.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The popup's bottom bar: add the person as a friend, or, on your own popup,
/// change your photo and title.
class PlayerProfileFooter extends StatelessWidget {
  final String nickname;
  final Map<String, dynamic>? profile;
  final GameService game;
  final bool isBot;

  /// Closes the popup this sits in. Adding a friend dismisses it.
  final VoidCallback onCloseDialog;

  const PlayerProfileFooter({
    super.key,
    required this.nickname,
    required this.profile,
    required this.game,
    required this.onCloseDialog,
    this.isBot = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final buttons = <Widget>[];
    if (isBot) {
      // A bot has no account to act on.
    } else if (nickname == game.playerName) {
      final inner = profile?['profile'] as Map?;
      if (_canEditPhoto(game, nickname, inner)) {
        final photo = _photoOf(game, nickname, inner);
        buttons.add(
          _ActionButton(
            icon: Icons.photo_camera_rounded,
            label: l10n.profileChangePhoto,
            onTap: () => changeProfilePhoto(
              context,
              game,
              photoUrl: photo,
              nickname: nickname,
            ),
          ),
        );
      }
      // Titles are equipped in the shop's inventory. Not from inside a room:
      // that would cover a table that may be waiting on this player's turn.
      if (profile != null && game.currentRoomId.isEmpty) {
        buttons.add(
          _ActionButton(
            icon: Icons.badge_rounded,
            label: l10n.profileChangeTitle,
            onTap: () {
              final navigator = Navigator.of(context, rootNavigator: true);
              onCloseDialog();
              navigator.push(
                MaterialPageRoute(
                  builder: (_) => const ShopScreen(openTitles: true),
                ),
              );
            },
          ),
        );
      }
    } else if (!_accountMissing(profile, nickname)) {
      buttons.add(_friendButton(context, l10n));
    }
    if (buttons.isEmpty) return const SizedBox(height: 12);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 11),
      child: Row(
        spacing: 8,
        children: [for (final b in buttons) Expanded(child: b)],
      ),
    );
  }

  Widget _friendButton(BuildContext context, L10n l10n) {
    if (game.friends.contains(nickname)) {
      // Already friends: the button stays and says so when tapped — a dead grey
      // chip reads as "this is broken".
      return _ActionButton(
        icon: Icons.people_alt,
        label: l10n.gameAlreadyFriend,
        onTap: () {
          final messenger = ScaffoldMessenger.of(context);
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.gameAlreadyFriendToast)),
          );
        },
      );
    }
    if (game.sentFriendRequests.contains(nickname)) {
      return _ActionButton(
        icon: Icons.hourglass_top,
        label: l10n.gameCancelFriendRequestTooltip,
        onTap: () {
          final messenger = ScaffoldMessenger.of(context);
          game.cancelFriendRequestAction(nickname);
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.gameFriendRequestCancelled)),
          );
        },
      );
    }
    return _ActionButton(
      primary: true,
      icon: Icons.person_add,
      label: l10n.friendsAddFriend,
      onTap: () {
        final messenger = ScaffoldMessenger.of(context);
        game.addFriendAction(nickname);
        onCloseDialog();
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.gameFriendRequestSent)),
        );
      },
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = primary ? Colors.white : Cartoon.ink;
    return CartoonPressable(
      scale: 0.95,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 3),
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: primary ? null : Cartoon.paper,
          gradient: primary
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFF8B4A), Color(0xFFE24A1F)],
                )
              : null,
          borderRadius: BorderRadius.circular(23),
          border: primary
              ? null
              : Border.all(color: Cartoon.ink.withValues(alpha: 0.18)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cartoon.text(size: TypeScale.bodyLarge, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The "⋯" beside the close button: block and report, spelled out. They are
/// rarely wanted, and as two bare icons beside the friend button nobody could
/// say which was which.
class PlayerProfileMenuButton extends StatelessWidget {
  final String nickname;
  final Map<String, dynamic>? profile;
  final GameService game;
  final VoidCallback onCloseDialog;

  /// What to draw on: the header's text colour.
  final Color color;

  const PlayerProfileMenuButton({
    super.key,
    required this.nickname,
    required this.profile,
    required this.game,
    required this.onCloseDialog,
    required this.color,
  });

  /// Whether there is anybody to block or report.
  static bool shows(
    GameService game,
    String nickname,
    Map<String, dynamic>? profile,
  ) => nickname != game.playerName && !_accountMissing(profile, nickname);

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final blocked = game.isBlocked(nickname);
    PopupMenuItem<String> item(
      String value,
      String title,
      String description, {
      Color? titleColor,
    }) => PopupMenuItem<String>(
      value: value,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: Cartoon.text(
              size: TypeScale.bodyLarge,
              color: titleColor ?? Cartoon.ink,
            ),
          ),
          Text(
            description,
            style: Cartoon.userText(
              size: TypeScale.caption,
              weight: FontWeight.w500,
              color: Cartoon.ink.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );

    return PopupMenuButton<String>(
      tooltip: l10n.lobbySeeMore,
      position: PopupMenuPosition.under,
      color: Cartoon.paper,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      padding: EdgeInsets.zero,
      onSelected: (value) =>
          value == 'block' ? _toggleBlock(context, l10n) : _report(context),
      itemBuilder: (_) => [
        item(
          'block',
          blocked ? l10n.gameUnblock : l10n.gameBlock,
          blocked ? l10n.profileUnblockDesc : l10n.profileBlockDesc,
        ),
        item(
          'report',
          l10n.gameReport,
          l10n.profileReportDesc,
          titleColor: Cartoon.onSurface(const Color(0xFFC62828)),
        ),
      ],
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.more_horiz_rounded, size: 22, color: color),
      ),
    );
  }

  void _report(BuildContext context) {
    // Closing the profile dialog takes this widget's context down with it, so
    // the report dialog has to be opened on the navigator that outlives it.
    final navigator = Navigator.of(context, rootNavigator: true);
    onCloseDialog();
    showProfileReportDialog(navigator.context, nickname, game);
  }

  void _toggleBlock(BuildContext context, L10n l10n) {
    final messenger = ScaffoldMessenger.of(context);
    if (game.isBlocked(nickname)) {
      game.unblockUserAction(nickname);
      messenger.showSnackBar(SnackBar(content: Text(l10n.gameUnblocked)));
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.blockConfirmTitle),
        content: Text(l10n.blockConfirmBody(nickname)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              game.blockUserAction(nickname);
              messenger.showSnackBar(SnackBar(content: Text(l10n.gameBlocked)));
            },
            child: Text(l10n.gameBlock),
          ),
        ],
      ),
    );
  }
}

/// Full-screen look at someone's profile photo. Pinch to zoom, tap to leave.
void showEnlargedProfilePhoto(
  BuildContext context,
  String url,
  String nickname,
) {
  showDialog(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => GestureDetector(
      onTap: () => Navigator.pop(ctx),
      child: Stack(
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  // A plain Image, not ProfileAvatar: that one is built to
                  // crop to a fixed square, which is the opposite of what
                  // "let me see it properly" means.
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 64,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 40,
            child: Text(
              nickname,
              textAlign: TextAlign.center,
              style: Cartoon.userText(
                size: TypeScale.bodyLarge,
                weight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Ask, then remove the photo.
///
/// Removing keeps the paid pass — the server only drops the key — so another
/// photo can go up during whatever is left of the period. The confirmation
/// says so, because "delete" on something bought reads as forfeiting it.
Future<void> confirmDeleteProfilePhoto(
  BuildContext context,
  GameService game,
) async {
  final l10n = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      backgroundColor: Cartoon.paper,
      surfaceTintColor: Colors.transparent,
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      title: Text(
        l10n.profilePhotoDelete,
        style: Cartoon.text(size: TypeScale.title),
      ),
      content: Text(
        l10n.profilePhotoDeleteConfirm,
        style: Cartoon.userText(
          size: TypeScale.bodyLarge,
          weight: FontWeight.w500,
          height: 1.5,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          style: TextButton.styleFrom(foregroundColor: Cartoon.ink),
          child: Text(
            l10n.commonCancel,
            style: Cartoon.text(size: TypeScale.bodyLarge),
          ),
        ),
        gameButton(
          l10n.profilePhotoDelete,
          () => Navigator.pop(ctx, true),
          color: Cartoon.red,
          height: 44,
          size: TypeScale.bodyLarge,
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  game.deleteProfilePhoto();
  messenger.showSnackBar(SnackBar(content: Text(l10n.profilePhotoDeleted)));
}

/// One change at a time. The upload no longer blocks the screen, so nothing
/// stops a second tap — and the server invalidates the previous token when it
/// issues a new one, which would fail the upload already in flight.
bool _changeInFlight = false;

/// Pick a source, crop, upload — the flow behind tapping your own avatar.
///
/// The upload runs in the background. An earlier version threw a full-screen
/// barrier over everything until it finished, which was fine in a lobby and
/// bad everywhere else: the barrier outlived the screen it was raised on, so a
/// host starting the game mid-upload left the player unable to touch their own
/// first turn. Nothing here is worth blocking a game for — it is a cosmetic
/// that can land whenever it lands.
///
/// [photoUrl] is the photo already on show, if any. Its presence adds the two
/// entries that need one: looking at it full-size, and removing it. Without it
/// the owner of a photo was the only person who could not enlarge it — tapping
/// your own avatar came straight here while everyone else got the viewer.
Future<void> changeProfilePhoto(
  BuildContext context,
  GameService game, {
  String? photoUrl,
  String nickname = '',
}) async {
  final l10n = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  if (_changeInFlight) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.profilePhotoUploadBusy)),
    );
    return;
  }
  // Both taken before the first await: the sheet and the picker are long
  // enough gaps that the context can be gone by the time we come back.
  final navigator = Navigator.of(context);
  final overlay = Overlay.of(context, rootOverlay: true);

  final choice = await showModalBottomSheet<Object>(
    context: context,
    backgroundColor: Cartoon.paper,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Text(
              l10n.profilePhotoSourceTitle,
              style: Cartoon.text(size: TypeScale.bodyLarge),
            ),
          ),
          // Said before the picker opens, not after a rejection: the photo is
          // machine-screened and public. Both the privacy policy and the terms
          // say so, but this is where someone is actually about to upload.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              l10n.profilePhotoUploadNotice,
              textAlign: TextAlign.center,
              style: Cartoon.userText(
                size: TypeScale.caption,
                weight: FontWeight.w500,
                color: Cartoon.onSurface(const Color(0xFF8A8078)),
                height: 1.35,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(
              Icons.photo_camera_rounded,
              color: Cartoon.blue,
            ),
            title: Text(l10n.profilePhotoFromCamera),
            onTap: () => Navigator.pop(sheetCtx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(
              Icons.photo_library_rounded,
              color: Cartoon.blue,
            ),
            title: Text(l10n.profilePhotoFromGallery),
            onTap: () => Navigator.pop(sheetCtx, ImageSource.gallery),
          ),
          // The two that need a photo to already exist, kept below the divider
          // so the notice above still reads as being about uploading.
          if (photoUrl != null) ...[
            const Divider(height: 1, indent: 20, endIndent: 20),
            ListTile(
              leading: const Icon(Icons.zoom_in, color: Cartoon.blue),
              title: Text(l10n.profilePhotoViewLarge),
              onTap: () => Navigator.pop(sheetCtx, 'view'),
            ),
            // Deleting keeps the paid pass — the server only drops the key —
            // so another photo can be uploaded afterwards.
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Cartoon.onSurface(const Color(0xFFE57373)),
              ),
              title: Text(
                l10n.profilePhotoDelete,
                style: TextStyle(
                  color: Cartoon.onSurface(const Color(0xFFC62828)),
                ),
              ),
              onTap: () => Navigator.pop(sheetCtx, 'delete'),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (choice == null) return; // dismissed the sheet

  // The sheet closed across an await; the context it was raised on may be gone.
  if (!context.mounted) return;
  if (choice == 'view') {
    showEnlargedProfilePhoto(context, photoUrl!, nickname);
    return;
  }
  if (choice == 'delete') {
    await confirmDeleteProfilePhoto(context, game);
    return;
  }
  final source = choice as ImageSource;

  // An OverlayEntry rather than a dialog route: insert/remove are synchronous,
  // and it rides above whatever screen the player moves to while the upload
  // runs. It ignores pointers, so riding along costs them nothing.
  OverlayEntry? notice;
  final PhotoUploadResult result;
  _changeInFlight = true;
  try {
    result = await ProfilePhotoService.pickAndUpload(
      game,
      source: source,
      // Square it here rather than letting the server centre-crop blind —
      // that is what was lopping the top off portraits.
      crop: (bytes) => navigator.push(
        MaterialPageRoute(builder: (_) => PhotoCropScreen(bytes: bytes)),
      ),
      // Upload can take the full 30s timeout on a bad connection. Say so, or
      // the photo simply doesn't change and the user assumes it failed.
      onUploadBegin: () {
        notice = OverlayEntry(
          builder: (_) => _UploadingNotice(label: l10n.profilePhotoUploading),
        );
        overlay.insert(notice!);
      },
    );
  } finally {
    notice?.remove();
    _changeInFlight = false;
  }

  if (result.cancelled) return;

  // A denial can only be undone in system settings, so a snackbar telling them
  // to go there is a dead end — offer to take them.
  if (result.error == 'camera_denied' || result.error == 'photo_denied') {
    final camera = result.error == 'camera_denied';
    // The context this was called with belongs to the profile dialog, which is
    // very likely gone by now — the user was off in the system picker. The
    // navigator outlives all of it.
    if (!navigator.mounted) return;
    await _promptOpenSettings(
      navigator.context,
      title: camera
          ? l10n.profilePhotoCameraDeniedTitle
          : l10n.profilePhotoPhotoDeniedTitle,
      body: camera
          ? l10n.profilePhotoCameraDeniedBody
          : l10n.profilePhotoPhotoDeniedBody,
    );
    return;
  }

  final String msg;
  if (result.ok) {
    msg = l10n.profilePhotoChanged;
  } else if (result.error == 'no_active_item') {
    msg = l10n.profilePhotoNeedItem;
  } else if (result.error == 'image_rejected') {
    msg = l10n.profilePhotoRejected;
  } else if (result.error == 'moderation_unavailable') {
    msg = l10n.profilePhotoModerationDown;
  } else {
    msg = l10n.profilePhotoUploadFailed;
  }
  messenger.showSnackBar(SnackBar(content: Text(msg)));
}

/// Ask whether to jump to the system settings page for this app, and go there
/// if they say yes.
///
/// The channel is hand-rolled on both platforms (MainActivity.kt,
/// AppDelegate.swift). url_launcher can open `app-settings:` on iOS but has no
/// Android equivalent, and a permissions plugin would add a pod to a project
/// that has already lost time to CocoaPods conflicts.
const _appSettingsChannel = MethodChannel('com.jiny.tichuOnline/app_settings');

Future<void> _promptOpenSettings(
  BuildContext context, {
  required String title,
  required String body,
}) async {
  final l10n = L10n.of(context);
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      backgroundColor: Cartoon.paper,
      surfaceTintColor: Colors.transparent,
      title: Text(title, style: Cartoon.text(size: TypeScale.title)),
      content: Text(
        body,
        style: Cartoon.userText(
          size: TypeScale.bodyLarge,
          weight: FontWeight.w600,
          height: 1.5,
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          style: TextButton.styleFrom(foregroundColor: Cartoon.ink),
          child: Text(
            l10n.commonCancel,
            style: Cartoon.text(size: TypeScale.bodyLarge),
          ),
        ),
        gameButton(
          l10n.profilePhotoOpenSettings,
          () => Navigator.pop(ctx, true),
          height: 44,
          size: TypeScale.bodyLarge,
        ),
      ],
    ),
  );
  if (go != true) return;
  try {
    await _appSettingsChannel.invokeMethod<bool>('openAppSettings');
  } on PlatformException {
    // Nothing useful to say — they are already looking at instructions that
    // name the settings screen.
  } on MissingPluginException {
    // Desktop/web builds have no host side; the dialog text still stands.
  }
}

/// A strip that says the upload is running, without taking the screen away.
/// Wrapped in IgnorePointer so every tap goes straight through to the game
/// underneath — the whole point of moving the upload to the background.
class _UploadingNotice extends StatelessWidget {
  final String label;
  const _UploadingNotice({required this.label});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Positioned(
      left: 12,
      right: 12,
      bottom: media.padding.bottom + 16,
      child: IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Cartoon.cream,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Cartoon.hairline),
              boxShadow: Cartoon.softShadow,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: Cartoon.orange,
                    strokeWidth: 2.6,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: Cartoon.userText(
                      size: TypeScale.body,
                      weight: FontWeight.w700,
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
}

/// Report someone. One copy for all six popups; Skull King and the lobby had
/// no report button at all because neither had a copy of this.
void showProfileReportDialog(
  BuildContext context,
  String nickname,
  GameService game,
) {
  final reasonController = TextEditingController();
  final l10n = L10n.of(context);
  // Each reason carries a code, because what gets hidden from the reporter
  // depends on WHAT they reported — the photo, the title, or what the person is
  // saying. The label alone cannot say that; it is localized text.
  final inner = game.profileFor(nickname)?['profile'] as Map?;
  final hasPhoto = (inner?['photoUrl']?.toString().isNotEmpty ?? false);
  final hasCustomTitle =
      (inner?['titleKey']?.toString().startsWith('custom:') ?? false);
  final reasons = <MapEntry<String, String>>[
    MapEntry('abuse', l10n.gameReportReasonAbuse),
    MapEntry('spam', l10n.gameReportReasonSpam),
    MapEntry('nickname', l10n.gameReportReasonNickname),
    // Offered only when there is one to report: a photo reason on a user with
    // the default avatar files a complaint about nothing.
    if (hasPhoto) MapEntry('photo', l10n.lobbyReportReasonPhoto),
    if (hasCustomTitle) MapEntry('title', l10n.gameReportReasonTitle),
    MapEntry('gameplay', l10n.gameReportReasonGameplay),
    MapEntry('other', l10n.gameReportReasonOther),
  ];
  String? selectedReason;
  String? selectedReasonCode;
  final rootMessenger = ScaffoldMessenger.of(context);

  showDialog(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (ctx, setLocalState) {
        final media = MediaQuery.of(ctx);
        return AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
            backgroundColor: Cartoon.paper,
            surfaceTintColor: Colors.transparent,
            titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            title: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Cartoon.red,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Cartoon.inkOn(Cartoon.red),
                      width: 1.6,
                    ),
                  ),
                  child: const Icon(
                    Icons.flag_rounded,
                    size: 19,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.gameReportTitle(nickname),
                    style: Cartoon.text(size: TypeScale.title),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 420,
                maxHeight: media.size.height * 0.55,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The warning reads better as a line of small print than as
                    // a bordered red box shouting before anything is chosen.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.info_outline,
                            size: 14,
                            color: Cartoon.onSurface(const Color(0xFFC98A8A)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            l10n.gameReportWarning,
                            style: Cartoon.userText(
                              size: TypeScale.caption,
                              weight: FontWeight.w500,
                              color: Cartoon.onSurface(const Color(0xFFA47C7C)),
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    formFieldLabel(l10n.gameSelectReason),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: reasons
                          .map(
                            (r) => ChoicePill(
                              label: r.value,
                              selected: selectedReason == r.value,
                              accent: Cartoon.red,
                              onTap: () => setLocalState(() {
                                selectedReason = r.value;
                                selectedReasonCode = r.key;
                              }),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 16),
                    formFieldLabel(l10n.gameReportDetailLabel),
                    TextField(
                      controller: reasonController,
                      maxLines: 3,
                      maxLength: 500,
                      style: Cartoon.userText(
                        size: TypeScale.body,
                        weight: FontWeight.w500,
                      ),
                      decoration: formFieldDecoration(
                        l10n.gameReportDetailHint,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                style: TextButton.styleFrom(foregroundColor: Cartoon.ink),
                child: Text(
                  l10n.gameCancel,
                  style: Cartoon.text(size: TypeScale.bodyLarge),
                ),
              ),
              gameButton(
                l10n.gameReportSubmit,
                selectedReason == null
                    ? null
                    : () {
                        final detail = reasonController.text.trim();
                        final reason = detail.isEmpty
                            ? selectedReason!
                            : '${selectedReason!} / $detail';
                        Navigator.pop(ctx);
                        game.reportResultSuccess = null;
                        game.reportResultMessage = null;
                        game.reportUserAction(
                          nickname,
                          reason,
                          reasonCode: selectedReasonCode,
                        );
                        // Drop the listener on a timer too, in case the server
                        // never answers — otherwise it outlives the dialog.
                        late void Function() listener;
                        Timer? cleanupTimer;
                        listener = () {
                          if (game.reportResultMessage != null) {
                            game.removeListener(listener);
                            cleanupTimer?.cancel();
                            final success = game.reportResultSuccess == true;
                            rootMessenger.showSnackBar(
                              SnackBar(
                                content: Text(game.reportResultMessage!),
                                backgroundColor: success ? null : Cartoon.red,
                              ),
                            );
                            game.reportResultSuccess = null;
                            game.reportResultMessage = null;
                          }
                        };
                        game.addListener(listener);
                        cleanupTimer = Timer(const Duration(seconds: 10), () {
                          game.removeListener(listener);
                        });
                      },
                color: Cartoon.red,
                height: 44,
                size: TypeScale.bodyLarge,
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Body of a bot's profile popup.
///
/// Bots have no account, so `requestProfile` comes back empty and every popup
/// rendered its "profile not found" error — which reads as a bug rather than as
/// "this is a bot". Shared by the six screens that open a profile popup, for the
/// same reason the header is.
///// The "this profile is private" panel. Shown for accounts with the privacy
/// pass, and for the seats of an admin filler room.
Widget privateProfileNotice(L10n l10n) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
    decoration: BoxDecoration(
      color: Cartoon.cream,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Cartoon.ink.withValues(alpha: 0.3), width: 1.6),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.lock_rounded,
          size: 30,
          color: Cartoon.onSurface(const Color(0xFF7E57C2)),
        ),
        const SizedBox(height: 10),
        Text(
          l10n.profilePrivateTitle,
          textAlign: TextAlign.center,
          style: Cartoon.text(size: TypeScale.body),
        ),
        const SizedBox(height: 5),
        Text(
          l10n.profilePrivateBody,
          textAlign: TextAlign.center,
          style: Cartoon.userText(
            size: TypeScale.caption,
            weight: FontWeight.w500,
            color: Cartoon.ink.withValues(alpha: 0.78),
          ),
        ),
      ],
    ),
  );
}

Widget botProfileBody(BuildContext context) {
  final l10n = L10n.of(context);
  // Wrapped so the card keeps its natural height: the dialog hands its content
  // a tight vertical constraint, and without this the card stretched down the
  // whole popup with the text stranded at the top.
  return Column(mainAxisSize: MainAxisSize.min, children: [_botCard(l10n)]);
}

Widget _botCard(L10n l10n) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: Cartoon.cream,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Cartoon.ink.withValues(alpha: 0.3), width: 1.6),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.smart_toy_rounded,
          size: 20,
          color: Cartoon.onSurface(const Color(0xFF3949AB)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.profileBotHeadline,
                style: Cartoon.text(
                  size: TypeScale.body,
                  color: Cartoon.onSurface(const Color(0xFF3949AB)),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.profileBotBody,
                style: Cartoon.userText(
                  size: TypeScale.caption,
                  weight: FontWeight.w500,
                  color: Cartoon.onSurface(const Color(0xFF5C5F73)),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Level + experience strip shown under the nickname in a profile popup.
///
/// Four of the six popups carried a byte-identical private copy of this, and
/// the two that did not (Skull King, Mighty) ended up looking different from the
/// rest — Skull King showed a bare "Lv.N" box in the body instead.
/// [ink] recolours the strip for a header sitting on an equipped banner. The
/// default is a black bar on a pale track, which is the right contrast on the
/// cream popup and unreadable on a dark one.
Widget profileLevelStrip(int level, int expTotal, {Color? ink}) {
  final p = LevelCurve.progress(level, expTotal);
  return Row(
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: Cartoon.yellow,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'Lv.$level',
          style: Cartoon.text(
            size: TypeScale.body,
            color: Cartoon.inkOn(Cartoon.yellow),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Container(
          height: 8,
          decoration: BoxDecoration(
            color: (ink ?? Cartoon.ink).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(4),
          ),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: p.fraction.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => FractionallySizedBox(
              widthFactor: v,
              child: Container(color: Cartoon.green),
            ),
          ),
        ),
      ),
      const SizedBox(width: 6),
      Text(
        '${p.expInLevel}/${p.expToNext}',
        style: Cartoon.userText(
          size: TypeScale.caption,
          weight: FontWeight.w500,
          color:
              ink?.withValues(alpha: 0.75) ??
              Cartoon.ink.withValues(alpha: 0.78),
        ),
      ),
    ],
  );
}
