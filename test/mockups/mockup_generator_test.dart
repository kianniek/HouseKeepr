// Headless mockup screenshot generator for HouseKeepr.
//
// Renders every core user-facing screen with neutral fixture data at
// Google Pixel 11 Pro dimensions (1280 x 2856 @ 3.0 DPR) in both light and
// dark mode, writing PNGs to:
//   screenshots/v<version>/light/<screen>.png
//   screenshots/v<version>/dark/<screen>.png
//
// Excluded by design: loading screens, login screen, settings screens,
// native camera/WebView screens, and OpenGym (health_keepr).
//
// Run via:
//   powershell -ExecutionPolicy Bypass -File scripts/generate_mockups.ps1
// Or directly:
//   flutter test test/mockups/mockup_generator_test.dart

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/core/locale_provider.dart';
import 'package:housekeepr/cubits/shopping_cubit.dart';
import 'package:housekeepr/cubits/task_cubit.dart';
import 'package:housekeepr/cubits/user_cubit.dart';
import 'package:housekeepr/generated/app_localizations.dart';
import 'package:housekeepr/home_screen.dart';
import 'package:housekeepr/models/task.dart';
import 'package:housekeepr/ui/common/app_theme.dart';
import 'package:housekeepr/ui/features/dashboard/dashboard_page.dart';
import 'package:housekeepr/ui/features/dashboard/widgets/stable_loading_card.dart';
import 'package:housekeepr/ui/features/households/pages/household_create_page.dart';
import 'package:housekeepr/ui/features/households/pages/join_household_page.dart';
import 'package:housekeepr/ui/features/profile/pages/profile_page.dart';
import 'package:housekeepr/ui/features/shopping/pages/recently_deleted_page.dart';
import 'package:housekeepr/ui/features/shopping/pages/smart_shopping_list_page.dart';
import 'package:housekeepr/ui/features/tasks/pages/tasks_page.dart';
import 'package:housekeepr/ui/features/tools/pages/medication_reminders_page.dart';
import 'package:housekeepr/ui/features/tools/pages/tools_library_page.dart';
import 'package:housekeepr/ui/features/tools/widgets/coffee_picker_page.dart';
import 'package:housekeepr/ui/features/tools/widgets/tool_personal_budget_page.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mockup_fixtures.dart';

/// Google Pixel 11 Pro display specifications.
const double _pixel11ProWidthPx = 1280;
const double _pixel11ProHeightPx = 2856;
const double _pixel11ProDpr = 3.0;

const String _versionOverride = String.fromEnvironment('MOCKUP_VERSION');
const bool _includeBuildNumber = bool.fromEnvironment('INCLUDE_BUILD_NUMBER');

String _resolveAppVersion() {
  if (_versionOverride.isNotEmpty) return _versionOverride;
  final pubspec = File('pubspec.yaml');
  if (!pubspec.existsSync()) return '0.0.0';
  final lines = pubspec.readAsLinesSync();
  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.startsWith('version:')) {
      final raw = trimmed.substring('version:'.length).trim();
      if (_includeBuildNumber) return raw;
      return raw.split('+').first;
    }
  }
  return '0.0.0';
}

Future<void> _loadRealFonts() async {
  // Locate Flutter SDK material fonts directory so icons and text render
  // crisply instead of Ahem test rectangles.
  final candidates = <String>[
    if (Platform.environment['FLUTTER_ROOT'] != null)
      Platform.environment['FLUTTER_ROOT']!,
    r'C:\src\flutter',
    r'C:\flutter',
    '${Platform.environment['USERPROFILE'] ?? ''}\\flutter',
    '${Platform.environment['LOCALAPPDATA'] ?? ''}\\flutter',
  ];

  // Try to infer FLUTTER_ROOT from the running Dart executable path
  // (<flutter>/bin/cache/dart-sdk/bin/dart.exe).
  final execFile = File(Platform.resolvedExecutable);
  final binDir = execFile.parent.parent.parent.parent;
  candidates.insert(0, binDir.path);

  String? materialFontsDir;
  for (final root in candidates) {
    if (root.isEmpty) continue;
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (dir.existsSync()) {
      materialFontsDir = dir.path;
      break;
    }
  }

  if (materialFontsDir != null) {
    await _loadFontFile('MaterialIcons', [
      '$materialFontsDir/MaterialIcons-Regular.otf',
    ]);
    await _loadFontFile('Roboto', [
      '$materialFontsDir/Roboto-Regular.ttf',
      '$materialFontsDir/Roboto-Medium.ttf',
      '$materialFontsDir/Roboto-Bold.ttf',
    ]);
  } else if (Platform.isWindows) {
    await _loadFontFile('Roboto', [
      r'C:\Windows\Fonts\segoeui.ttf',
      r'C:\Windows\Fonts\segoeuib.ttf',
    ]);
  }
  if (Platform.isWindows) {
    await _loadFontFile('Segoe UI Emoji', [r'C:\Windows\Fonts\seguiemj.ttf']);
    await _loadFontFile('monospace', [
      r'C:\Windows\Fonts\consola.ttf',
      r'C:\Windows\Fonts\consolab.ttf',
    ]);
  }
}

Future<void> _loadFontFile(String family, List<String> paths) async {
  final loader = FontLoader(family);
  var loadedAny = false;
  for (final path in paths) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
    loadedAny = true;
  }
  if (loadedAny) {
    await loader.load();
  }
}

ThemeData _buildTheme(Brightness brightness) {
  final palette = AppThemePalette.forType(AppThemeType.orange);
  final scheme = brightness == Brightness.dark
      ? palette.darkScheme()
      : palette.lightScheme();
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: 'Roboto',
    fontFamilyFallback: const ['Segoe UI Emoji'],
    extensions: [AppSemanticColors.harmonized(scheme.primary, brightness)],
  );
}

/// Renders the app's floating bottom navigation shell around the 4 main tabs
/// so mockups mirror the real Pixel 11 Pro experience.
class _MockupTabShell extends StatelessWidget {
  final HomeTab activeTab;
  final Widget child;

  const _MockupTabShell({required this.activeTab, required this.child});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mediaData = MediaQuery.of(context);
    const floatingNavTotalHeight = 88.0;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          MediaQuery(
            data: mediaData.copyWith(
              viewPadding:
                  mediaData.viewPadding +
                  const EdgeInsets.only(bottom: floatingNavTotalHeight),
              padding:
                  mediaData.padding +
                  const EdgeInsets.only(bottom: floatingNavTotalHeight),
            ),
            child: child,
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Container(
              height: 64,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: HomeTab.values.map((tab) {
                  final selected = tab == activeTab;
                  final color = selected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant;
                  return Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          selected ? tab.activeIcon : tab.icon,
                          color: color,
                          size: 24,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tab.label,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: color,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScreenSpec {
  final String name;
  final Widget Function(
    TaskCubit taskCubit,
    ShoppingCubit shoppingCubit,
    SharedPreferences prefs,
    dynamic medRepo,
  )
  builder;
  final HomeTab? tab;
  final Duration extraSettle;

  const _ScreenSpec({
    required this.name,
    required this.builder,
    this.tab,
    this.extraSettle = const Duration(milliseconds: 250),
  });
}

Future<void> _captureToFile(
  WidgetTester tester,
  GlobalKey boundaryKey,
  File outputFile,
) async {
  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) {
      throw StateError('Missing RenderRepaintBoundary for ${outputFile.path}');
    }
    final image = await boundary.toImage(pixelRatio: _pixel11ProDpr);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) {
      throw StateError('Failed to encode PNG bytes for ${outputFile.path}');
    }
    await outputFile.parent.create(recursive: true);
    await outputFile.writeAsBytes(byteData.buffer.asUint8List());
  });
}

const double _maxFullLogicalHeight = 6000;

double _detectVerticalOverflow(WidgetTester tester) {
  double maxOverflow = 0;
  for (final element in find.byType(Scrollable).evaluate()) {
    final state = (element as StatefulElement).state;
    if (state is! ScrollableState) continue;
    final dir = state.widget.axisDirection;
    if (dir != AxisDirection.down && dir != AxisDirection.up) continue;
    if (!state.position.hasContentDimensions) continue;
    final extent = state.position.maxScrollExtent;
    if (extent > maxOverflow) {
      maxOverflow = extent;
    }
  }
  return maxOverflow;
}

Future<void> _pumpAsyncFrames(WidgetTester tester, Duration extraSettle) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(extraSettle);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final appVersion = _resolveAppVersion();
  final outputRoot = Directory('screenshots/v$appVersion');

  setUpAll(() async {
    registerFallbackValue(<Task>[]);
    HttpOverrides.global = MockupHttpOverrides();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/google_sign_in'),
          (call) async {
            if (call.method == 'init') return null;
            if (call.method == 'signInSilently' || call.method == 'signIn') {
              return <String, dynamic>{
                'displayName': MockupFixtures.userName,
                'email': MockupFixtures.userEmail,
                'id': MockupFixtures.userId,
                'photoUrl': null,
                'idToken': 'fake-id-token',
              };
            }
            if (call.method == 'getTokens') {
              return <String, dynamic>{
                'accessToken': 'fake-access-token',
                'idToken': 'fake-id-token',
              };
            }
            if (call.method == 'isSignedIn') return true;
            if (call.method == 'requestScopes') return true;
            return null;
          },
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (_) async =>
              const StandardMessageCodec().encodeMessage(<Object?>[null]),
        );
    await _loadRealFonts();
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  final screens = <_ScreenSpec>[
    _ScreenSpec(
      name: '01_dashboard',
      tab: HomeTab.dashboard,
      extraSettle: const Duration(milliseconds: 600),
      builder: (_, _, prefs, _) => DashboardPage(
        currentUser: MockupFixtures.createMockUser(),
        householdId: MockupFixtures.householdId,
        preferences: prefs,
      ),
    ),
    _ScreenSpec(
      name: '02_tasks',
      tab: HomeTab.tasks,
      builder: (_, _, _, _) =>
          TasksPage(currentUser: MockupFixtures.createMockUser()),
    ),
    _ScreenSpec(
      name: '03_shopping_list',
      tab: HomeTab.shopping,
      builder: (_, _, _, _) => const SmartShoppingListPage(),
    ),
    _ScreenSpec(
      name: '04_recently_deleted',
      builder: (_, _, _, _) => const RecentlyDeletedPage(),
    ),
    _ScreenSpec(
      name: '05_tools_library',
      tab: HomeTab.tools,
      builder: (_, _, _, _) => const ToolsLibraryPage(),
    ),
    _ScreenSpec(
      name: '06_medication_reminders',
      extraSettle: const Duration(milliseconds: 400),
      builder: (_, _, _, medRepo) =>
          MedicationRemindersPage(repository: medRepo),
    ),
    _ScreenSpec(
      name: '07_coffee_picker',
      builder: (_, _, _, _) => const CoffeePickerPage(recipeId: 'latte'),
    ),
    _ScreenSpec(
      name: '08_personal_budget',
      extraSettle: const Duration(milliseconds: 400),
      builder: (_, _, _, _) => const PersonalBudgetPage(),
    ),
    _ScreenSpec(
      name: '09_profile',
      builder: (_, _, _, _) => ProfilePage(
        user: MockupFixtures.createMockUser(),
        apis: createFakeProfileApis(),
      ),
    ),
    _ScreenSpec(
      name: '10_household_create',
      builder: (_, _, _, _) => HouseholdCreatePage(
        user: MockupFixtures.createMockUser(),
        onCreated: (_) {},
      ),
    ),
    _ScreenSpec(
      name: '11_household_join',
      builder: (_, _, _, _) => JoinHouseholdPage(
        user: MockupFixtures.createMockUser(),
        onJoined: (_) {},
      ),
    ),
  ];

  for (final brightness in [Brightness.light, Brightness.dark]) {
    final modeName = brightness == Brightness.dark ? 'dark' : 'light';

    group('Pixel 11 Pro mockups ($modeName) - v$appVersion', () {
      for (final screen in screens) {
        testWidgets(screen.name, (tester) async {
          HttpOverrides.global = MockupHttpOverrides();
          SharedPreferences.setMockInitialValues(
            MockupFixtures.sharedPrefsValues(),
          );
          StableLoadingCard.clearMemoryCache();

          final prefs = await SharedPreferences.getInstance();
          final medRepo = await MockupFixtures.seedMedicationRepository();
          final taskRepo = createMockTaskRepository(MockupFixtures.tasks());
          final settingsRepo = createMockSettingsRepository();
          final taskCubit = TaskCubit(taskRepo, settings: settingsRepo);
          await taskCubit.initializationFuture;

          final groceryRepo = FakeGroceryRepository(
            MockupFixtures.groceryItems(),
          );
          final shoppingCubit = ShoppingCubit(groceryRepo);
          final userCubit = UserCubit(MockupFixtures.createMockUser());

          // Configure exact Pixel 11 Pro viewport.
          tester.view.physicalSize = const Size(
            _pixel11ProWidthPx,
            _pixel11ProHeightPx,
          );
          tester.view.devicePixelRatio = _pixel11ProDpr;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final boundaryKey = GlobalKey();
          final content = screen.builder(
            taskCubit,
            shoppingCubit,
            prefs,
            medRepo,
          );
          final framed = screen.tab != null
              ? _MockupTabShell(activeTab: screen.tab!, child: content)
              : content;

          await tester.pumpWidget(
            RepaintBoundary(
              key: boundaryKey,
              child: MultiBlocProvider(
                providers: [
                  BlocProvider<TaskCubit>.value(value: taskCubit),
                  BlocProvider<ShoppingCubit>.value(value: shoppingCubit),
                  BlocProvider<UserCubit>.value(value: userCubit),
                ],
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  locale: const Locale('en'),
                  supportedLocales: LocaleProvider.supportedLocales,
                  localizationsDelegates: const [
                    AppLocalizations.delegate,
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  theme: _buildTheme(brightness),
                  home: framed,
                ),
              ),
            ),
          );

          // Let async loaders (WeatherCard HTTP mock, SharedPreferences,
          // MedicationReminders, PersonalBudget) finish rendering without
          // hanging on continuous progress/shimmer animations.
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 80));
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(screen.extraSettle);
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 80));
          }

          final outFile = File(
            '${outputRoot.path}/$modeName/${screen.name}.png',
          );
          await _captureToFile(tester, boundaryKey, outFile);

          // If the page is vertically scrollable, also capture a full-length
          // screenshot by expanding the viewport height beyond the phone limit
          // so every lazy/scrolled item renders in one clean PNG.
          final overflow = _detectVerticalOverflow(tester);
          if (overflow > 1.0) {
            final baseLogicalHeight = _pixel11ProHeightPx / _pixel11ProDpr;
            final navPad = screen.tab != null ? 88.0 : 0.0;
            final fullLogicalHeight = (baseLogicalHeight + overflow - navPad)
                .clamp(baseLogicalHeight, _maxFullLogicalHeight);
            tester.view.physicalSize = Size(
              _pixel11ProWidthPx,
              (fullLogicalHeight * _pixel11ProDpr).ceilToDouble(),
            );
            await tester.pumpWidget(
              RepaintBoundary(
                key: boundaryKey,
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider<TaskCubit>.value(value: taskCubit),
                    BlocProvider<ShoppingCubit>.value(value: shoppingCubit),
                    BlocProvider<UserCubit>.value(value: userCubit),
                  ],
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    locale: const Locale('en'),
                    supportedLocales: LocaleProvider.supportedLocales,
                    localizationsDelegates: const [
                      AppLocalizations.delegate,
                      GlobalMaterialLocalizations.delegate,
                      GlobalWidgetsLocalizations.delegate,
                      GlobalCupertinoLocalizations.delegate,
                    ],
                    theme: _buildTheme(brightness),
                    home: content,
                  ),
                ),
              ),
            );
            await _pumpAsyncFrames(tester, screen.extraSettle);
            final fullOutFile = File(
              '${outputRoot.path}/$modeName/${screen.name}_full.png',
            );
            await _captureToFile(tester, boundaryKey, fullOutFile);
            expect(fullOutFile.existsSync(), isTrue);
            expect(fullOutFile.lengthSync(), greaterThan(0));
            tester.view.physicalSize = const Size(
              _pixel11ProWidthPx,
              _pixel11ProHeightPx,
            );
          }

          // Cleanly unmount so timers (e.g. Marquee) do not leak past teardown.
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 4));

          await taskCubit.close();
          await shoppingCubit.close();
          await userCubit.close();

          expect(outFile.existsSync(), isTrue);
          expect(outFile.lengthSync(), greaterThan(0));
        });
      }
    });
  }
}
