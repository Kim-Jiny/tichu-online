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
import 'package:tichu_online/widgets/player_profile_dialog.dart';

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

Map<String, dynamic> _profile(String nickname, [Map<String, dynamic>? more]) =>
    {
      'type': 'profile_result',
      'nickname': nickname,
      'profile': {
        'level': 24,
        'expTotal': 100,
        'totalGames': 210,
        'wins': 128,
        'losses': 82,
        'seasonRating': 1612,
        'seasonGames': 40,
        'seasonWins': 25,
        'seasonLosses': 15,
        'seasonWinRate': 63,
        'mightyTotalGames': 84,
        'mightyWins': 41,
        'mightyLosses': 43,
        ...?more,
      },
      'recentMatches': [
        for (var i = 0; i < 14; i++)
          {
            'gameType': 'tichu',
            'won': i.isEven,
            'teamAScore': 1000,
            'teamBScore': 600,
            'playerA1': nickname,
            'playerA2': '백호',
            'playerB1': '주작',
            'playerB2': '현무',
            'createdAt': '2026-12-01T00:00:00Z',
          },
      ],
    };

void main() {
  late _Network network;
  late GameService game;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FirebasePlatform.instance = _Core();
    FirebaseMessagingPlatform.instance = _Messaging();
    network = _Network();
    game = GameService(network)..playerName = '지니';
  });
  tearDown(() async {
    game.dispose();
    network.dispose();
    await network.incoming.close();
  });

  Future<void> open(
    WidgetTester t,
    String nickname, {
    String? initialGame,
    Size size = const Size(390, 844),
    Map<String, dynamic>? more,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider<GameService>.value(
        value: game,
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPlayerProfileDialog(
                  context,
                  nickname,
                  game,
                  initialGame: initialGame,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pump(const Duration(seconds: 1));
    network.incoming.add(_profile(nickname, more));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  Size popup(WidgetTester t) =>
      t.getSize(find.byKey(const ValueKey('profile-popup')));

  testWidgets('탭을 바꾸거나 게임을 펼쳐도 팝업 크기가 그대로다', (t) async {
    await open(t, '청룡');
    final size = popup(t);
    expect(find.text('랭킹전 전적'), findsNothing);

    await t.tap(find.byKey(const ValueKey('profile-game-tichu')));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('1612점'), findsOneWidget);
    expect(find.text('25승 15패 · 63%'), findsOneWidget);
    expect(popup(t), size);

    await t.tap(find.text('최근 경기'));
    await t.pump(const Duration(seconds: 1));
    expect(popup(t), size);
    expect(t.takeException(), isNull);
  });

  testWidgets('게임 화면에서 열면 그 게임이 펼쳐져 있다', (t) async {
    await open(t, '청룡', initialGame: 'tichu');
    expect(find.text('랭킹전 전적'), findsOneWidget);
    expect(find.text('아직 기록이 없어요'), findsNWidgets(2));
  });

  testWidgets('차단과 신고는 ⋯ 안에, 친구 추가는 아래에 있다', (t) async {
    await open(t, '청룡');
    expect(find.text('친구 추가'), findsOneWidget);
    expect(find.text('신고'), findsNothing);
    await t.tap(find.byIcon(Icons.more_horiz_rounded));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('차단'), findsOneWidget);
    expect(find.text('신고'), findsOneWidget);
    expect(find.text('운영팀이 확인해요'), findsOneWidget);
  });

  testWidgets('내 프로필에는 ⋯ 가 없고 칭호·사진 바꾸기가 있다', (t) async {
    await open(t, '지니', more: {'profilePhotoStatus': 'active'});
    expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
    expect(find.text('친구 추가'), findsNothing);
    expect(find.text('사진 바꾸기'), findsOneWidget);
    expect(find.text('칭호 바꾸기'), findsOneWidget);
  });

  testWidgets('방 안에서는 칭호 바꾸기를 내놓지 않는다', (t) async {
    game.currentRoomId = 'r1';
    await open(t, '지니');
    expect(find.text('칭호 바꾸기'), findsNothing);
  });

  testWidgets('비공개 프로필은 제 높이만 차지한다', (t) async {
    await open(t, '청룡', more: {'isPrivate': true});
    expect(popup(t).height, lessThan(600));
    expect(t.takeException(), isNull);
  });

  for (final size in const [Size(320, 568), Size(844, 390)]) {
    testWidgets('작거나 낮은 화면에서도 넘치지 않는다: $size', (t) async {
      await open(t, '청룡', size: size, initialGame: 'tichu');
      expect(t.takeException(), isNull);
      expect(popup(t).height, lessThanOrEqualTo(size.height));
    });
  }
}
