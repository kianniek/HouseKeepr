import 'package:flutter/widgets.dart';

/// Web stub for [ToolsLibraryPage] so tools and health modules are not
/// pulled into the web build from [HomeScreen].
class ToolsLibraryPage extends StatelessWidget {
  final String? householdId;

  const ToolsLibraryPage({super.key, this.householdId});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
