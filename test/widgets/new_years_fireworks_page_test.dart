import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_fireworks/flutter_fireworks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/ui/features/profile/pages/new_years_fireworks_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Mock wakelock_plus channel so tests do not throw MissingPluginException.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/wakelock'),
          (call) async => null,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/wakelock'),
          null,
        );
  });

  group('New Year countdown helpers', () {
    test('durationUntilNextNewYear computes local remaining time', () {
      final now = DateTime(2026, 12, 31, 23, 58, 30);
      expect(
        durationUntilNextNewYear(now),
        const Duration(minutes: 1, seconds: 30),
      );
    });

    test(
      'durationUntilNextNewYear returns null only during the first hour of Jan 1',
      () {
        expect(durationUntilNextNewYear(DateTime(2027, 1, 1, 0, 0, 0)), isNull);
        expect(
          durationUntilNextNewYear(DateTime(2027, 1, 1, 0, 59, 59)),
          isNull,
        );
        expect(
          durationUntilNextNewYear(DateTime(2030, 1, 1, 0, 30, 0)),
          isNull,
        );
      },
    );

    test(
      'durationUntilNextNewYear counts down to next year after 1 hour on Jan 1',
      () {
        expect(
          durationUntilNextNewYear(DateTime(2027, 1, 1, 1, 0, 0)),
          DateTime(2028, 1, 1).difference(DateTime(2027, 1, 1, 1, 0, 0)),
        );
        expect(
          durationUntilNextNewYear(DateTime(2028, 1, 1, 1, 0, 0)),
          DateTime(2029, 1, 1).difference(DateTime(2028, 1, 1, 1, 0, 0)),
        );
        expect(
          durationUntilNextNewYear(DateTime(2027, 1, 1, 12, 30, 0)),
          DateTime(2028, 1, 1).difference(DateTime(2027, 1, 1, 12, 30, 0)),
        );
      },
    );

    test(
      'isNetherlandsFireworksWindow matches Dec 31 18:00 to Jan 1 02:00 every year',
      () {
        expect(
          isNetherlandsFireworksWindow(DateTime(2026, 12, 31, 17, 59, 59)),
          isFalse,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2026, 12, 31, 18, 0, 0)),
          isTrue,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2026, 12, 31, 23, 59, 59)),
          isTrue,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2027, 1, 1, 0, 0, 0)),
          isTrue,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2027, 1, 1, 1, 0, 0)),
          isTrue,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2027, 1, 1, 1, 59, 59)),
          isTrue,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2027, 1, 1, 2, 0, 0)),
          isFalse,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2029, 12, 31, 18, 0, 0)),
          isTrue,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2030, 1, 1, 1, 30, 0)),
          isTrue,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2030, 1, 1, 2, 0, 0)),
          isFalse,
        );
        expect(
          isNetherlandsFireworksWindow(DateTime(2027, 6, 15, 22, 0, 0)),
          isFalse,
        );
      },
    );

    test('formatNewYearsCountdown formats HH:MM:SS when under one day', () {
      expect(
        formatNewYearsCountdown(
          const Duration(hours: 12, minutes: 53, seconds: 35),
        ),
        '12:53:35',
      );
      expect(formatNewYearsCountdown(const Duration(seconds: 5)), '00:00:05');
    });

    test(
      'formatNewYearsCountdown formats DD:HH:MM:SS when one or more days remain',
      () {
        expect(
          formatNewYearsCountdown(
            const Duration(days: 3, hours: 4, minutes: 5, seconds: 6),
          ),
          '03:04:05:06',
        );
      },
    );

    test('formatNewYearsCountdown clamps negative durations to zero', () {
      expect(formatNewYearsCountdown(const Duration(seconds: -10)), '00:00:00');
    });
  });

  group('NewYearsFireworksPage widget', () {
    testWidgets('shows countdown with tabular figures and fading exit hint', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NewYearsFireworksPage(
            nowProvider: () => DateTime(2026, 12, 31, 23, 59, 45),
          ),
        ),
      );
      await tester.pump();

      final countdownFinder = find.byKey(const Key('new_years_countdown_text'));
      expect(countdownFinder, findsOneWidget);
      final countdownText = tester.widget<Text>(countdownFinder);
      expect(countdownText.data, '00:00:15');
      expect(
        countdownText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      final hintFinder = find.byKey(const Key('new_years_exit_hint'));
      expect(hintFinder, findsOneWidget);
      final hintOpacity = tester.widget<AnimatedOpacity>(
        find.ancestor(of: hintFinder, matching: find.byType(AnimatedOpacity)),
      );
      expect(hintOpacity.opacity, greaterThan(0));

      // Advance past hint delay so it fades out.
      await tester.pump(const Duration(seconds: 4));
      final fadedOpacity = tester.widget<AnimatedOpacity>(
        find.ancestor(of: hintFinder, matching: find.byType(AnimatedOpacity)),
      );
      expect(fadedOpacity.opacity, 0.0);
    });

    testWidgets(
      'shows Happy New Year celebration text and fireworks during first hour of Jan 1',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: NewYearsFireworksPage(
              nowProvider: () => DateTime(2027, 1, 1, 0, 0, 12),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const Key('new_years_celebration_text')),
          findsOneWidget,
        );
        expect(find.text('Happy New Year 2027!'), findsOneWidget);
        expect(find.byKey(const Key('new_years_countdown_text')), findsNothing);
        expect(find.byType(FireworksDisplay), findsOneWidget);
      },
    );

    testWidgets(
      'shows next year countdown and fireworks between 01:00 and 02:00 on Jan 1',
      (tester) async {
        final now = DateTime(2027, 1, 1, 1, 0, 0);
        await tester.pumpWidget(
          MaterialApp(home: NewYearsFireworksPage(nowProvider: () => now)),
        );
        await tester.pump();

        expect(
          find.byKey(const Key('new_years_celebration_text')),
          findsNothing,
        );
        final countdownFinder = find.byKey(
          const Key('new_years_countdown_text'),
        );
        expect(countdownFinder, findsOneWidget);
        expect(
          tester.widget<Text>(countdownFinder).data,
          formatNewYearsCountdown(durationUntilNextNewYear(now)!),
        );
        expect(find.byType(FireworksDisplay), findsOneWidget);
      },
    );

    testWidgets('hides fireworks outside Netherlands legal window', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NewYearsFireworksPage(
            nowProvider: () => DateTime(2027, 1, 1, 2, 0, 0),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(FireworksDisplay), findsNothing);
      expect(find.byKey(const Key('new_years_countdown_text')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: NewYearsFireworksPage(
            nowProvider: () => DateTime(2026, 12, 31, 17, 59, 59),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(FireworksDisplay), findsNothing);
      expect(find.byKey(const Key('new_years_countdown_text')), findsOneWidget);
    });

    testWidgets('long press exits back to previous route, tap does not', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NewYearsFireworksPage(
                        nowProvider: () => DateTime(2026, 12, 31, 20, 0, 0),
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(NewYearsFireworksPage), findsOneWidget);

      // Tapping launches a firework and stays on screen.
      await tester.tap(
        find.byKey(const Key('new_years_fireworks_gesture_area')),
      );
      await tester.pump();
      expect(find.byType(NewYearsFireworksPage), findsOneWidget);

      // Long press triggers back action.
      await tester.longPress(
        find.byKey(const Key('new_years_fireworks_gesture_area')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(NewYearsFireworksPage), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('two-finger tap cycles through palettes and shows label', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NewYearsFireworksPage(
            nowProvider: () => DateTime(2026, 12, 31, 20, 0, 0),
          ),
        ),
      );
      await tester.pump();

      final labelFinder = find.byKey(const Key('new_years_palette_label'));
      expect(tester.widget<Text>(labelFinder).data, kFireworkPalettes[0].name);

      // Single-finger tap should not cycle palettes.
      await tester.tap(
        find.byKey(const Key('new_years_fireworks_gesture_area')),
      );
      await tester.pump();
      expect(tester.widget<Text>(labelFinder).data, kFireworkPalettes[0].name);

      // Two-finger tap cycles to the next palette.
      Future<void> twoFingerTap() async {
        final g1 = await tester.startGesture(const Offset(150, 300));
        final g2 = await tester.startGesture(const Offset(250, 300));
        await tester.pump(const Duration(milliseconds: 60));
        await g1.up();
        await g2.up();
        await tester.pump();
      }

      await twoFingerTap();
      expect(tester.widget<Text>(labelFinder).data, kFireworkPalettes[1].name);
      final visibleOpacity = tester.widget<AnimatedOpacity>(
        find.ancestor(of: labelFinder, matching: find.byType(AnimatedOpacity)),
      );
      expect(visibleOpacity.opacity, greaterThan(0));

      // Cycling through all remaining palettes wraps back to the first.
      for (var i = 2; i <= kFireworkPalettes.length; i++) {
        await twoFingerTap();
        expect(
          tester.widget<Text>(labelFinder).data,
          kFireworkPalettes[i % kFireworkPalettes.length].name,
        );
      }

      // Label fades out after ~2 seconds.
      await tester.pump(const Duration(seconds: 3));
      final fadedOpacity = tester.widget<AnimatedOpacity>(
        find.ancestor(of: labelFinder, matching: find.byType(AnimatedOpacity)),
      );
      expect(fadedOpacity.opacity, 0.0);
    });
  });
}
