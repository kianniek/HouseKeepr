# Changelog

All notable changes to HouseKeepr are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to semantic-style version bumps tracked in `pubspec.yaml`.

## [0.0.102+102] - 2026-12-29

### Added
- **Food Trackr Recognition Pipeline (`packages/health_keepr`)**:
  - Added multi-stage recognition pipeline (`food_input_router`, `vision_provider`, `label_ocr_provider`, `portion_estimator`, `depth_map_provider`, `nutrition_database_client`, `food_recognition_settings`, and platform HTTP client wrappers).
  - Added `FoodRecognitionResult` model and comprehensive pipeline unit tests (`food_recognition_pipeline_test.dart`) plus integration test (`integration_test/food_recognition_integration_test.dart`).
- **Food Trackr Features (`packages/health_keepr`)**:
  - Added hydration & caffeine tracking (`HydrationEntry`, repository persistence, daily summary metrics, and UI logging).
  - Added saved meal templates (`SavedMealTemplate` and `SavedMealTemplatesSheet`) for fast re-logging.
  - Added nutrition trends analysis and screen (`NutritionTrends` and `FoodTrendsScreen`).
  - Added data export utility (`FoodDataExporter`) and expanded dialogs, confirmation sheet, settings screen, and feature tests (`food_trackr_features_test.dart`).
- **Android Live Barcode Scanner (`lib/ui/features/food_tracker`)**:
  - Added `FoodBarcodeScannerPage` and wired it via `FoodTrackerLauncher.registerDefaultBarcodeScanner` in `household_app.dart`.
- **Android Food OCR Tests**:
  - Added Robolectric/JUnit unit test dependencies and `FoodOcrBridgeTest.kt`.
- **Gym Trackr Audit Tests (`packages/open_gym`)**:
  - Added `exercise_catalog_media_audit_test.dart` to validate exercise catalog IDs and media references.
  - Added `settings_wiring_audit_test.dart` to verify preference settings are wired to runtime behavior.
- **Wear OS Hydration & Caffeine Sync (`android/wear`, `lib/services/wear_sync_service.dart`)**:
  - Synced daily water, water goal, and caffeine totals from phone to watch and handled `log_water` / `log_caffeine` actions from Wear OS.
  - Added quick-logging controls on `FoodQuickLogScreen`.
- **Centralized Module String Constants**:
  - Added `OpenGymStrings` and `FoodTrackerStrings` to centralize user-facing module names across Dart packages and app code.
- **Integration Test Dependency**:
  - Added `integration_test` SDK dev dependency in `pubspec.yaml`.

### Changed
- **Branding & Naming**:
  - Renamed user-facing module labels to **Health Keepr**, **Gym Trackr**, and **Food Trackr** across the main app, Android strings (`values` and `values-nl`), `OpenGymLiveWorkoutService`, notification channels/service, Wear OS strings/tiles/complications/screens, `health_keepr`, and `open_gym`.
- **Health Keepr Hub Redesign (`packages/health_keepr`)**:
  - Redesigned `HealthKeeprHubScreen` with expanded dashboard layout and module entry points.
- **Tools Library Consolidation (`lib/ui/features/tools`)**:
  - Consolidated the standalone Food Tracker entry into the **Health Keepr** hub entry and updated `ToolsLibraryPage` tests.
  - Removed inline pin-to-home-screen icon buttons from `ToolLibraryCard` in favor of long-press pinning.
- **Android Food OCR Bridge & Parser**:
  - Expanded `FoodOcrBridge.kt`, `FoodOcrParser`, `FoodTextRecognizer`, and `ImagePreprocessor` with improved extraction accuracy and preprocessing.
- **Gym Trackr Settings Wiring & Catalog (`packages/open_gym`)**:
  - Wired previously unwired preferences in `OpenGymController` (including `countWarmupsInVolume`, `countBodyweightInLifts`, `restBetweenWarmups`, `nextExerciseWhenRestEnds`, `ownedDumbbells`, `benchType`, `resistanceBands`, `suggestDeload`/`deloadWeeks`, `modules`, and `weightDecimals`).
  - Updated exercise catalog IDs, equipment, and target muscle metadata in `ExerciseCatalog`.
  - Refined active workout, home tab, dashboard, stats, tools, skill ladders, and settings screens.
- **Version Bump**:
  - Bumped app version from `0.0.99+99` to `0.0.102+102`.

### Commits
- `c7283e2` `feat(food_ocr): upgrade Android OCR bridge, parser, and add unit tests`
- `0985867` `feat(food_tracker): add pipeline, hydration, templates, and trends`
- `7f40f67` `feat(health_keepr): redesign hub screen and centralize module names`
- `46aa7ba` `feat(open_gym): wire settings, update catalog IDs, add audit tests`
- `4d124c1` `feat(wear): add hydration sync and quick log, update module names`
- `d816181` `feat(app): wire barcode scanner, consolidate Tools, update branding`
- `2be003a` `chore(release): bump version to 0.0.102+102 and add integration_test`
