import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tichu_online/services/app_assets_service.dart';

void main() {
  late Directory dir;
  Map<String, dynamic> manifest = {};
  var downloads = 0;
  var serverUp = true;

  final client = MockClient((request) async {
    if (!serverUp) throw const SocketException('down');
    if (request.url.path == '/app-assets/manifest') {
      return http.Response(jsonEncode(manifest), 200);
    }
    downloads++;
    return http.Response.bytes([1, 2, 3], 200);
  });

  AppAssetsService service() =>
      AppAssetsService(client: client, directory: () async => dir);

  Map<String, dynamic> entry(String kind, String hash) => {
    'hash': hash,
    'path': '/app-assets/$kind/$hash',
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('app_assets');
    manifest = {'background': null, 'splash': null};
    downloads = 0;
    serverUp = true;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  String path(ImageProvider image) => (image as FileImage).file.path;

  test('uses the bundled art until the server has something else', () async {
    final s = service();
    await s.load();
    await s.sync('http://x');
    expect(s.backgroundImage, isA<AssetImage>());
    expect(s.splashImage, isA<AssetImage>());
    expect(downloads, 0);
  });

  test('downloads a change once and keeps it for the next launch', () async {
    manifest = {
      'background': entry('background', 'aa'),
      'splash': entry('splash', 'bb'),
    };
    final first = service();
    var notified = 0;
    first.addListener(() => notified++);
    await first.sync('http://x');
    expect(path(first.backgroundImage), endsWith('background-aa.webp'));
    expect(notified, 2);

    await first.sync('http://x');
    expect(downloads, 2);

    serverUp = false;
    final next = service();
    await next.load();
    expect(path(next.splashImage), endsWith('splash-bb.webp'));
    await next.sync('http://x');
    expect(path(next.splashImage), endsWith('splash-bb.webp'));
  });

  test(
    'replaces the old file and goes back when the operator resets',
    () async {
      manifest = {'background': entry('background', 'aa'), 'splash': null};
      final s = service();
      await s.sync('http://x');
      final old = File(path(s.backgroundImage));

      manifest = {'background': entry('background', 'cc'), 'splash': null};
      await s.sync('http://x');
      expect(old.existsSync(), isFalse);

      manifest = {'background': null, 'splash': null};
      await s.sync('http://x');
      expect(s.backgroundImage, isA<AssetImage>());
      expect(Directory('${dir.path}/app_assets').listSync(), isEmpty);
    },
  );

  test('a hash that is not a hash never becomes a file name', () async {
    manifest = {'background': entry('background', '../x'), 'splash': null};
    final s = service();
    await s.sync('http://x');
    expect(s.backgroundImage, isA<AssetImage>());
    expect(downloads, 0);
  });

  test('앱에 든 배경은 달에 따라 바뀐다', () {
    String at(int month) =>
        AppAssetsService.bundledBackground(DateTime(2027, month, 15)).assetName;
    expect(
      [for (var m = 1; m <= 12; m++) at(m).split('/').last.split('.').first],
      [
        'winter', 'winter', 'spring', 'spring', 'spring', 'summer', //
        'summer', 'summer', 'autumn', 'autumn', 'autumn', 'winter',
      ],
    );
  });

  test('운영자가 올린 배경이 계절 그림보다 우선한다', () async {
    final s = service();
    expect(s.backgroundImage, AppAssetsService.bundledBackground());
    manifest = {'background': entry('background', 'aa'), 'splash': null};
    await s.sync('http://x');
    expect(s.backgroundImage, isNot(isA<AssetImage>()));
    manifest = {'background': null, 'splash': null};
    await s.sync('http://x');
    expect(s.backgroundImage, AppAssetsService.bundledBackground());
  });
}
