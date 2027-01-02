import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';

class _InMemoryStore implements HealthDataStore {
  final Map<String, Map<String, Map<String, dynamic>>> _data =
      <String, Map<String, Map<String, dynamic>>>{};

  String _key(String m, String c) => '$m::$c';

  @override
  Future<List<Map<String, dynamic>>> readCollection(String m, String c) async {
    return (_data[_key(m, c)]?.values ?? const [])
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Future<Map<String, dynamic>?> readRecord(
    String m,
    String c,
    String id,
  ) async {
    final r = _data[_key(m, c)]?[id];
    return r == null ? null : Map<String, dynamic>.from(r);
  }

  @override
  Future<void> upsertRecord(
    String m,
    String c,
    Map<String, dynamic> record,
  ) async {
    final copy = Map<String, dynamic>.from(record);
    final id = (copy['id'] as String?) ?? HealthRecordMetadata.generateId();
    copy['id'] = id;
    copy['updatedAt'] ??= HealthRecordMetadata.nowUtcIso();
    copy['isSynced'] ??= false;
    _data.putIfAbsent(_key(m, c), () => {})[id] = copy;
  }

  @override
  Future<void> deleteRecord(String m, String c, String id) async {
    _data[_key(m, c)]?.remove(id);
  }

  @override
  Future<void> clearModuleData(String m) async {
    _data.removeWhere((k, _) => k.startsWith('$m::'));
  }

  @override
  Future<void> close() async {}
}

void main() {
  group('ChallengeGoalBlock & repository', () {
    test(
      'built-in presets convert cleanly to ChallengeGoalSpec and GoalDef',
      () {
        final presets = ChallengeGoalBlock.builtInPresets();
        expect(presets.length, greaterThanOrEqualTo(10));
        for (final p in presets) {
          expect(p.label, isNotEmpty);
          expect(p.isBuiltIn, isTrue);
          final spec = p.toGoalSpec(sortOrder: 3);
          expect(spec.label, p.label);
          expect(spec.sortOrder, 3);
          final def = p.toGoalDef(
            runId: 'r1',
            effectiveFrom: '2027-01-01',
            sortOrder: 2,
          );
          expect(def.runId, 'r1');
          expect(def.effectiveFrom, '2027-01-01');
          expect(def.sortOrder, 2);
        }
      },
    );

    test('custom block CRUD and in-place sortOrder updates', () async {
      final store = _InMemoryStore();
      final repo = ChallengeRepository(store);

      final custom = ChallengeGoalBlock(
        id: 'cb_cold_shower',
        label: 'Cold shower 2 min',
        category: 'Discipline',
        updatedAt: HealthRecordMetadata.nowUtcIso(),
      );
      await repo.saveCustomBlock(custom);
      final loaded = await repo.loadCustomBlocks();
      expect(loaded.length, 1);
      expect(loaded.first.label, 'Cold shower 2 min');
      expect(loaded.first.isBuiltIn, isFalse);

      await repo.deleteCustomBlock(custom.id);
      expect(await repo.loadCustomBlocks(), isEmpty);

      final g1 = ChallengeGoalDef(
        id: 'g1',
        runId: 'r1',
        label: 'A',
        sortOrder: 0,
        effectiveFrom: '2027-01-01',
        updatedAt: HealthRecordMetadata.nowUtcIso(),
      );
      final g2 = ChallengeGoalDef(
        id: 'g2',
        runId: 'r1',
        label: 'B',
        sortOrder: 1,
        effectiveFrom: '2027-01-01',
        updatedAt: HealthRecordMetadata.nowUtcIso(),
      );
      await repo.saveGoalDef(g1);
      await repo.saveGoalDef(g2);

      await repo.saveGoalSortOrders([g2, g1]);
      final reordered = await repo.loadGoalDefs('r1');
      expect(reordered.map((g) => g.id).toList(), ['g2', 'g1']);
      expect(reordered.every((g) => g.version == 1), isTrue);
    });
  });

  testWidgets(
    'template builder adds built-in & custom blocks and saves custom duration',
    (tester) async {
      final store = _InMemoryStore();
      final repo = ChallengeRepository(store);

      await tester.pumpWidget(
        MaterialApp(
          home: ChallengeBuilderScreen(
            store: store,
            clock: () => DateTime(2027, 1, 1, 10, 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Challenge title'),
        '30-Day Sprint',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Days'), '30');

      // Tap a built-in block from the palette to append to canvas.
      await tester.tap(find.text('Skip breakfast').first);
      await tester.pumpAndSettle();
      expect(find.byType(ReorderableDragStartListener), findsOneWidget);

      // Create a custom block and save it to the reusable library.
      await tester.tap(find.text('Custom block'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Block label'),
        'Journal 5 min',
      );
      await tester.tap(find.text('Add Block'));
      await tester.pumpAndSettle();

      expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));
      expect(await repo.loadCustomBlocks(), hasLength(1));

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final templates = await repo.loadTemplates();
      final sprint = templates.firstWhere((t) => t.title == '30-Day Sprint');
      expect(sprint.durationDays, 30);
      expect(sprint.defaultGoalSpecs.map((s) => s.label).toList(), [
        'Skip breakfast',
        'Journal 5 min',
      ]);
    },
  );

  testWidgets(
    'active run builder archives removed goal from today instead of deleting',
    (tester) async {
      final store = _InMemoryStore();
      final repo = ChallengeRepository(store);
      final run = ChallengeRun(
        id: 'r_edit',
        title: 'Winter 75',
        startDate: '2027-01-01',
        updatedAt: HealthRecordMetadata.nowUtcIso(),
      );
      await repo.saveRun(run);
      await repo.saveGoalDef(
        ChallengeGoalDef(
          id: 'g_keep',
          runId: run.id,
          label: 'Walk 30 min',
          effectiveFrom: '2027-01-01',
          sortOrder: 0,
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
      );
      await repo.saveGoalDef(
        ChallengeGoalDef(
          id: 'g_remove',
          runId: run.id,
          label: 'Old habit',
          effectiveFrom: '2027-01-01',
          sortOrder: 1,
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ChallengeBuilderScreen(
            store: store,
            activeRun: run,
            clock: () => DateTime(2027, 1, 5, 9, 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Remove the second goal ("Old habit").
      await tester.tap(find.byTooltip('Archive from today').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final defs = await repo.loadGoalDefs(run.id);
      expect(defs.length, 2);
      final archived = defs.firstWhere((d) => d.id == 'g_remove');
      expect(archived.archivedFrom, '2027-01-05');
      final kept = defs.firstWhere((d) => d.id == 'g_keep');
      expect(kept.archivedFrom, isNull);
    },
  );
}
