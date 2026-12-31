import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
// Platform fakes isolate GameService from native Firebase in this test.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_messaging_platform_interface/firebase_messaging_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tichu_online/l10n/app_localizations.dart';
import 'package:tichu_online/services/game_service.dart';
import 'package:tichu_online/services/network_service.dart';
import 'package:tichu_online/screens/friends_screen.dart';
import 'package:tichu_online/services/app_assets_service.dart';
import 'package:tichu_online/services/session_service.dart';

class _Core extends FirebasePlatform {
  @override
  FirebaseAppPlatform app([String name = '[DEFAULT]']) => FirebaseAppPlatform(
    name,
    const FirebaseOptions(
      apiKey: 'test',
      appId: 'test',
      messagingSenderId: 'test',
      projectId: 'test',
    ),
  );
}

class _Messaging extends FirebaseMessagingPlatform {
  @override
  FirebaseMessagingPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  FirebaseMessagingPlatform setInitialValues({bool? isAutoInitEnabled}) => this;
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
}

class _Network extends NetworkService {
  final incoming = StreamController<Map<String, dynamic>>.broadcast();
  final sent = <Map<String, dynamic>>[];
  final queued = <Map<String, dynamic>>[];

  @override
  Stream<Map<String, dynamic>> get messageStream => incoming.stream;
  @override
  void send(Map<String, dynamic> data) => sent.add(Map.of(data));
  @override
  Future<void> queueForRetry(Map<String, dynamic> data) async {
    queued.add(Map.of(data));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FirebasePlatform.instance = _Core();
    FirebaseMessagingPlatform.instance = _Messaging();
  });

  // Four seats was once assumed for every room, offering to watch a mighty
  // room with two seats free and to join a full two-seat one.
  testWidgets('the server says whether a friend\'s room can be joined', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(500, 900);
    addTearDown(t.view.reset);
    final network = _Network();
    final game = GameService(network)..playerName = 'me';
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NetworkService>.value(value: network),
          ChangeNotifierProvider<GameService>.value(value: game),
          ChangeNotifierProvider(create: (_) => AppAssetsService()),
          ChangeNotifierProvider(create: (_) => SessionService(network, game)),
        ],
        child: const MaterialApp(
          locale: Locale('ko'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: FriendsScreen(),
        ),
      ),
    );
    Future<void> friend(int players, bool canJoin, {bool watch = true}) async {
      network.incoming.add({
        'type': 'friends_list',
        'friends': [
          {
            'nickname': 'pal',
            'isOnline': true,
            'roomId': 'r1',
            'roomName': 'room',
            'roomPlayerCount': players,
            'roomInGame': false,
            'roomCanJoin': canJoin,
            'roomCanSpectate': watch,
          },
        ],
      });
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
    }

    final l10n = lookupL10n(const Locale('ko'));
    await friend(4, true);
    expect(find.text(l10n.friendsJoinRoom), findsOneWidget);
    await friend(2, false);
    expect(find.text(l10n.friendsSpectateRoom), findsOneWidget);
    expect(find.text(l10n.friendsJoinRoom), findsNothing);
    // Full, and the host has turned watching off.
    await friend(4, false, watch: false);
    expect(find.text(l10n.friendsSpectateRoom), findsNothing);
    expect(find.text(l10n.friendsJoinRoom), findsNothing);

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    game.dispose();
    network.dispose();
    await network.incoming.close();
  });
}
