import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:housekeepr/ui/features/tools/pages/tools_library_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildTestableWidget() {
    return const MaterialApp(home: ToolsLibraryPage());
  }

  group('ToolsLibraryPage view preference persistence', () {
    testWidgets('defaults to list view and persists grid view toggle', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestableWidget());
      await tester.pump();

      expect(find.byType(ListTile), findsNWidgets(4));
      expect(find.text('Health Keepr'), findsOneWidget);
      expect(find.byType(GridView), findsNothing);

      // Toggle to grid view
      await tester.tap(find.byIcon(Icons.grid_view));
      await tester.pump();

      expect(find.byType(GridView), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('tools_library_is_grid_view'), isTrue);

      // Simulate app restart by pumping a fresh widget tree
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(buildTestableWidget());
      await tester.pump();

      expect(find.byType(GridView), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
      expect(find.byIcon(Icons.view_list), findsOneWidget);

      // Flush Marquee's 3-second startAfter timers after unmounting.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('loads saved list view preference when false', (tester) async {
      SharedPreferences.setMockInitialValues({
        'tools_library_is_grid_view': false,
      });

      await tester.pumpWidget(buildTestableWidget());
      await tester.pump();

      expect(find.byType(ListTile), findsNWidgets(4));
      expect(find.text('Health Keepr'), findsOneWidget);
      expect(find.byType(GridView), findsNothing);
    });

    testWidgets('persists selected category filter across restarts', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestableWidget());
      await tester.pump();

      expect(find.byType(ListTile), findsNWidgets(4));

      await tester.tap(find.text('Kitchen'));
      await tester.pump();

      expect(find.byType(ListTile), findsOneWidget);
      expect(find.text('Coffee Picker'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('tools_library_selected_category_v1'),
        'kitchenUtilities',
      );

      // Simulate restart
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(buildTestableWidget());
      await tester.pump();

      expect(find.byType(ListTile), findsOneWidget);
      expect(find.text('Coffee Picker'), findsOneWidget);

      // Reset back to All
      await tester.tap(find.text('All'));
      await tester.pump();

      expect(find.byType(ListTile), findsNWidgets(4));
      expect(prefs.getString('tools_library_selected_category_v1'), isNull);
    });
  });

  group('ToolsLibraryPage Health Keepr consolidation', () {
    testWidgets('does not list standalone Food Trackr entry on Android', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      await tester.pumpWidget(buildTestableWidget());
      await tester.pump();

      expect(find.text(FoodTrackerStrings.moduleName), findsNothing);
      expect(find.text('Health Keepr'), findsOneWidget);
      expect(find.byType(ListTile), findsNWidgets(4));
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets(
      'does not list standalone Food Trackr entry on Desktop/Windows',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        await tester.pumpWidget(buildTestableWidget());
        await tester.pump();

        expect(find.text(FoodTrackerStrings.moduleName), findsNothing);
        expect(find.text('Health Keepr'), findsOneWidget);
        expect(find.byType(ListTile), findsNWidgets(4));
        debugDefaultTargetPlatformOverride = null;
      },
    );
  });

  group('ToolsLibraryPage sorting', () {
    testWidgets(
      'cycles sort options, reverses sort order, and persists preferences',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        await tester.pumpWidget(buildTestableWidget());
        await tester.pump();

        // Default sort is Name (alphabetical)
        expect(find.text('Name'), findsOneWidget);
        final listTiles = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .toList();
        final titles = listTiles.map((t) => (t.title! as Text).data!).toList();
        expect(titles, [
          'Coffee Picker',
          'Health Keepr',
          'Medication Reminders',
          'Personal Budget Contribution',
        ]);

        // Tap swap_vert button to reverse sort order
        await tester.tap(find.byIcon(Icons.swap_vert));
        await tester.pump();

        final reversedTitles = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((t) => (t.title! as Text).data!)
            .toList();
        expect(reversedTitles, [
          'Personal Budget Contribution',
          'Medication Reminders',
          'Health Keepr',
          'Coffee Picker',
        ]);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('tools_library_sort_reversed_v1'), isTrue);

        // Tap again to restore ascending order
        await tester.tap(find.byIcon(Icons.swap_vert));
        await tester.pump();
        expect(prefs.getBool('tools_library_sort_reversed_v1'), isFalse);

        // Tap sort label to cycle from Name -> Last used (<= 3 options)
        await tester.tap(find.text('Name'));
        await tester.pump();

        expect(find.text('Last used'), findsOneWidget);
        expect(prefs.getString('tools_library_sort_option_v1'), 'lastUsed');

        // Seed a last-used timestamp for Personal Budget Contribution and reload
        await prefs.setString(
          'tools_library_last_used_v1',
          '{"Personal Budget Contribution": 1700000000000}',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(buildTestableWidget());
        await tester.pump();

        final reorderedTitles = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((t) => (t.title! as Text).data!)
            .toList();
        expect(reorderedTitles.first, 'Personal Budget Contribution');

        // Long-press sort label to open dropdown and select Name
        await tester.longPress(find.text('Last used'));
        await tester.pumpAndSettle();
        expect(find.text('Name'), findsOneWidget);
        await tester.tap(find.text('Name'));
        await tester.pumpAndSettle();

        expect(find.text('Name'), findsOneWidget);
        expect(prefs.getString('tools_library_sort_option_v1'), 'name');
        debugDefaultTargetPlatformOverride = null;
      },
    );
  });
}
