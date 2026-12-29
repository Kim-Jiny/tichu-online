import 'dart:convert';
import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The two images the operator can replace for everyone without an app update:
/// the art behind the lobby, and the splash.
///
/// The app ships its own copies. At launch it asks the server what is current
/// and downloads only what changed; a server that cannot be reached leaves
/// whatever is already on the phone in place.
class AppAssetsService extends ChangeNotifier {
  AppAssetsService({
    http.Client? client,
    Future<Directory> Function()? directory,
  }) : _client = client ?? http.Client(),
       _directory = directory ?? getApplicationSupportDirectory;

  static final AppAssetsService instance = AppAssetsService();

  static const background = 'background';
  static const splash = 'splash';
  static const _bundledSplash = AssetImage('assets/splash.webp');

  /// The background the app ships for the time of year, by the phone's own
  /// month. Anything the operator has uploaded wins over it.
  static AssetImage bundledBackground([DateTime? now]) {
    final season = switch ((now ?? DateTime.now()).month) {
      3 || 4 || 5 => 'spring',
      6 || 7 || 8 => 'summer',
      9 || 10 || 11 => 'autumn',
      _ => 'winter',
    };
    return AssetImage('assets/backgrounds/$season.webp');
  }

  static const _maxBytes = 8 * 1024 * 1024;

  final http.Client _client;
  final Future<Directory> Function() _directory;

  /// kind -> downloaded file path (native) or absolute URL (web).
  final Map<String, String> _current = {};

  ImageProvider get backgroundImage => _image(background);
  ImageProvider get splashImage => _image(splash);

  ImageProvider _image(String kind) {
    final source = _current[kind];
    if (source == null) {
      return kind == background ? bundledBackground() : _bundledSplash;
    }
    return kIsWeb ? NetworkImage(source) : FileImage(File(source));
  }

  static String _prefsKey(String kind) => 'app_asset_$kind';

  Future<Directory> _folder() async {
    final dir = Directory('${(await _directory()).path}/app_assets');
    await dir.create(recursive: true);
    return dir;
  }

  /// Reads what an earlier launch downloaded. Quick enough to await before the
  /// first frame, which is what lets the splash use it.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final kind in [background, splash]) {
        final saved = prefs.getString(_prefsKey(kind));
        if (saved == null) continue;
        if (kIsWeb) {
          _current[kind] = saved;
        } else {
          final file = File('${(await _folder()).path}/$kind-$saved.webp');
          if (await file.exists()) _current[kind] = file.path;
        }
      }
    } catch (e) {
      debugPrint('[AppAssets] load failed: $e');
    }
  }

  /// Brings the phone up to date with the server. Never throws.
  Future<void> sync(String httpBase) async {
    try {
      final res = await _client
          .get(Uri.parse('$httpBase/app-assets/manifest'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return;
      final manifest = jsonDecode(res.body) as Map<String, dynamic>;
      for (final kind in [background, splash]) {
        // A missing key is an answer this build does not understand; only an
        // explicit null means "back to the bundled image".
        if (!manifest.containsKey(kind)) continue;
        try {
          await _apply(httpBase, kind, manifest[kind] as Map<String, dynamic>?);
        } catch (e) {
          debugPrint('[AppAssets] $kind failed: $e');
        }
      }
    } catch (e) {
      debugPrint('[AppAssets] sync failed: $e');
    }
  }

  Future<void> _apply(
    String httpBase,
    String kind,
    Map<String, dynamic>? entry,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (entry == null) {
      await prefs.remove(_prefsKey(kind));
      if (_current.remove(kind) != null) notifyListeners();
      await _deleteOthers(kind, null);
      return;
    }
    final hash = entry['hash'] as String;
    // The hash becomes part of a file name.
    if (!RegExp(r'^[0-9a-f]+$').hasMatch(hash)) return;
    final url = '$httpBase${entry['path']}';

    if (kIsWeb) {
      if (_current[kind] == url) return;
      await prefs.setString(_prefsKey(kind), url);
      _current[kind] = url;
      notifyListeners();
      return;
    }

    final folder = await _folder();
    final file = File('${folder.path}/$kind-$hash.webp');
    if (!await file.exists()) {
      final res = await _client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 30));
      final bytes = res.bodyBytes;
      if (res.statusCode != 200 || bytes.isEmpty || bytes.length > _maxBytes) {
        return;
      }
      // Written aside first so a launch killed mid-download never finds half
      // an image under the real name.
      final part = File('${file.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(file.path);
    }
    await prefs.setString(_prefsKey(kind), hash);
    if (_current[kind] != file.path) {
      _current[kind] = file.path;
      notifyListeners();
    }
    await _deleteOthers(kind, file.path);
  }

  Future<void> _deleteOthers(String kind, String? keep) async {
    if (kIsWeb) return;
    await for (final entity in (await _folder()).list()) {
      final name = entity.uri.pathSegments.last;
      if (entity is File && name.startsWith('$kind-') && entity.path != keep) {
        await entity.delete();
      }
    }
  }
}
