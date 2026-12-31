import 'dart:async';

import 'package:flutter/foundation.dart';
// The store is faked so that logging in does not reach a native channel.
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';

import 'package:firebase_core/firebase_core.dart';
// Platform fakes isolate GameService from native Firebase in this test.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_messaging_platform_interface/firebase_messaging_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tichu_online/services/game_service.dart';
import 'package:tichu_online/services/network_service.dart';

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

class _Store extends InAppPurchasePlatform {
  @override
  Stream<List<PurchaseDetails>> get purchaseStream => const Stream.empty();
  @override
  Future<bool> isAvailable() async => false;
}

Map<String, dynamic> _letter(int id) => {
  'id': id,
  'title': 'letter $id',
  'body': 'b',
  'reward_gold': 100,
  'created_at': '2026-12-29T00:00:00Z',
};

void main() {
  late _Network network;
  late GameService game;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    InAppPurchasePlatform.instance = _Store();
    SharedPreferences.setMockInitialValues({});
    FirebasePlatform.instance = _Core();
    FirebaseMessagingPlatform.instance = _Messaging();
    network = _Network();
    game = GameService(network);
  });
  tearDown(() async {
    game.dispose();
    network.dispose();
    await network.incoming.close();
    debugDefaultTargetPlatformOverride = null;
  });

  Future<void> receive(Map<String, dynamic> message) async {
    network.incoming.add(message);
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> login(String name) =>
      receive({'type': 'login_success', 'playerId': name, 'nickname': name});

  Future<void> mail(List<int> ids) => receive({
    'type': 'mailbox_result',
    'success': true,
    'unread': ids.length,
    'mail': [for (final id in ids) _letter(id)],
  });

  Future<void> claimed(int id) => receive({
    'type': 'mail_claim_result',
    'success': true,
    'mailId': id,
    'reward': {'gold': 100},
  });

  int requests(String type) =>
      network.sent.where((m) => m['type'] == type).length;

  test('another account sees none of the previous one\'s mail', () async {
    await login('a');
    await mail([1, 2]);
    await claimed(1);
    expect(game.unreadMailCount, 1);

    await login('b');
    expect(game.mailbox, isEmpty);
    expect(game.unreadMailCount, 0);
    expect(game.takeMailRewards(), isEmpty);
    expect(game.pendingPushReward, isNull);

    await mail([3]);
    game.reset();
    expect(game.mailbox, isEmpty);
    expect(game.unreadMailCount, 0);
  });

  test('a claim in flight is not sent twice', () async {
    await login('a');
    await mail([1]);
    game.claimMail(1);
    game.claimMail(1);
    expect(requests('claim_mail'), 1);
    await claimed(1);
    game.claimMail(1);
    expect(requests('claim_mail'), 1);
  });

  test('both rewards survive answers that arrive together', () async {
    await login('a');
    await mail([1, 2]);
    await claimed(1);
    await claimed(2);
    expect(game.takeMailRewards().map((r) => r['gold']), [100, 100]);
    expect(game.takeMailRewards(), isEmpty);
  });

  test('a new connection frees what was waiting for an answer', () async {
    await login('a');
    await mail([1]);
    game.claimMail(1);
    game.claimAttendance();
    await login('a');
    expect(game.isClaimingMail(1), isFalse);
    expect(game.attendanceClaiming, isFalse);
  });

  testWidgets('a lost answer is given up on', (t) async {
    await t.runAsync(() => login('a'));
    game.claimMail(1);
    game.claimAttendance();
    await t.pump(GameService.claimTimeout - const Duration(seconds: 1));
    expect(game.isClaimingMail(1), isTrue);
    await t.pump(const Duration(seconds: 2));
    expect(game.isClaimingMail(1), isFalse);
    expect(game.attendanceClaiming, isFalse);
    debugDefaultTargetPlatformOverride = null;
  });
}
