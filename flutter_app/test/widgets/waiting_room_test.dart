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
import 'package:tichu_online/screens/lobby_screen.dart';
import 'package:tichu_online/services/app_assets_service.dart';
import 'package:tichu_online/services/locale_service.dart';
import 'package:tichu_online/services/session_service.dart';
import 'package:tichu_online/widgets/waiting_room.dart';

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

Map<String, dynamic> _human(
  String id,
  String name, {
  bool host = false,
  bool ready = false,
}) => {
  'id': id,
  'name': name,
  'isHost': host,
  'isReady': ready,
  'connected': true,
  'level': 12,
};

Map<String, dynamic> _bot(int n) => {
  'id': 'bot_$n',
  'name': '봇 $n',
  'connected': true,
  'botSpeed': 'normal',
};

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

  Future<void> open(WidgetTester t, {Size size = const Size(390, 844)}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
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
          home: LobbyScreen(),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> room(
    WidgetTester t,
    List<Map<String, dynamic>?> players, {
    String type = 'tichu',
    bool random = false,
    bool ranked = false,
    List<int> blocked = const [],
  }) async {
    network.incoming.add({'type': 'room_joined', 'roomId': 'r1'});
    network.incoming.add({
      'type': 'room_state',
      'room': {
        'name': '즐겁게 한판',
        'gameType': type,
        'players': players,
        'maxPlayers': players.length,
        'blockedSlots': blocked,
        'randomSeating': random,
        'isRanked': ranked,
      },
    });
    await settle(t);
  }

  List<Map<String, dynamic>> sent(String type) =>
      network.sent.where((m) => m['type'] == type).toList();

  Finder seat(int i) => find.byKey(ValueKey('waiting-seat-$i'));

  /// The service leaves request timers behind; they are run out at the end.
  void roomTest(String name, Future<void> Function(WidgetTester t) body) {
    testWidgets(name, (t) async {
      await body(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  }

  roomTest('방장: 빈 자리를 누르면 초대·봇·이동을 고른다', (t) async {
    await open(t);
    await room(t, [
      _human('me', '지니', host: true),
      _human('b', '주작'),
      null,
      null,
    ]);
    expect(find.text('지니 (나)'), findsOneWidget);
    expect(find.text('파트너 자리'), findsOneWidget);
    expect(find.text('우리 팀'), findsOneWidget);
    expect(find.text('봇으로 채우기'), findsOneWidget);
    // 내 자리는 아래, 파트너 자리는 맞은편.
    expect(t.getCenter(seat(0)).dy, greaterThan(t.getCenter(seat(2)).dy));

    await t.tap(find.text('파트너 자리'));
    await settle(t);
    expect(find.text('파트너 자리에 누구를 앉힐까요'), findsOneWidget);
    expect(find.text('자리 잠그기'), findsNothing); // 티츄는 못 잠근다
    await t.tap(find.text('빠름'));
    await settle(t);
    expect(sent('add_bot').single['targetSlot'], 2);
    expect(sent('add_bot').single['speed'], 'fast');
  });

  roomTest('방장: 사람을 누르면 내보내기가 나온다', (t) async {
    await open(t);
    await room(t, [
      _human('me', '지니', host: true),
      _human('b', '주작'),
      null,
      null,
    ]);
    await t.tap(find.text('주작'));
    await settle(t);
    expect(find.text('프로필 보기'), findsOneWidget);
    await t.tap(find.text('강퇴'));
    await settle(t);
    expect(sent('kick_player'), isEmpty); // 사람은 한 번 더 묻는다
    await t.tap(find.text('강퇴').last);
    await settle(t);
    expect(sent('kick_player').single['playerId'], 'b');
  });

  roomTest('열어 둔 창은 그 자리가 바뀌면 닫힌다', (t) async {
    await open(t);
    await room(t, [_human('me', '지니', host: true), null, null, null]);
    await t.tap(find.text('파트너 자리'));
    await settle(t);
    expect(find.text('친구 초대'), findsWidgets);
    expect(find.text('봇 넣기'), findsOneWidget);
    await room(t, [
      _human('me', '지니', host: true),
      null,
      _human('c', '백호'),
      null,
    ]);
    expect(find.text('봇 넣기'), findsNothing);
  });

  roomTest('방장 버튼: 전원 준비 전에는 시작할 수 없다', (t) async {
    await open(t);
    await room(t, [
      _human('me', '지니', host: true),
      _human('b', '주작', ready: true),
      _human('c', '백호'),
      _bot(1),
    ]);
    expect(find.text('준비를 기다리는 중 2/3'), findsOneWidget);
    expect(find.text('게임 시작'), findsNothing);

    await room(t, [
      _human('me', '지니', host: true),
      _human('b', '주작', ready: true),
      _human('c', '백호', ready: true),
      _bot(1),
    ]);
    await t.tap(find.text('게임 시작'));
    expect(sent('start_game'), hasLength(1));
  });

  roomTest('참가자: 준비하기 하나와 빈 자리의 초대·이동', (t) async {
    await open(t);
    await room(t, [
      _human('a', '백호', host: true),
      _human('me', '지니'),
      null,
      null,
    ]);
    expect(find.text('봇으로 채우기'), findsNothing);
    expect(find.byIcon(Icons.settings), findsNothing);
    await t.tap(find.text('준비하기'));
    expect(sent('toggle_ready'), hasLength(1));

    await t.tap(find.text('빈 자리').first);
    await settle(t);
    expect(find.text('봇 넣기'), findsNothing);
    await t.tap(find.text('이 자리로 옮기기'));
    await settle(t);
    expect(sent('change_team'), hasLength(1));
  });

  roomTest('랜덤팀은 팀과 파트너를 미리 말하지 않는다', (t) async {
    await open(t);
    await room(t, [
      _human('me', '지니', host: true),
      _human('b', '주작'),
      null,
      null,
    ], random: true);
    expect(find.text('파트너 자리'), findsNothing);
    expect(find.text('우리 팀'), findsNothing);
    expect(find.text('파트너는 시작할 때 정해져요'), findsOneWidget);
  });

  roomTest('자리가 많아도 겹치지 않고, 작은 화면에도 들어간다', (t) async {
    for (final size in const [Size(390, 844), Size(360, 640)]) {
      for (final count in [4, 6, 10]) {
        await open(t, size: size);
        await room(
          t,
          [
            _human('me', '지니', host: true),
            for (var i = 1; i < count - 2; i++) _human('p$i', '사람이름$i'),
            null,
            null,
          ],
          type: 'skull_king',
          blocked: [count - 1],
        );
        final plates = [for (var i = 0; i < count; i++) t.getRect(seat(i))];
        final faces = [
          for (final r in plates)
            Rect.fromCircle(
              center: Offset(r.center.dx, r.top + r.width * 0.2),
              radius: r.width * 0.2,
            ),
        ];
        for (var i = 0; i < count; i++) {
          for (var j = i + 1; j < count; j++) {
            expect(
              faces[i].overlaps(faces[j]),
              isFalse,
              reason: '$size $count: $i/$j',
            );
          }
          expect(plates[i].left, greaterThanOrEqualTo(-1));
          expect(plates[i].right, lessThanOrEqualTo(size.width + 1));
        }
        expect(t.takeException(), isNull, reason: '$size $count');
      }
    }
  });

  roomTest('채팅은 두 줄만 보이고 누르면 펼쳐진다', (t) async {
    await open(t);
    await room(t, [_human('me', '지니', host: true), null, null, null]);
    game.chatMessages.addAll([
      {'sender': '주작', 'message': '첫째'},
      {'sender': '주작', 'message': '둘째'},
      {'sender': '지니', 'message': '셋째'},
    ]);
    await room(t, [_human('me', '지니', host: true), null, null, null]);
    expect(find.textContaining('첫째', findRichText: true), findsNothing);
    expect(find.textContaining('둘째', findRichText: true), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await t.tap(find.byType(WaitingChatStrip));
    await settle(t);
    expect(find.textContaining('첫째', findRichText: true), findsOneWidget);
    expect(find.text('3'), findsNothing);
  });

  roomTest('관전자는 빈 자리를 눌러 앉고, 아래 버튼이 없다', (t) async {
    await open(t);
    network.incoming.add({'type': 'spectate_joined', 'roomId': 'r1'});
    await t.pump();
    network.incoming.add({
      'type': 'room_state',
      'room': {
        'name': '즐겁게 한판',
        'gameType': 'tichu',
        'players': [_human('a', '백호', host: true), null, null, null],
        'maxPlayers': 4,
      },
    });
    await settle(t);
    expect(find.byType(WaitingButton), findsNothing);
    await t.tap(find.text('착석').first);
    expect(sent('switch_to_player'), hasLength(1));
  });

  roomTest('방장은 자리를 잠그고 다시 푼다', (t) async {
    await open(t);
    final players = [_human('me', '지니', host: true), null, null, null];
    await room(t, players, type: 'skull_king');
    await t.tap(find.text('빈 자리').first);
    await settle(t);
    // 스컬킹은 자리를 고르지 않는다.
    expect(find.text('이 자리로 옮기기'), findsNothing);
    await t.tap(find.text('자리 잠그기'));
    await settle(t);
    expect(sent('block_slot'), hasLength(1));

    await room(t, players, type: 'skull_king', blocked: [2]);
    await t.tap(find.text('잠김'));
    expect(sent('unblock_slot').single['slotIndex'], 2);
  });
}
