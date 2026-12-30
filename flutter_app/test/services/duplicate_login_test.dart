import 'dart:async';

// Platform fakes isolate GameService from native Firebase in this test.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_messaging_platform_interface/firebase_messaging_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tichu_online/services/game_service.dart';
import 'package:tichu_online/services/network_service.dart';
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
  int connects = 0;

  @override
  Stream<Map<String, dynamic>> get messageStream => incoming.stream;
  @override
  void send(Map<String, dynamic> data) => sent.add(Map.of(data));
  @override
  Future<void> ensureConnected([String? url]) async => connects++;
  @override
  Future<bool> reconnect() async {
    connects++;
    return true;
  }

  @override
  void disconnect({bool intentional = true}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('다른 곳에서 로그인해 끊기면 저장된 계정으로 되돌아가지 않는다', () async {
    SharedPreferences.setMockInitialValues({
      'saved_username': 'jiny',
      'saved_password': 'secret',
    });
    FirebasePlatform.instance = _Core();
    FirebaseMessagingPlatform.instance = _Messaging();
    final network = _Network();
    final game = GameService(network);
    final session = SessionService(network, game);

    network.incoming.add({
      'type': 'kicked',
      'reason': 'duplicate_login',
      'message': 'elsewhere',
    });
    await Future<void>.delayed(Duration.zero);

    // The login screen asks this before logging in by itself, however many
    // times it is rebuilt.
    expect(session.consumeAutoRestoreSuppression(), isTrue);
    expect(session.consumeAutoRestoreSuppression(), isTrue);
    expect(await session.reconnectAndRestore(), isFalse);
    expect(await session.restoreSavedSession(), isFalse);
    expect(network.sent.where((m) => m['type'] == 'login'), isEmpty);

    // Only the person asking for it lifts the block.
    session.clearAutoRestoreSuppression();
    expect(session.consumeAutoRestoreSuppression(), isFalse);
  });
}
