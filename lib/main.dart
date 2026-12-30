import 'dart:async';
import 'dart:io';

import 'package:lexstream/core/commons/platform_info.dart';
import 'package:lexstream/core/app/values.dart';
import 'package:app_links/app_links.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
// import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:lexstream/core/stubs/window_manager_export.dart';

import 'package:lexstream/core/anime/providers/animeonsen.dart';
import 'package:lexstream/core/app/logging.dart';
import 'package:lexstream/core/app/runtimeDatas.dart';
import 'package:lexstream/core/app/version.dart';
import 'package:lexstream/core/data/onboarding.dart';
import 'package:lexstream/core/data/preferences.dart';
import 'package:lexstream/core/data/settings.dart';
import 'package:lexstream/core/data/theme.dart';
import 'package:lexstream/core/app/notification.dart';
import 'package:lexstream/ui/models/providers/appProvider.dart';
import 'package:lexstream/ui/models/providers/mainNavProvider.dart';
import 'package:lexstream/ui/models/snackBar.dart';
import 'package:lexstream/core/anime/providers/sourceManager.dart';
import 'package:lexstream/ui/models/widgets/appWrapper.dart';
import 'package:lexstream/ui/pages/info.dart';
import 'package:lexstream/ui/pages/mainNav.dart';
import 'package:lexstream/ui/pages/onboarding.dart';
import 'package:lexstream/ui/theme/cobaltBlue.dart';
import 'package:lexstream/ui/theme/themes.dart';
import 'package:lexstream/ui/theme/types.dart';
import 'package:lexstream/core/stubs/fvp_export.dart' as fvp;

class _HttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..userAgent = AppValues.defaultClientUserAgent;
  }
}

void main(List<String> args) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();

    // Show a themed fallback instead of an opaque grey box if a widget ever throws in release mode.
    ErrorWidget.builder = (FlutterErrorDetails details) {
      debugPrint('[UI ERROR] ${details.exceptionAsString()}');
      return Material(
        color: const Color(0xff0B1120),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Something went wrong rendering this view.\n${details.exceptionAsString()}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xffF1F5F9), fontSize: 14),
            ),
          ),
        ),
      );
    };

    // Bound decoded image memory to prevent OOM on mobile web and low-RAM devices.
    PaintingBinding.instance.imageCache.maximumSize = kIsWeb ? 120 : 200;
    PaintingBinding.instance.imageCache.maximumSizeBytes = kIsWeb ? (50 << 20) : (100 << 20);

    // Initialise app version instance
    AppVersion.init();

    await Hive.initFlutter(
      !kIsWeb && !PlatformInfo.isAndroid ? "lexstream" : null,
    );

    await loadAndAssignSettings();

    if (!kIsWeb && !PlatformInfo.isAndroid) {
      fvp.registerWith(options: {'fastSeek': true});
    }

    if (PlatformInfo.isWindows || PlatformInfo.isLinux) {
      await windowManager.ensureInitialized();
      await windowManager.setTitleBarStyle(
        TitleBarStyle.hidden,
        windowButtonVisibility: false,
      );

      // No frameless for now!
      // if (currentUserSettings?.useFramelessWindow ?? true) await windowManager.setAsFrameless();

      await windowManager.setResizable(true);
    }

    AnimeOnsen().checkAndUpdateToken().catchError((Object _) {});

    if (!kIsWeb) {
      NotificationService().init();
    }

    await SourceManager.instance.loadProviders();

    if (!kIsWeb) {
      HttpOverrides.global = _HttpOverrides();
    }

    runApp(
      ChangeNotifierProvider(
        create: (context) => AppProvider(),
        child: const LexStream(),
      ),
    );
  } catch (err) {
    // These are critical errors, so we force log them
    Logs.app.log(err.toString(), addToBuffer: true);
    Logs.app.log("state: Crashed", addToBuffer: true);
    await Logs.writeAllLogs();

    print("[CRASH] logged the error to logs folder");
    rethrow;
  }
}

Future<void> loadAndAssignSettings() async {
  await Settings().getSettings().then(
    (settings) => {
      currentUserSettings = settings,
      Logs.app.log("[STARTUP] Loaded user settings"),
    },
  );

  await UserPreferences.getUserPreferences().then((pref) {
    userPreferences = pref;
    Logs.app.log("[STARTUP] Loaded user preferences");
  });

  await OnboardingStore.getProfile();

  //load and apply theme
  await getTheme().then((themeId) {
    // ignore the themeid limit checks for debug mode
    if ((themeId > availableThemes.length && !kDebugMode) || themeId < 1) {
      Logs.app.log(
        "[STARTUP] Failed to apply theme with ID $themeId, Applying default theme",
      );
      showToast("Failed to apply theme. Using default theme");
      setTheme(01);
      themeId = 01;
    }

    final darkMode = currentUserSettings!.darkMode!;

    ThemeItem? theme = availableThemes
        .where((theme) => theme.id == themeId)
        .toList()
        .firstOrNull;

    if (theme == null) {
      // Set default theme incase of any corruptions/issues n stuff
      theme = CobaltBlue();
      Logs.app.log(
        "[STARTUP] Failed to apply theme with ID $themeId, Applying default theme",
      );
    }

    if (darkMode) {
      appTheme = theme.theme;
      appTheme.backgroundColor =
          (currentUserSettings!.amoledBackground ?? false)
          ? Colors.black
          : theme.theme.backgroundColor;
    } else {
      appTheme = LexStreamTheme(
        accentColor: theme.lightVariant.accentColor,
        textMainColor: theme.lightVariant.textMainColor,
        textSubColor: theme.lightVariant.textSubColor,
        backgroundColor: theme.lightVariant.backgroundColor,
        backgroundSubColor: theme.lightVariant.backgroundSubColor,
        modalSheetBackgroundColor: theme.lightVariant.modalSheetBackgroundColor,
        onAccent: theme.lightVariant.onAccent,
      );
    }

    Logs.app.log("[STARTUP] Loaded theme of ID $themeId (${theme.name})");
  });
}

class LexStream extends StatefulWidget {
  const LexStream({super.key});

  static final GlobalKey<ScaffoldMessengerState> snackbarKey =
      GlobalKey<ScaffoldMessengerState>();

  static final navigatorKey = GlobalKey<NavigatorState>();

  static final routeObserver = RouteObserver<ModalRoute<void>>();

  @override
  State<LexStream> createState() => _LexStreamState();
}

class _LexStreamState extends State<LexStream> {
  StreamSubscription<Uri>? _sub;
  late AppLinks _appLinks;

  @override
  void initState() {
    if (!kIsWeb) {
      listenDeepLinkCall();

      AwesomeNotifications().setListeners(
        onActionReceivedMethod: NotificationController.onActionReceivedMethod,
        onNotificationCreatedMethod:
            NotificationController.onNotificationCreatedMethod,
        onNotificationDisplayedMethod:
            NotificationController.onNotificationDisplayedMethod,
        onDismissActionReceivedMethod:
            NotificationController.onDismissActionReceivedMethod,
      );

      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
        overlays: [SystemUiOverlay.top],
      );
      SystemChrome.setSystemUIOverlayStyle(
        SystemUiOverlayStyle(
          statusBarColor: Colors.black.withValues(alpha: 0.002),
          systemNavigationBarColor: Colors.black.withValues(alpha: 0.002),
        ),
      );
    }

    // if (currentUserSettings?.enableDiscordPresence ?? false)
    // FlutterDiscordRPC.instance.connect(autoRetry: true, retryDelay: Duration(seconds: 10));

    super.initState();
  }

  @override
  void dispose() {
    _sub?.cancel();

    // if (currentUserSettings?.enableDiscordPresence ?? false) {
    //   FlutterDiscordRPC.instance.clearActivity();
    //   FlutterDiscordRPC.instance.disconnect();
    //   FlutterDiscordRPC.instance.dispose();
    // }
    super.dispose();
  }

  void listenDeepLinkCall() {
    _appLinks = AppLinks();
    _sub = _appLinks.uriLinkStream.listen((uri) {
      if (uri.scheme == "astrm") {
        Logs.app.log("Invoked DeepLink uri: ${uri.toString()}");
        String host = uri.host;
        switch (host) {
          case "info":
            {
              final id = int.tryParse(uri.queryParameters['id'] ?? "nothing");
              if (id != null) {
                LexStream.navigatorKey.currentState?.push(
                      MaterialPageRoute(
                        builder: (context) =>
                            AppWrapper(firstPage: Info(id: id)),
                      ),
                    ) ??
                    print("Nah");
                break;
              }
            }
          default:
            floatingSnackBar("BAD-DEEPLINK: Host $host not recognized!");
        }
      }
    });
  }

  // This widget is the root of *my* application.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion(
      value: SystemUiOverlayStyle(
        statusBarIconBrightness: (currentUserSettings?.darkMode ?? true)
            ? Brightness.light
            : Brightness.dark,
        statusBarColor: Colors.black.withValues(alpha: 0.002),
        systemNavigationBarColor: Colors.black.withValues(alpha: 0.002),
      ),
      child: DynamicColorBuilder(
        builder: (lightScheme, darkScheme) {
          late LexStreamTheme scheme;

          //just checks for dark mode and sets the appTheme variable with suitable theme
          if (currentUserSettings?.darkMode ?? true) {
            scheme = LexStreamTheme(
              accentColor: darkScheme?.primary ?? appTheme.accentColor,
              backgroundColor: (currentUserSettings?.amoledBackground ?? false)
                  ? Colors.black
                  : darkScheme?.surface ?? appTheme.backgroundColor,
              backgroundSubColor:
                  darkScheme?.secondaryContainer ?? appTheme.backgroundSubColor,
              textMainColor: darkScheme?.onSurface ?? appTheme.textMainColor,
              textSubColor:
                  darkScheme?.onSurfaceVariant ?? appTheme.textSubColor,
              modalSheetBackgroundColor:
                  darkScheme?.surface ?? appTheme.modalSheetBackgroundColor,
              onAccent: darkScheme?.onPrimary ?? appTheme.onAccent,
            );
          } else {
            scheme = LexStreamTheme(
              accentColor: lightScheme?.primary ?? appTheme.accentColor,
              backgroundColor: lightScheme?.surface ?? appTheme.accentColor,
              backgroundSubColor:
                  lightScheme?.secondaryContainer ??
                  appTheme.backgroundSubColor,
              textMainColor: lightScheme?.onSurface ?? appTheme.textMainColor,
              textSubColor:
                  lightScheme?.onSurfaceVariant ?? appTheme.textSubColor,
              modalSheetBackgroundColor:
                  lightScheme?.surface ?? appTheme.modalSheetBackgroundColor,
              onAccent: lightScheme?.onPrimary ?? appTheme.onAccent,
            );
          }

          if (currentUserSettings?.materialTheme ?? false) {
            appTheme = scheme;
            // print("[THEME] Applying Material You Theme");
          } else {
            // lmao we can make it follow material theme XD
            // final t = ThemeData.from(
            //   colorScheme: ColorScheme.fromSeed(
            //       seedColor: appTheme.accentColor,
            //       brightness: (currentUserSettings?.darkMode ?? true) ? Brightness.dark : Brightness.light),
            // ).colorScheme;
            // appTheme = LexStreamTheme(
            //   accentColor: t.primary,
            //   backgroundColor: t.surface,
            //   backgroundSubColor: t.secondaryContainer,
            //   textMainColor: t.onSurface,
            //   textSubColor: t.outline,
            //   modalSheetBackgroundColor: t.surface,
            //   onAccent: t.onPrimary,
            // );
          }

          final themeProvider = Provider.of<AppProvider>(context);

          return MaterialApp(
            title: 'LexStream',
            navigatorKey: LexStream.navigatorKey,
            scaffoldMessengerKey: LexStream.snackbarKey,
            navigatorObservers: [LexStream.routeObserver],
            theme: ThemeData(
              useMaterial3: true,
              brightness: themeProvider.isDark
                  ? Brightness.dark
                  : Brightness.light,
              textTheme: Theme.of(context).textTheme.apply(
                bodyColor: appTheme.textMainColor,
                fontFamily: "NotoSans",
              ),
              scaffoldBackgroundColor: appTheme.backgroundColor,
              bottomSheetTheme: BottomSheetThemeData(
                backgroundColor: appTheme.modalSheetBackgroundColor,
              ),
              colorScheme: ColorScheme.fromSeed(
                brightness: themeProvider.isDark
                    ? Brightness.dark
                    : Brightness.light,
                seedColor: (currentUserSettings?.materialTheme ?? false)
                    ? scheme.accentColor
                    : appTheme.accentColor,
              ),
              iconTheme: IconThemeData(color: appTheme.textMainColor),
            ),
            home: !(currentOnboardingProfile?.completed ?? false)
                ? const OnboardingPage()
                : ChangeNotifierProvider(
                    create: (context) => MainNavProvider(),
                    child: (PlatformInfo.isWindows || PlatformInfo.isLinux)
                        ? AppWrapper(firstPage: MainNavigator())
                        : MainNavigator(),
                  ),
            debugShowCheckedModeBanner: false,
          );
        },
      ),
    );
  }
}
