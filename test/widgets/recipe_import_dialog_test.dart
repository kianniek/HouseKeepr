import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/generated/app_localizations.dart';
import 'package:housekeepr/services/recipe_import_service.dart';
import 'package:housekeepr/ui/features/shopping/widgets/recipe_import_dialog.dart';
import 'package:housekeepr/ui/features/shopping/widgets/recipe_webview_extractor_page.dart';

class _FailingRecipeImportService extends RecipeImportService {
  @override
  Future<ImportedRecipe> fetchAndParse(String url) async {
    throw RecipeFetchException('Blocked', statusCode: 403);
  }
}

void main() {
  Widget wrapWithApp(Widget child) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );
  }

  group('RecipeImportDialog', () {
    testWidgets('always shows Paste ingredients manually before any error', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWithApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showRecipeImportDialog(context),
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Paste ingredients manually'), findsOneWidget);

      await tester.tap(find.text('Paste ingredients manually'));
      await tester.pumpAndSettle();

      expect(find.text('Continue'), findsOneWidget);
    });

    testWidgets(
      'hides Open in browser view when no valid URL is present, even on error',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        await tester.pumpWidget(
          wrapWithApp(
            Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showRecipeImportDialog(
                  context,
                  service: _FailingRecipeImportService(),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        // Tap Fetch Recipe with empty URL
        await tester.tap(find.text('Fetch Recipe'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Please enter a valid http(s) recipe URL.'),
          findsOneWidget,
        );
        expect(find.text('Open in browser view'), findsNothing);
        expect(find.text('Paste ingredients manually'), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      },
    );
  });

  group('RecipeWebViewExtractorPage', () {
    testWidgets('shows helpful message when URL is empty instead of blank view', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWithApp(
          RecipeWebViewExtractorPage(
            url: '',
            service: RecipeImportService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Please enter a valid http(s) recipe URL.'),
        findsOneWidget,
      );
      expect(find.text('Extract'), findsNothing);
    });
  });
}
