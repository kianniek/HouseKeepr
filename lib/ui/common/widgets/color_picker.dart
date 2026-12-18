import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../../../generated/app_localizations.dart';

Future<Color?> showColorPicker(
  BuildContext context, {
  required Color color,
}) async {
  Color tempColor = color;

  return showDialog<Color>(
    context: context,
    builder: (BuildContext context) {
      final l10n = AppLocalizations.of(context);
      return AlertDialog(
        title: Text(l10n.chooseColor),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: tempColor,
            onColorChanged: (Color color) {
              tempColor = color;
            },
            pickerAreaHeightPercent: 0.8,
            enableAlpha: false,
            displayThumbColor: true,
            portraitOnly: true,
          ),
        ),
        actions: <Widget>[
          TextButton(
            child: Text(l10n.cancel),
            onPressed: () => Navigator.of(context).pop(null),
          ),
          ElevatedButton(
            child: Text(l10n.select),
            onPressed: () => Navigator.of(context).pop(tempColor),
          ),
        ],
      );
    },
  );
}

Future<Color?> showRestrictedColorPicker(
  BuildContext context, {
  required Color color,
  required List<Color> availableColors,
}) async {
  Color tempColor = color;

  return showDialog<Color>(
    context: context,
    builder: (BuildContext context) {
      final l10n = AppLocalizations.of(context);
      return AlertDialog(
        title: Text(l10n.chooseLayerColor),
        content: SingleChildScrollView(
          child: BlockPicker(
            pickerColor: tempColor,
            availableColors: availableColors, // Limits choices to this list
            onColorChanged: (Color color) {
              tempColor = color;
            },
          ),
        ),
        actions: <Widget>[
          TextButton(
            child: Text(l10n.cancel),
            onPressed: () => Navigator.of(context).pop(null),
          ),
          ElevatedButton(
            child: Text(l10n.select),
            onPressed: () => Navigator.of(context).pop(tempColor),
          ),
        ],
      );
    },
  );
}
