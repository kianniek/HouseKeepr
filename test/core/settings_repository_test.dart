import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/core/settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'notificationStart and notificationEnd clamp malformed and out-of-range values',
    () async {
      SharedPreferences.setMockInitialValues({
        'notification_start_v1': '29',
        'notification_end_v1': '99:85',
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = SettingsRepository(prefs);

      expect(repo.notificationStart(), const TimeOfDay(hour: 23, minute: 0));
      expect(repo.notificationEnd(), const TimeOfDay(hour: 23, minute: 59));
    },
  );
}
