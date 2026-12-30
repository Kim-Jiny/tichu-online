import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Which launcher icon the app wears. The work is native (MainActivity.kt,
/// AppDelegate.swift): iOS switches on the spot, Android remembers the choice
/// and switches once the app goes to the background, because doing it in front
/// of the user can close the app.
class AppIconService {
  const AppIconService();

  static const icons = [
    'default',
    'gold',
    'orange',
    'swift',
    'lucky',
    'crest',
    'hand',
    'four',
    'club',
  ];
  static const _channel = MethodChannel('com.jiny.tichuOnline/app_icon');

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static String preview(String icon) => 'assets/app_icons/$icon.webp';

  /// Null when the platform does not answer, as on an old build of the shell.
  Future<String?> current() async {
    try {
      return await _channel.invokeMethod<String>('get');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> select(String icon) async {
    try {
      return await _channel.invokeMethod<bool>('set', icon) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
