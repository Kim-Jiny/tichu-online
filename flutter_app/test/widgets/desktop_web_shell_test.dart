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
import 'package:tichu_online/widgets/desktop_web_shell.dart';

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

  Future<GameService> pump(WidgetTester tester, Size size) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = GameService(_Network());
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: game,
        child: MaterialApp(
          navigatorKey: navigatorKey,
          locale: const Locale('ko'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          builder: (context, child) =>
              DesktopWebShell(navigatorKey: navigatorKey, child: child!),
          home: const Scaffold(
            body: HiddenBySidePanel(child: Text('chat button')),
          ),
        ),
      ),
    );
    return game;
  }

  testWidgets('a wide window keeps the app in a centred column', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 810));
    final app = tester.getRect(find.byType(Scaffold));
    expect(
      app.width,
      closeTo(DesktopWebShell.columnWidth(const Size(1440, 810)), 0.01),
    );
    expect(app.center.dx, 720);
    // Logged out there is nothing to put beside it.
    expect(find.text('chat button'), findsOneWidget);
  });

  testWidgets('the side panel comes with a login and takes over the chat', (
    tester,
  ) async {
    final game = await pump(tester, const Size(1440, 810));
    game.playerId = 'me';
    game.currentRoomId = 'room';
    game.notifyListeners();
    await tester.pump();
    await tester.pump();
    expect(find.text('chat button'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'hello');
    expect(tester.takeException(), isNull);

    game.playerId = '';
    game.notifyListeners();
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('chat button'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a narrow window is the app alone', (tester) async {
    final game = await pump(tester, const Size(400, 800));
    game.playerId = 'me';
    game.notifyListeners();
    await tester.pump();
    expect(tester.getSize(find.byType(Scaffold)).width, 400);
    expect(find.text('chat button'), findsOneWidget);
  });
}
