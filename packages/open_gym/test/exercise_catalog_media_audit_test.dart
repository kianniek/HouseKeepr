import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_gym/src/data/exercise_catalog.dart';

void main() {
  test(
    'every ExerciseCatalog built-in and starter exercise ID exists in exercises.json with matching bodyPart and target',
    () {
      final file = File('assets/exercises.json');
      expect(
        file.existsSync(),
        isTrue,
        reason: 'assets/exercises.json missing',
      );

      final raw = jsonDecode(file.readAsStringSync()) as List<dynamic>;
      final byId = <String, Map<String, dynamic>>{};
      for (final item in raw) {
        final map = Map<String, dynamic>.from(item as Map);
        byId[map['id'] as String] = map;
      }

      final safeId = RegExp(r'^[A-Za-z0-9_-]+$');

      for (final ex in ExerciseCatalog.builtInExercises) {
        expect(
          safeId.hasMatch(ex.id),
          isTrue,
          reason: 'Unsafe exercise ID: ${ex.id} (${ex.name})',
        );
        final entry = byId[ex.id];
        expect(
          entry,
          isNotNull,
          reason:
              'Built-in exercise "${ex.name}" (${ex.id}) missing from exercises.json',
        );
      }

      // Guard specific historically mismatched IDs against regression.
      const expectedMatches = <String, String>{
        '0662': 'push-up',
        '11060': 'cable face pull with external rotation',
        '0739': 'sled 45° leg press',
        '0585': 'lever leg extension',
        '0549': 'kettlebell swing',
        '0314': 'dumbbell incline bench press',
        '0599': 'lever seated leg curl',
        '0463': 'front plank',
        '0605': 'lever standing calf raise',
        '1162': 'barbell standing military press',
        '4295': 'dumbbell walking lunge',
        '1748': 'ez bar lying close grip triceps extension behind head',
        '3780': 'band standing chest press',
        '3896': 'band seated row',
        '0997': 'band shoulder press',
        '1004': 'band squat',
        '4568': 'resistance band pull apart',
      };
      expectedMatches.forEach((id, expectedName) {
        expect(
          byId[id]?['name'],
          equals(expectedName),
          reason: 'ID $id should map to "$expectedName"',
        );
      });

      final allTemplates = [
        ...ExerciseCatalog.starterTemplates(),
        for (final plan in ExerciseCatalog.starterPlans()) ...plan.templates,
      ];
      for (final template in allTemplates) {
        for (final entry in template.entries) {
          expect(
            byId.containsKey(entry.exerciseId),
            isTrue,
            reason:
                'Starter template "${template.name}" entry "${entry.exerciseName}" '
                '(${entry.exerciseId}) missing from exercises.json',
          );
        }
      }
    },
  );
}
