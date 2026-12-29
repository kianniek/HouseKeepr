/// Centralized user-facing display strings for the OpenGym mini-app.
///
/// Update [moduleName] here to rename visible UI, notification, PDF, and
/// shortcut labels without altering persisted storage keys, channel IDs,
/// URIs, or package imports.
///
/// When renaming, also update:
/// - android/app/src/main/res/values/strings.xml (title_open_gym, shortcut_open_gym_long)
/// - android/app/src/main/res/values-nl/strings.xml (title_open_gym, shortcut_open_gym_long)
/// - android/wear/src/main/res/values/strings.xml (opengym_module_name, complication_opengym_label)
class OpenGymStrings {
  const OpenGymStrings._();

  /// Display name shown in the hub, dashboard header, settings, and alerts.
  static const String moduleName = 'Gym Trackr';
}
