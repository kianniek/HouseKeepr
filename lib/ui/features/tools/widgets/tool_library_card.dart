import 'package:flutter/material.dart';
import 'package:marquee/marquee.dart';

import '../../../common/design_tokens.dart';
import '../pages/tools_library_page.dart' show ToolItem;

class ToolLibraryCard extends StatelessWidget {
  final ToolItem tool;
  final bool isGrid;
  final VoidCallback? onPinShortcut;
  final VoidCallback? onTap;

  const ToolLibraryCard({
    super.key,
    required this.tool,
    required this.isGrid,
    this.onPinShortcut,
    this.onTap,
  });

  void _handleTap(BuildContext context) {
    if (onTap != null) {
      onTap!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => tool.destination),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!isGrid) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Container(
          width: AppSizing.controlMd,
          height: AppSizing.controlMd,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: AppRadii.controlBorderRadius,
          ),
          child: Icon(
            tool.icon,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        title: Text(
          tool.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(tool.subtitle),
        trailing: onPinShortcut == null
            ? null
            : IconButton(
                icon: const Icon(Icons.add_to_home_screen_outlined),
                tooltip: 'Pin to home screen',
                onPressed: onPinShortcut,
              ),
        onLongPress: onPinShortcut,
        onTap: () => _handleTap(context),
      );
    }

    return InkWell(
      onTap: () => _handleTap(context),
      onLongPress: onPinShortcut,
      borderRadius: AppRadii.cardBorderRadius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1.0,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: AppRadii.cardBorderRadius,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    tool.icon,
                    size: 80,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  if (onPinShortcut != null)
                    PositionedDirectional(
                      top: AppSpacing.micro,
                      end: AppSpacing.micro,
                      child: IconButton(
                        icon: const Icon(
                          Icons.add_to_home_screen_outlined,
                          size: AppSizing.iconSm,
                        ),
                        tooltip: 'Pin to home screen',
                        onPressed: onPinShortcut,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 20,
            child: Marquee(
              text: tool.title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              startAfter: const Duration(seconds: 3),
              pauseAfterRound: const Duration(seconds: 2),
              blankSpace: 20,
              velocity: 25,
              accelerationCurve: Curves.easeInOutCubic,
              accelerationDuration: const Duration(seconds: 1),
              decelerationDuration: const Duration(seconds: 1),
              decelerationCurve: Curves.easeInOutCubic,
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 18,
            child: Marquee(
              text: tool.subtitle,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              startAfter: const Duration(seconds: 3),
              pauseAfterRound: const Duration(seconds: 2),
              blankSpace: 20,
              velocity: 25,
              accelerationCurve: Curves.easeInOutCubic,
              accelerationDuration: const Duration(seconds: 1),
              decelerationDuration: const Duration(seconds: 1),
              decelerationCurve: Curves.easeInOutCubic,
            ),
          ),
        ],
      ),
    );
  }
}
