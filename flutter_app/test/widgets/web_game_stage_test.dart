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
import 'package:tichu_online/utils/desktop_web.dart';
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

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => setState(() => _count++),
      child: Text('$_count'),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FirebasePlatform.instance = _Core();
    FirebaseMessagingPlatform.instance = _Messaging();
    debugDesktopWebOverride = true;
  });
  tearDown(() => debugDesktopWebOverride = null);

  Future<Size> pump(WidgetTester tester, Size window) async {
    tester.view
      ..physicalSize = window
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Size board;
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => GameService(_Network()),
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: WebGameStage(
            child: Builder(
              builder: (context) {
                board = MediaQuery.sizeOf(context);
                return const HiddenBySidePanel(child: Text('chat button'));
              },
            ),
          ),
        ),
      ),
    );
    return board;
  }

  testWidgets('a computer gets an enlarged board and a side panel', (
    tester,
  ) async {
    final board = await pump(tester, const Size(1440, 810));
    expect(board.height, lessThan(810));
    expect(board.width, lessThan(1440 - WebGameStage.sideWidth));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('chat button'), findsNothing);
    await tester.enterText(find.byType(TextField), 'hello');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a narrow window gets the board as it is', (tester) async {
    final board = await pump(tester, const Size(400, 800));
    expect(board, const Size(400, 800));
    expect(find.byType(TextField), findsNothing);
    expect(find.text('chat button'), findsOneWidget);
  });

  testWidgets('resizing keeps what the player had picked and typed', (
    tester,
  ) async {
    await pump(tester, const Size(1200, 800));
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => GameService(_Network()),
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: const WebGameStage(child: _Counter()),
        ),
      ),
    );
    await tester.tap(find.text('0'));
    await tester.enterText(find.byType(TextField), 'draft');

    tester.view.physicalSize = const Size(999, 800);
    await tester.pump();
    expect(find.text('1'), findsOneWidget);

    tester.view.physicalSize = const Size(1200, 800);
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    expect(find.text('draft'), findsOneWidget);
  });
}
