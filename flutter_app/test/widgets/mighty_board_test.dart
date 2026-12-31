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
import 'package:tichu_online/services/game_service.dart';
import 'package:tichu_online/services/network_service.dart';
import 'package:tichu_online/l10n/app_localizations.dart';
import 'package:tichu_online/services/app_assets_service.dart';
import 'package:tichu_online/services/locale_service.dart';
import 'package:tichu_online/services/session_service.dart';
import 'package:tichu_online/screens/mighty_game_screen.dart';
import 'package:tichu_online/utils/desktop_web.dart';
import 'package:tichu_online/widgets/scenic_table.dart';
import 'package:tichu_online/widgets/web_game_stage.dart';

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
  late _Network network;
  late GameService game;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FirebasePlatform.instance = _Core();
    FirebaseMessagingPlatform.instance = _Messaging();
    network = _Network();
    game = GameService(network)
      ..playerName = '지니'
      ..playerId = 'me';
  });
  tearDown(() async {
    game.dispose();
    network.dispose();
    await network.incoming.close();
  });

  // A six-seat auction on a 360x780 phone once lost its table: the board gave
  // the bidding controls more height than it had to spare.
  testWidgets('six-seat bidding keeps the table and the seats apart', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 780);
    t.view.padding = const FakeViewPadding(top: 34, bottom: 48);
    t.view.viewPadding = const FakeViewPadding(top: 34, bottom: 48);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NetworkService>.value(value: network),
          ChangeNotifierProvider<GameService>.value(value: game),
          ChangeNotifierProvider(create: (_) => LocaleService()),
          ChangeNotifierProvider(create: (_) => AppAssetsService()),
          ChangeNotifierProvider(create: (_) => SessionService(network, game)),
        ],
        child: const MaterialApp(
          locale: Locale('ko'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: MightyGameScreen(),
        ),
      ),
    );
    network.incoming.add({'type': 'room_joined', 'roomId': 'r1'});
    network.incoming.add({
      'type': 'game_state',
      'state': {
        'gameType': 'mighty',
        'mode': '6p',
        'phase': 'bidding',
        'round': 2,
        'currentPlayer': 'me',
        'isMyTurn': true,
        'players': [
          for (var i = 0; i < 6; i++)
            {
              'id': i == 0 ? 'me' : 'p$i',
              'name': 'seat$i',
              'position': i == 0 ? 'self' : 'p$i',
              'cardCount': 8,
            },
        ],
        'myCards': [
          for (final r in ['A', 'K', 'Q', 'J', '10', '9', '8', '7'])
            'mighty_spade_$r',
        ],
      },
    });
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
    t.takeException(); // platform channels that do not exist in tests

    expect(t.getSize(find.byType(SobanTable)).height, greaterThan(200));
    // The upper and lower seat on one side must not share pixels.
    final upper = t.getRect(find.text('seat2').last);
    final lower = t.getRect(find.text('seat1').last);
    expect((upper.center.dy - lower.center.dy).abs(), greaterThan(90));

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  // Widening the window with the board's chat open once left two chats side by
  // side, each holding its own half-written line.
  testWidgets('resizing leaves one chat holding one draft', (t) async {
    debugDesktopWebOverride = true;
    addTearDown(() => debugDesktopWebOverride = null);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1200, 800);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NetworkService>.value(value: network),
          ChangeNotifierProvider<GameService>.value(value: game),
          ChangeNotifierProvider(create: (_) => LocaleService()),
          ChangeNotifierProvider(create: (_) => AppAssetsService()),
          ChangeNotifierProvider(create: (_) => SessionService(network, game)),
        ],
        child: const MaterialApp(
          locale: Locale('ko'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: WebGameStage(child: MightyGameScreen()),
        ),
      ),
    );
    network.incoming.add({'type': 'room_joined', 'roomId': 'r1'});
    network.incoming.add({
      'type': 'game_state',
      'state': {
        'gameType': 'mighty',
        'phase': 'bidding',
        'currentPlayer': 'me',
        'isMyTurn': true,
        'players': [
          for (var i = 0; i < 5; i++)
            {
              'id': i == 0 ? 'me' : 'p$i',
              'name': 'seat$i',
              'position': i == 0 ? 'self' : 'p$i',
              'cardCount': 10,
            },
        ],
        'myCards': ['mighty_spade_A'],
      },
    });
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
      t.takeException(); // platform channels that do not exist in tests
    }

    String typed() =>
        t.widget<TextField>(find.byType(TextField)).controller!.text;

    await settle();
    await t.enterText(find.byType(TextField), 'wide');

    t.view.physicalSize = const Size(999, 800);
    await settle();
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.byIcon(Icons.chat_bubble_outline_rounded).first);
    await settle();
    expect(typed(), 'wide');
    await t.enterText(find.byType(TextField), 'narrow');

    t.view.physicalSize = const Size(1200, 800);
    await settle();
    expect(find.byType(TextField), findsOneWidget);
    expect(typed(), 'narrow');

    t.view.physicalSize = const Size(999, 800);
    await settle();
    expect(find.byType(TextField), findsNothing);

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
