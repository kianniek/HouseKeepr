import 'dart:io';

import 'package:flutter/widgets.dart';

/// IO implementation for rendering a local file image.
Widget buildLocalFileImage(String path) => Image.file(File(path));
