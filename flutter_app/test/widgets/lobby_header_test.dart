import 'dart:io';
import 'package:flutter/services.dart';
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
import 'package:tichu_online/screens/lobby_screen.dart';
import 'package:tichu_online/services/locale_service.dart';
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
  setUpAll(() async {
    // The real face: the test font's square glyphs would measure something
    // no player sees.
    final font = FontLoader('Pretendard');
    for (final file in ['Regular', 'Bold']) {
      font.addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/Pretendard-$file.ttf').readAsBytesSync(),
          ),
        ),
      );
    }
    await font.load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({'missions_help_seen': true});
    FirebasePlatform.instance = _Core();
    FirebaseMessagingPlatform.instance = _Messaging();
  });

  // A balance just short of a million is the widest one the header shows.
  testWidgets('the lobby header fits at every phone width', (t) async {
    final network = _Network();
    final game = GameService(network)
      ..playerName = 'WWWWWWWWWW'
      ..level = 99
      ..gold = 999999
      ..walletLoaded = true;
    final overflows = <String>[];
    final report = FlutterError.onError;
    var width = 320.0;
    FlutterError.onError = (details) {
      final text = details.exceptionAsString();
      if (text.contains('overflowed')) overflows.add('$width: $text');
    };
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 700);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NetworkService>.value(value: network),
          ChangeNotifierProvider<GameService>.value(value: game),
          ChangeNotifierProvider(create: (_) => LocaleService()),
          ChangeNotifierProvider(create: (_) => AppAssetsService()),
          ChangeNotifierProvider(create: (_) => SessionService(network, game)),
        ],
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Pretendard'),
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: const LobbyScreen(),
        ),
      ),
    );
    network.incoming.add({
      'type': 'mailbox_result',
      'success': true,
      'unread': 1,
      'mail': [
        {'id': 1, 'title': 't', 'body': 'b', 'reward_gold': 5, 'created_at': '2026-12-29T00:00:00Z'},
      ],
    });
    for (; width <= 430; width++) {
      t.view.physicalSize = Size(width, 700);
      await t.pump(const Duration(milliseconds: 100));
    }
    // Turned on its side with a notch at both ends.
    width = 667;
    t.view.padding = const FakeViewPadding(left: 47, right: 47);
    t.view.viewPadding = const FakeViewPadding(left: 47, right: 47);
    t.view.physicalSize = Size(width, 375);
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    FlutterError.onError = report;
    t.takeException();
    game.dispose();
    network.dispose();
    await network.incoming.close();
    expect(game.unreadMailCount, 1);
    expect(overflows.map((o) => o.split('\n').first).toSet(), isEmpty);
  });
}
