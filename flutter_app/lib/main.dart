import 'dart:ui' show PointerDeviceKind;
import 'dart:math' as math;
import 'theme/type_scale.dart';
import 'dart:async';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io' show Platform;
import 'app_navigation.dart';
import 'firebase_options.dart';
import 'config/social_config.dart';
import 'l10n/app_localizations.dart';
import 'l10n/korean_josa.dart';
import 'services/app_assets_service.dart';
import 'services/network_service.dart';
import 'services/game_service.dart';
import 'services/invite_link_service.dart';
import 'theme/cartoon.dart';
import 'screens/force_update_screen.dart';
import 'utils/desktop_web.dart';
import 'widgets/web_game_stage.dart';
import 'widgets/mission_toast.dart';
import 'widgets/draggable_chat_panel.dart';
import 'services/session_service.dart';
import 'services/locale_service.dart';
import 'screens/game_screen.dart';
import 'screens/login_screen.dart';
import 'screens/lobby_screen.dart';
import 'widgets/marketing_push.dart';
import 'screens/spectator_screen.dart';
import 'screens/sk_game_screen.dart';
import 'screens/ll_game_screen.dart';
import 'screens/mighty_game_screen.dart';
import 'screens/maintenance_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Force the semantics tree on for the browser.
  //
  // Without it Flutter web keeps text editing in a hidden element it attaches
  // lazily, and a mobile browser will only raise its keyboard when a real input
  // takes focus inside the tap that asked for it. Miss that window and the
  // field looks focused-but-dead: no caret, no keyboard. Semantics makes the
  // inputs real and present, which is also what a screen reader needs.
  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }

  // Everything the first frame needs, started together.
  //
  // These used to await one after another, and on the web that queue was the
  // whole startup: the font download did not even begin until Firebase had
  // finished, and nothing — including the WebSocket, which only opens after
  // runApp — could start until the last of them returned. Measured cold on
  // production that was several seconds of blank page before "연결 중" even
  // appeared. None of them depend on each other, so none of them should wait.
  await Future.wait<void>([
    // Fonts block the first frame on purpose (see _loadFonts): without them
    // the first paint flashes another face (and on the web has no Korean).
    // Bounded, so a slow CDN cannot hold the app hostage.
    _loadFonts(),
    _initFirebase(),
    InviteLinkService.instance.initialize(),
    // Chat panel geometry, read before the first frame: loading it when the
    // panel opens means one frame at the default size and a visible snap to
    // the saved one.
    DraggableChatPanel.preloadGeometry(),
    // Images an earlier launch downloaded, so the splash can use them.
    AppAssetsService.instance.load(),
  ]);

  if (kIsWeb) _warmEmojiFont();

  if (!kIsWeb) {
    // Firebase Analytics: enabled by default once the package is wired up.
    // Calling this explicitly makes the intent visible and protects against
    // builds where collection was previously disabled.
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(true);
  }

  // Kakao issues a different key per platform and rejects the wrong one, so
  // the browser needs the JavaScript key where the app uses the native one.
  if (SocialConfig.kakaoEnabled) {
    kakao.KakaoSdk.init(
      nativeAppKey: kIsWeb ? null : SocialConfig.kakaoNativeKey,
      javaScriptAppKey: kIsWeb ? SocialConfig.kakaoJavaScriptKey : null,
    );
  }

  if (!kIsWeb) {
    MobileAds.instance.updateRequestConfiguration(
      RequestConfiguration(testDeviceIds: ['45b45cb9d1be2ccb4c01a54eea9a0a64']),
    );
    await MobileAds.instance.initialize();
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
    await FirebaseMessaging.instance.setAutoInitEnabled(true);

    // iOS shows the foreground banner itself (AppDelegate's willPresent).
    // Android has no such auto-display — FCM only hits the system tray while
    // backgrounded/killed, so a foreground message has to be shown by hand.
    if (Platform.isAndroid) await _initAndroidForegroundNotifications();
    // onMessageOpenedApp/getInitialMessage never fire for a tap on that
    // native banner while the app was already foreground — AppDelegate
    // catches the tap itself and reports it over this channel instead.
    if (Platform.isIOS) _initIOSPushTapChannel();

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint(
        'Foreground push: ${message.notification?.title} - ${message.notification?.body}',
      );
      final notification = message.notification;
      if (Platform.isAndroid && notification != null) {
        _localNotifications.show(
          notification.hashCode,
          notification.title,
          notification.body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              _androidChannel.id,
              _androidChannel.name,
              channelDescription: _androidChannel.description,
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          payload: jsonEncode(message.data),
        );
      }
    });

    _startCampaignTapListeners();
  }

  runApp(const TichuApp());
}

/// Campaign ids from tapped notifications, waiting to be claimed.
///
/// A notifier, not a plain set, and that is the whole point. A tap can arrive
/// at two very different moments: before runApp on a cold start (earlier than
/// any widget, so it has to be a global), or while the app is sitting in the
/// background with everything already built. In the second case nothing else
/// changes — the socket is still up, no state moves — so a passive collection
/// would sit there unread and the reward would silently never be claimed.
/// Listeners are woken either way.
final ValueNotifier<List<int>> pendingCampaignTaps = ValueNotifier(const []);

/// Taps on notifications that pay nothing, waiting to be reported.
///
/// Same shape and same reason as [pendingCampaignTaps] — the tap can land
/// before there is a socket to tell — but the payload is only a statistic, so
/// nothing is shown to the player and a report that never lands costs nothing.
/// Each entry is (kind, id): the three push sources number their rows
/// independently, so the id alone would be ambiguous.
final ValueNotifier<List<({String kind, int id})>> pendingPushOpens =
    ValueNotifier(const []);

final FlutterLocalNotificationsPlugin _localNotifications =
    FlutterLocalNotificationsPlugin();

const AndroidNotificationChannel _androidChannel = AndroidNotificationChannel(
  'high_importance_channel',
  '중요 알림',
  description: '게임 초대, 우편, 공지 등 즉시 확인이 필요한 알림',
  importance: Importance.high,
);

/// Android-only: create the channel FCM foreground pushes are shown through,
/// and route a tap on one of them the same way a background tap is routed
/// (a locally-shown notification never reaches onMessageOpenedApp).
Future<void> _initAndroidForegroundNotifications() async {
  await _localNotifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(_androidChannel);
  await _localNotifications.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
    onDidReceiveNotificationResponse: (response) {
      final payload = response.payload;
      if (payload == null) return;
      try {
        recordPushTap(jsonDecode(payload) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('Local notification payload decode failed: $e');
      }
    },
  );
}

const MethodChannel _iosPushTapChannel = MethodChannel(
  'com.jiny.tichuOnline/push_tap',
);

/// iOS-only: AppDelegate owns the notification-tap delegate and reports a tap
/// here directly, since Firebase's own onMessageOpenedApp never fires for one
/// that lands while the app was already foreground.
void _initIOSPushTapChannel() {
  _iosPushTapChannel.setMethodCallHandler((call) async {
    if (call.method != 'tap') return;
    final args = call.arguments;
    if (args is Map) recordPushTap(Map<String, dynamic>.from(args));
  });
}

void _rememberCampaignTap(RemoteMessage message) => recordPushTap(message.data);

/// Route a tapped notification's data payload to the right queue.
///
/// Split from the Firebase callback so the routing rule can be tested with a
/// plain map: which queue a tap lands in decides whether it pays a reward or
/// merely counts, and getting it backwards is invisible until someone reports
/// that their gold never arrived.
void recordPushTap(Map<String, dynamic> data) {
  final type = data['type'];
  // A campaign tap is the one that pays out; it goes down the claim path,
  // which records the open as part of paying.
  if (type == 'campaign') {
    final id = int.tryParse('${data['campaignId']}');
    if (id == null || pendingCampaignTaps.value.contains(id)) return;
    pendingCampaignTaps.value = [...pendingCampaignTaps.value, id];
    return;
  }
  // Everything else: an admin broadcast, a letter's notification, or a
  // one-to-one message. Report that it was opened and stop there.
  //
  // 우편 알림도 여기로 온다 — 발송 기록이 단체 발송과 같은 표에 남으므로
  // 집계도 같은 갈래다. 이걸 빼두면 우편과 함께 나간 푸시만 열람 수가
  // 영영 0 이다.
  if (type != 'broadcast' && type != 'log' && type != 'mail') return;
  final id = int.tryParse('${data['pushId']}');
  if (id == null) return;
  final entry = (kind: type == 'log' ? 'log' : 'broadcast', id: id);
  if (pendingPushOpens.value.contains(entry)) return;
  pendingPushOpens.value = [...pendingPushOpens.value, entry];
}

/// Tapping a campaign notification is what pays out, so the tap has to be
/// caught in both of the states Firebase reports it in. They are different
/// callbacks and neither covers the other: getInitialMessage is the launch
/// that started the process, onMessageOpenedApp is a tap while the app was
/// already in the background.
///
/// Deliberately not awaited by main(): on iOS this plugin call can be slow or
/// stall while Firebase/APNs state settles. Waiting before runApp means Flutter
/// never paints its first frame, so iOS keeps showing the previous app snapshot
/// and it looks like the app is frozen on the last screen.
///
/// No deadline on it either. Not awaiting is what keeps the first frame free —
/// a timeout would add nothing there (it cannot cancel the plugin call, only
/// stop listening to it) and would throw away a real tap: the launch that is
/// slowest to answer is exactly the one that started from a notification. The
/// id it carries is only queued here and sent once a logged-in socket exists,
/// which takes longer than this call ever will, so a late answer still pays
/// out and a discarded one never can.
void _startCampaignTapListeners() {
  FirebaseMessaging.onMessageOpenedApp.listen(_rememberCampaignTap);
  FirebaseMessaging.instance
      .getInitialMessage()
      .then((initial) {
        if (initial != null) _rememberCampaignTap(initial);
      })
      .catchError((Object error) {
        debugPrint('Initial campaign message unavailable: $error');
      });
}

/// Firebase backs Google and Apple sign-in on every platform, web included —
/// the browser gets an OAuth popup instead of a native sheet, but the ID token
/// that comes out is the same one the server already verifies.
///
/// On web it only starts when the web app's keys were passed at build time;
/// without them currentPlatform would hand Firebase an empty apiKey and the
/// failure would surface later, as a dead button rather than a clear cause.
/// SocialConfig gates the UI on exactly the same condition.
///
/// Never throws: bad or stale web keys must not cost the whole app. Sign-in
/// with Google/Apple fails from there, but id/password still works — and a
/// throw in main() is a white page with nothing on screen to explain it.
Future<void> _initFirebase() async {
  if (kIsWeb && !DefaultFirebaseOptions.hasWebConfig) return;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase init failed: $e');
  }
}

/// Registers Pretendard, the only font the app uses.
///
/// Both platforms load the same face but from different files. The web build
/// fetches the woff2 files in web/fonts relative to the document (so a build
/// mounted at /play/ resolves them there). Native reads the TTFs, which are
/// declared as plain assets rather than under `fonts:` so that the web never
/// downloads them as well.
Future<void> _loadFonts() async {
  try {
    final loader = FontLoader(Cartoon.font);
    for (final weight in ['Regular', 'Bold']) {
      loader.addFont(
        kIsWeb
            ? http
                  .readBytes(Uri.base.resolve('fonts/Pretendard-$weight.woff2'))
                  .then((bytes) => ByteData.view(bytes.buffer))
            : rootBundle.load('assets/fonts/Pretendard-$weight.ttf'),
      );
    }
    // Bounded: the first frame waits on this so there is no flash of fallback
    // text, but a stalled download must not hold the app hostage. Losing the
    // race just means the engine falls back to what it did before.
    await loader.load().timeout(const Duration(seconds: 3));
  } catch (_) {
    // Non-fatal by design — see above.
  }
}

/// Pulls the emoji/symbol fallback fonts down while the login screen is up.
///
/// CanvasKit ships no emoji glyphs. The first time one is painted it goes to
/// fonts.gstatic.com — Noto Color Emoji (~153KB, ~300ms) and Noto Sans Symbols
/// (~68KB, ~260ms) — so whichever screen shows an emoji first draws its labels
/// before its icons. That looked like slow image loading in the create-room
/// sheet, and would look the same on any other screen that uses one.
///
/// Laying out a paragraph is enough: font fallback is resolved during layout,
/// so the fetch starts without anything being drawn. Not awaited — this is a
/// warm-up, and the app must not wait on Google's CDN to boot.
void _warmEmojiFont() {
  try {
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: TypeScale.body))
      // Exactly the characters the app uses that Pretendard does not carry,
      // found by diffing every ARB string and Korean literal against the
      // bundled font's cmap. Hangul itself is fully covered (11,172/11,172) —
      // what falls through is emoji plus, surprisingly, three of the four card
      // suits: Pretendard has ♥ but not ♠, ♣ or ♦, and those appear in the
      // rules text, which is why opening 게임 설명 fetched Noto Sans KR.
      // Keep this in sync when new symbols enter the UI.
      ..addText('♠♣♦♥👑🏆🎯❤️⚓✅★🃏🃑🐋🐙💰🎉');
    builder.build().layout(const ui.ParagraphConstraints(width: 400));
  } catch (_) {
    // Best-effort only; the fonts still load on demand as they did before.
  }
}

ThemeData _buildTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFFF28C26),
    brightness: Brightness.light,
  );
  // The same popups, buttons and fields as every screen, so a dialog opened
  // from outside a screen's own theme looks no different.
  return cartoonTheme(
    ThemeData(
      colorScheme: colorScheme,
      useMaterial3: true,
      fontFamily: Cartoon.font,
    ),
  );
}

class TichuApp extends StatelessWidget {
  const TichuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            final localeService = LocaleService();
            localeService.loadSaved();
            return localeService;
          },
        ),
        ChangeNotifierProvider<AppAssetsService>.value(
          value: AppAssetsService.instance,
        ),
        ChangeNotifierProvider(create: (_) => NetworkService()),
        ChangeNotifierProxyProvider<NetworkService, GameService>(
          create: (context) => GameService(context.read<NetworkService>()),
          update: (context, network, previous) =>
              previous ?? GameService(network),
        ),
        ChangeNotifierProvider(
          create: (context) => SessionService(
            context.read<NetworkService>(),
            context.read<GameService>(),
          ),
        ),
      ],
      child: Consumer<LocaleService>(
        // 팔레트가 바뀌면 MaterialApp 을 다시 만든다. ThemeData 안에는
        // 색이 값으로 박혀서(다이얼로그 배경·아이콘 색), 한 번 만들고
        // 두면 어두운 테마를 켰을 때 팝업만 밝은 채로 남는다.
        //
        // GameService 로 다시 그리면 게임 상태가 바뀔 때마다 앱 전체가
        // 다시 그려진다. 팔레트만 보는 신호를 쓴다.
        builder: (context, localeService, _) => ValueListenableBuilder<int>(
          valueListenable: Cartoon.paletteRevision,
          builder: (context, _, _) => MaterialApp(
            navigatorKey: appNavigatorKey,
            title: 'Tichu Online',
            debugShowCheckedModeBanner: false,
            // A mouse has no flick: without this a sideways list cannot be
            // moved with one.
            scrollBehavior: isDesktopWeb
                ? const MaterialScrollBehavior().copyWith(
                    dragDevices: PointerDeviceKind.values.toSet(),
                  )
                : null,
            // The Korean delegate goes first so it wins for L10n: it settles
            // 이(가)/을(를) by the nickname's final consonant.
            localizationsDelegates: const [
              L10nJosaDelegate(),
              ...L10n.localizationsDelegates,
            ],
            supportedLocales: L10n.supportedLocales,
            locale: localeService.userSelectedLocale,
            localeResolutionCallback: (deviceLocale, supportedLocales) {
              if (deviceLocale != null) {
                for (final supported in supportedLocales) {
                  if (supported.languageCode == deviceLocale.languageCode) {
                    return supported;
                  }
                }
              }
              return const Locale('en');
            },
            builder: (context, child) {
              final media = MediaQuery.of(context);
              final platform = Theme.of(context).platform;
              final currentScale = media.textScaler.scale(1.0);
              // Game boards and fixed bars stop being readable past 1.3, so
              // larger system settings are held there on every platform.
              final adjustedScale = platform == TargetPlatform.android
                  ? (currentScale * 0.97).clamp(0.9, 1.3)
                  : math.min(currentScale, 1.3);
              final scaled = MediaQuery(
                data: media.copyWith(
                  textScaler: TextScaler.linear(adjustedScale),
                ),
                child: child ?? const SizedBox.shrink(),
              );
              final sized = _isDesktopWeb
                  ? _WebMinHeight(child: scaled)
                  : scaled;
              // 미션을 깨면 어느 화면에서든 알림이 내려온다.
              final host = MissionToastHost(child: sized);
              // 상태바 글자·아이콘. 지금까지 아무 설정도 하지 않아
              // 기본값(어두운 아이콘)을 썼는데, 어두운 테마에서는 그게
              // 안 보인다.
              //
              // 이름이 헷갈린다: Brightness.dark 는 '아이콘을 어둡게' 가
              // 아니라 '바탕이 밝으니 어두운 아이콘' 이라는 뜻이다. 그래서
              // 밝은 한 벌에 dark, 어두운 한 벌에 light 가 맞다.
              final darkPalette = Cartoon.palette.dark;
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: darkPalette
                      ? Brightness.light
                      : Brightness.dark,
                  statusBarBrightness: darkPalette
                      ? Brightness.dark
                      : Brightness.light,
                  systemNavigationBarColor: Cartoon.skyBottom,
                  systemNavigationBarIconBrightness: darkPalette
                      ? Brightness.light
                      : Brightness.dark,
                ),
                child: host,
              );
            },
            // 앱 전체 기본을 카툰으로: 화면마다 따로 씌우지 않은 다이얼로그·시트·
            // 버튼·입력칸도 같은 모양이 된다.
            // 팔레트가 바뀌면 다시 계산해야 한다. ThemeData 안에는 색이
            // 값으로 박히므로(다이얼로그 배경 등), 한 번 만들고 두면
            // 어두운 테마를 켰을 때 팝업만 밝은 채로 남는다.
            theme: cartoonTheme(_buildTheme()).copyWith(
              pageTransitionsTheme: isDesktopWeb ? desktopPageTransitions : null,
            ),
            home: const _OrientationGate(child: _EntryScreen()),
          ),
        ),
      ),
    );
  }
}

/// A browser on a desktop, as opposed to a phone browser.
///
/// Mobile web is a phone: it should keep behaving like the app, resizing with
/// the viewport. Only a resizable desktop window can be dragged short enough to
/// squeeze the board, so only it gets a floor.
bool get _isDesktopWeb =>
    kIsWeb &&
    defaultTargetPlatform != TargetPlatform.iOS &&
    defaultTargetPlatform != TargetPlatform.android;

/// Stops a short desktop window from crushing the board.
///
/// The portrait layout reserves `220 * _s` under the table for the hand, so as
/// the window gets shorter the hand keeps its share and the trick area is what
/// disappears behind it. Below the floor the app is laid out at the floor
/// height anyway and the whole thing is scaled down to fit — everything stays
/// on screen and in proportion, which beats cropping the middle of the table.
class _WebMinHeight extends StatelessWidget {
  const _WebMinHeight({required this.child});

  /// Enough for the top bar, a full trick area and the hand at scale 1.0.
  static const double _minHeight = 720;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Measure the window, not what is left of it above the keyboard. An IME
    // opening must not decide whether the floor applies — that would swap the
    // layout out from under a focused field, which loses the focus and drops
    // the keyboard straight back down.
    final height = media.size.height + media.viewInsets.bottom;

    // The scale is 1.0 when there is nothing to fix, but the wrapper stays in
    // the tree either way: adding or removing these widgets around a live
    // screen would rebuild it and, again, cost the focus.
    final scale = (height <= 0 || height >= _minHeight)
        ? 1.0
        : height / _minHeight;
    // Width is divided by the same factor so that, once scaled, the content
    // still spans exactly the window: (width / scale) * scale == width.
    final logical = scale == 1.0
        ? media.size
        : Size(media.size.width / scale, media.size.height / scale);

    return ClipRect(
      child: Transform.scale(
        scale: scale,
        alignment: Alignment.topLeft,
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: 0,
          maxWidth: double.infinity,
          minHeight: 0,
          maxHeight: double.infinity,
          child: SizedBox(
            width: logical.width,
            height: logical.height,
            child: MediaQuery(
              data: media.copyWith(size: logical),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _OrientationGate extends StatefulWidget {
  const _OrientationGate({required this.child});

  final Widget child;

  @override
  State<_OrientationGate> createState() => _OrientationGateState();
}

class _OrientationGateState extends State<_OrientationGate>
    with WidgetsBindingObserver {
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncOrientationPolicy();
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _syncOrientationPolicy();
      }
    });
  }

  Future<void> _syncOrientationPolicy() async {
    // Portrait everywhere. Tablets used to be allowed to rotate
    // (shortestSide >= 600), which meant a second board layout to keep working
    // — and it was the one nobody tested: on a wide viewport it stretched until
    // it clipped and its header disappeared. One layout, exercised by everyone.
    if (_locked) return;
    _locked = true;
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _AppFlowScreen extends StatelessWidget {
  const _AppFlowScreen();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionService>();
    final game = context.watch<GameService>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      InviteLinkService.instance.processPendingInvite(session, game);
    });

    Widget child;
    if (session.isRestoring && !game.isLoggedIn) {
      child = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (!game.isLoggedIn) {
      child = game.isInKnownMaintenanceWindow
          ? const MaintenanceScreen()
          : const LoginScreen();
    } else if (game.isUnderMaintenance) {
      // Server broadcast maintenance while logged in — kick to maintenance screen
      WidgetsBinding.instance.addPostFrameCallback((_) {
        session.resetToLoginState(suppressAutoRestore: true);
      });
      child = const MaintenanceScreen();
    } else {
      switch (game.currentDestination) {
        case AppDestination.game:
          child = const WebGameStage(child: GameScreen());
          break;
        case AppDestination.skGame:
          child = const WebGameStage(child: SKGameScreen());
          break;
        case AppDestination.llGame:
          child = const WebGameStage(child: LLGameScreen());
          break;
        case AppDestination.mightyGame:
          child = const WebGameStage(child: MightyGameScreen());
          break;
        case AppDestination.spectator:
          child = const WebGameStage(child: SpectatorScreen());
          break;
        case AppDestination.lobby:
        case AppDestination.waitingRoom:
          // The gate sits here rather than inside LobbyScreen so neither the
          // consent popup nor a reward can land on top of a game in progress.
          // Both wait for the player to be back at the lobby, which is also
          // where they can act on them.
          child = const MarketingPushGate(child: LobbyScreen());
          break;
      }
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: KeyedSubtree(
        key: ValueKey(
          '${game.isLoggedIn}-${(!game.isLoggedIn && game.isInKnownMaintenanceWindow) || game.isUnderMaintenance ? 'maintenance' : _flowKeyForDestination(game.currentDestination)}',
        ),
        child: child,
      ),
    );
  }

  String _flowKeyForDestination(AppDestination destination) {
    switch (destination) {
      case AppDestination.lobby:
      case AppDestination.waitingRoom:
        return 'lobby';
      case AppDestination.game:
        return 'game';
      case AppDestination.skGame:
        return 'skGame';
      case AppDestination.llGame:
        return 'llGame';
      case AppDestination.mightyGame:
        return 'mightyGame';
      case AppDestination.spectator:
        return 'spectator';
    }
  }
}

class _EntryScreen extends StatefulWidget {
  const _EntryScreen();

  @override
  State<_EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends State<_EntryScreen> {
  /// The splash covers the app's cold start — plugin registration, Firebase,
  /// the Kakao and AdMob SDKs. Web has none of that (main() skips the whole
  /// stack) and the browser has already spent that time downloading the bundle,
  /// so holding a full-screen image for another 1.8s is pure delay.
  bool _showSplash = !kIsWeb;
  bool _checking = true;
  bool _eulaAccepted = false;
  bool _agreed = false;
  bool _loading = false;
  String? _eulaText;
  Timer? _eulaTimeout;
  GameService? _gameService;
  bool _eulaListenerAttached = false;
  bool _forceUpdate = false;
  bool _forceUpdateListenerAttached = false;

  /// Taken once: a splash downloaded during this launch is for the next one.
  final ImageProvider _splashImage = AppAssetsService.instance.splashImage;

  @override
  void initState() {
    super.initState();
    unawaited(
      AppAssetsService.instance.sync(context.read<NetworkService>().httpBase),
    );
    if (!kIsWeb) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      Future.delayed(const Duration(milliseconds: 1800), () {
        if (mounted) {
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
          setState(() => _showSplash = false);
        }
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestATT();
    });
    _checkEula();
  }

  Future<void> _requestATT() async {
    // Neither ATT nor FCM exists in a browser.
    if (kIsWeb) return;
    final status = await AppTrackingTransparency.trackingAuthorizationStatus;
    debugPrint('[ATT] current status: $status');
    if (status == TrackingStatus.notDetermined) {
      final result =
          await AppTrackingTransparency.requestTrackingAuthorization();
      debugPrint('[ATT] request result: $result');
    }
    // Request push permission AFTER ATT to avoid overlapping iOS system dialogs
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint(
      '[FCM] Notification permission: ${settings.authorizationStatus}',
    );
  }

  Future<void> _checkEula() async {
    // The EULA gate exists for the app stores. On the web there is no store
    // review to satisfy and no install step to gate, so opening the page
    // shouldn't cost a full-screen contract first — the terms and privacy
    // pages the server already serves (/terms, /privacy) cover it.
    if (kIsWeb) {
      setState(() {
        _eulaAccepted = true;
        _checking = false;
      });
      _startForceUpdateCheck();
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final accepted = prefs.getBool('eula_accepted') ?? false;
    if (accepted) {
      setState(() {
        _eulaAccepted = true;
        _checking = false;
      });
      _startForceUpdateCheck();
      return;
    }
    // Need to show EULA — connect and fetch
    setState(() {
      _checking = false;
      _loading = true;
    });
    _fetchEula();
  }

  void _fetchEula() {
    final network = context.read<NetworkService>();
    _gameService ??= context.read<GameService>();
    final game = _gameService!;
    // Pass the effective UI locale so the pre-login EULA/privacy fetch
    // matches the device language (ws.locale isn't set yet at this point).
    final locale = context.read<LocaleService>().effectiveLocale.languageCode;

    _attachEulaListener();

    // A server that never answers must not leave the spinner up forever. The
    // listener stays attached, so a late reply still fills the text in.
    _eulaTimeout?.cancel();
    _eulaTimeout = Timer(const Duration(seconds: 10), () {
      if (mounted && _loading) setState(() => _loading = false);
    });

    if (network.isConnected) {
      game.requestAppConfig(locale: locale);
    } else {
      network
          .connect()
          .then((_) {
            if (mounted) game.requestAppConfig(locale: locale);
          })
          .catchError((e) {
            _detachEulaListener();
            if (mounted) {
              setState(() {
                _loading = false;
                _eulaText = null;
              });
            }
          });
    }
  }

  void _retryEula() {
    _detachEulaListener();
    setState(() => _loading = true);
    _fetchEula();
  }

  void _onEulaReceived() {
    final game = _gameService;
    if (game == null) return;
    if (game.eulaContent != null) {
      _detachEulaListener();
      if (mounted) {
        setState(() {
          _eulaText = game.eulaContent;
          _loading = false;
        });
      }
    }
  }

  Future<void> _acceptEula() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('eula_accepted', true);
    if (!mounted) return;
    setState(() {
      _eulaAccepted = true;
    });
    _startForceUpdateCheck();
  }

  void _startForceUpdateCheck() {
    _gameService ??= context.read<GameService>();
    final game = _gameService!;
    // If minVersion already available (from EULA fetch), check immediately
    if (game.minVersion != null && game.minVersion!.isNotEmpty) {
      _checkForceUpdate(game.minVersion!);
    } else {
      _attachForceUpdateListener();
      // If EULA was already accepted, we need to fetch app_config ourselves
      final network = context.read<NetworkService>();
      final locale = context.read<LocaleService>().effectiveLocale.languageCode;
      if (network.isConnected) {
        game.requestAppConfig(locale: locale);
      } else {
        network
            .connect()
            .then((_) {
              if (mounted) game.requestAppConfig(locale: locale);
            })
            .catchError((_) {});
      }
    }
  }

  @override
  void dispose() {
    _eulaTimeout?.cancel();
    _detachEulaListener();
    _detachForceUpdateListener();
    super.dispose();
  }

  void _attachEulaListener() {
    if (_eulaListenerAttached) return;
    _gameService?.addListener(_onEulaReceived);
    _eulaListenerAttached = true;
  }

  void _detachEulaListener() {
    if (!_eulaListenerAttached) return;
    _gameService?.removeListener(_onEulaReceived);
    _eulaListenerAttached = false;
  }

  void _attachForceUpdateListener() {
    if (_forceUpdateListenerAttached) return;
    _gameService?.addListener(_onForceUpdateCheck);
    _forceUpdateListenerAttached = true;
  }

  void _detachForceUpdateListener() {
    if (!_forceUpdateListenerAttached) return;
    _gameService?.removeListener(_onForceUpdateCheck);
    _forceUpdateListenerAttached = false;
  }

  void _onForceUpdateCheck() {
    final game = _gameService;
    if (game == null || game.minVersion == null || game.minVersion!.isEmpty) {
      return;
    }
    _detachForceUpdateListener();
    _checkForceUpdate(game.minVersion!);
  }

  Future<void> _checkForceUpdate(String minVersion) async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (_compareVersions(info.version, minVersion) < 0) {
        if (mounted) {
          setState(() {
            _forceUpdate = true;
          });
        }
      }
    } catch (_) {}
  }

  /// Returns negative if a < b, 0 if equal, positive if a > b
  int _compareVersions(String a, String b) {
    final partsA = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final partsB = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final len = partsA.length > partsB.length ? partsA.length : partsB.length;
    for (int i = 0; i < len; i++) {
      final va = i < partsA.length ? partsA[i] : 0;
      final vb = i < partsB.length ? partsB[i] : 0;
      if (va != vb) return va - vb;
    }
    return 0;
  }

  /// Re-navigates the current tab to itself, which re-fetches the entry point
  /// instead of replaying the app already in memory.
  ///
  /// Done through url_launcher (already a dependency) rather than a browser
  /// API, so main.dart needs no conditional import to keep compiling for
  /// mobile. `_self` is what makes it replace this tab instead of opening a
  /// new one. index.html and flutter_bootstrap.js are served no-store, so the
  /// browser has to revalidate them and lands on the newest build.
  Future<void> _reloadWebPage() async {
    await launchUrl(Uri.base, webOnlyWindowName: '_self');
  }

  Future<void> _openStore() async {
    final uri = Uri.parse(
      (!kIsWeb && Platform.isIOS)
          ? 'https://apps.apple.com/app/tichu-online/id6759035151'
          : 'https://play.google.com/store/apps/details?id=com.jiny.tichuOnline',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      // fallback: try without mode
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash && isWideWeb(context)) {
      // The art is a portrait poster: whole in the middle, not cropped to a
      // strip by a wide window.
      return Scaffold(
        backgroundColor: const Color(0xFF2B1D3B),
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: _splashImage,
              fit: BoxFit.cover,
              color: const Color(0xB32B1D3B),
              colorBlendMode: BlendMode.srcATop,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
            Center(
              child: Image(
                image: _splashImage,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    Image.asset('assets/splash.webp', fit: BoxFit.contain),
              ),
            ),
          ],
        ),
      );
    }

    if (_showSplash) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(
          child: Image(
            image: _splashImage,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                Image.asset('assets/splash.webp', fit: BoxFit.cover),
          ),
        ),
      );
    }

    if (_checking) {
      return const Scaffold(
        backgroundColor: Color(0xFF2B1D3B),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFFFD86B)),
        ),
      );
    }

    if (_eulaAccepted && _forceUpdate) {
      return ForceUpdateScreen(
        isWeb: kIsWeb,
        // A store link is useless in a browser — it used to send web users to
        // Google Play regardless of platform.
        onPressed: kIsWeb ? _reloadWebPage : _openStore,
      );
    }

    if (_eulaAccepted) {
      return const _AppFlowScreen();
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                children: [
                  const SizedBox(height: 24),
                  // App logo
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/icon.webp',
                      width: 80,
                      height: 80,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Tichu Online',
                    style: TextStyle(
                      fontSize: TypeScale.headline,
                      fontWeight: FontWeight.bold,
                      color: Cartoon.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    L10n.of(context).appEulaSubtitle,
                    style: const TextStyle(
                      fontSize: TypeScale.body,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // EULA text area
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : _eulaText == null
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    L10n.of(context).appEulaLoadFailed,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: TypeScale.body,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton(
                                    onPressed: _retryEula,
                                    child: Text(L10n.of(context).noticeRetry),
                                  ),
                                ],
                              ),
                            )
                          : SingleChildScrollView(
                              child: Text(
                                _eulaText!,
                                style: const TextStyle(
                                  fontSize: TypeScale.body,
                                  height: 1.6,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Checkbox
                  GestureDetector(
                    onTap: _eulaText == null
                        ? null
                        : () => setState(() => _agreed = !_agreed),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _agreed,
                            onChanged: _eulaText == null
                                ? null
                                : (v) => setState(() => _agreed = v ?? false),
                            activeColor: const Color(0xFFF28C26),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          L10n.of(context).appEulaAgree,
                          style: TextStyle(
                            fontSize: TypeScale.bodyLarge,
                            color: Cartoon.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Start button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _agreed && _eulaText != null
                          ? _acceptEula
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF28C26),
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.grey.shade300,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        L10n.of(context).appEulaStart,
                        style: const TextStyle(
                          fontSize: TypeScale.bodyLarge,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
