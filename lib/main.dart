import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'app/app_keys.dart';
import 'app/app_root.dart';
import 'core/locale_provider.dart';
import 'firebase_options.dart';
import 'generated/app_localizations.dart';
import 'services/app_haptics.dart';
import 'services/theme_controller.dart';
import 'ui/common/app_theme.dart';

export 'app/app_keys.dart';
export 'app/app_root.dart';

const bool _isWasm = bool.fromEnvironment('dart.tool.dart2wasm');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    final imagePickerImplementation = ImagePickerPlatform.instance;
    if (imagePickerImplementation is ImagePickerAndroid) {
      imagePickerImplementation.useAndroidPhotoPicker = true;
    }
  }

  Object? initializationError;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      if (kIsWeb && !_isWasm) {
        try {
          await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
        } catch (e, st) {
          debugPrint(
            'Firebase Auth setPersistence failed; continuing with default persistence: $e\n$st',
          );
        }
      } else if (kIsWeb && _isWasm) {
        debugPrint('Skipping explicit Firebase Auth persistence for WASM.');
      }
    }
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') {
      initializationError = e;
      debugPrint('Firebase initialization failed: $e');
    }
  } catch (e, st) {
    initializationError = e;
    debugPrint('Firebase initialization failed: $e\n$st');
  }

  final initialUid = Firebase.apps.isNotEmpty
      ? FirebaseAuth.instance.currentUser?.uid
      : null;
  await ThemeController.instance.load(userId: initialUid);
  await AppHaptics.instance.load();

  await LocaleProvider.instance.load();

  runApp(MyApp(initializationError: initializationError));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.initializationError});
  final Object? initializationError;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final resolvedLightDynamic = colorSchemeFromDynamic(lightDynamic);
        final resolvedDarkDynamic = colorSchemeFromDynamic(darkDynamic);
        final controller = ThemeController.instance;
        controller.updateDynamicSchemes(
          resolvedLightDynamic,
          resolvedDarkDynamic,
        );

        return AnimatedBuilder(
          animation: Listenable.merge([controller, LocaleProvider.instance]),
          builder: (BuildContext context, Widget? child) {
            final ColorScheme lightScheme =
                (controller.currentTheme == AppThemeType.dynamic &&
                    resolvedLightDynamic != null)
                ? resolvedLightDynamic
                : controller.lightScheme;
            final ColorScheme darkScheme =
                (controller.currentTheme == AppThemeType.dynamic &&
                    resolvedDarkDynamic != null)
                ? resolvedDarkDynamic
                : controller.darkScheme;
            final locale = LocaleProvider.instance.locale;

            return MaterialApp(
              scaffoldMessengerKey: scaffoldMessengerKey,
              navigatorKey: navigatorKey,
              title: 'HouseKeepr',
              locale: locale,
              supportedLocales: LocaleProvider.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              builder: (context, child) {
                final isDark = Theme.of(context).brightness == Brightness.dark;
                final overlayStyle = SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: isDark
                      ? Brightness.light
                      : Brightness.dark,
                  statusBarBrightness: isDark
                      ? Brightness.dark
                      : Brightness.light,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarDividerColor: Colors.transparent,
                  systemNavigationBarIconBrightness: isDark
                      ? Brightness.light
                      : Brightness.dark,
                  systemNavigationBarContrastEnforced: false,
                );
                return AnnotatedRegion<SystemUiOverlayStyle>(
                  value: overlayStyle,
                  child: child ?? const SizedBox.shrink(),
                );
              },
              theme: ThemeData(
                colorScheme: lightScheme,
                useMaterial3: true,
                pageTransitionsTheme: const PageTransitionsTheme(
                  builders: <TargetPlatform, PageTransitionsBuilder>{
                    TargetPlatform.android:
                        PredictiveBackPageTransitionsBuilder(),
                  },
                ),
                extensions: [
                  AppSemanticColors.harmonized(
                    lightScheme.primary,
                    Brightness.light,
                  ),
                ],
              ),
              darkTheme: ThemeData(
                colorScheme: darkScheme,
                useMaterial3: true,
                pageTransitionsTheme: const PageTransitionsTheme(
                  builders: <TargetPlatform, PageTransitionsBuilder>{
                    TargetPlatform.android:
                        PredictiveBackPageTransitionsBuilder(),
                  },
                ),
                extensions: [
                  AppSemanticColors.harmonized(
                    darkScheme.primary,
                    Brightness.dark,
                  ),
                ],
              ),
              themeMode: controller.themeMode,
              home: AppRoot(initializationError: widget.initializationError),
            );
          },
        );
      },
    );
  }
}
