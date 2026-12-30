import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';

/// The friends list that stands beside the desktop lobby, online ones first.
class FriendsRail extends StatefulWidget {
  const FriendsRail({super.key, required this.onTapName});

  final ValueChanged<String> onTapName;

  @override
  State<FriendsRail> createState() => _FriendsRailState();
}

class _FriendsRailState extends State<FriendsRail> {
  @override
  void initState() {
    super.initState();
    context.read<GameService>().requestFriends();
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    final l10n = L10n.of(context);
    int rank(Map<String, dynamic> f) => f['isOnline'] == true ? 0 : 1;
    final friends = [...game.friendsData]
      ..sort((a, b) => rank(a) - rank(b));
    final faded = Cartoon.ink.withValues(alpha: 0.65);
    if (friends.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            l10n.friendsEmptyList,
            textAlign: TextAlign.center,
            style: Cartoon.text(size: TypeScale.body, color: faded),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 8),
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
          onTap: () => widget.onTapName(name),
          leading: Icon(
            Icons.circle,
            size: 10,
            color: online
                ? const Color(0xFF3DB46D)
                : Cartoon.ink.withValues(alpha: 0.25),
          ),
          minLeadingWidth: 12,
          title: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cartoon.userText(size: TypeScale.bodyLarge),
          ),
          subtitle: Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cartoon.userText(size: TypeScale.caption, color: faded),
          ),
        );
      },
    );
  }
}
