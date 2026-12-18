import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../generated/app_localizations.dart';
import 'platform_image_stub.dart'
    if (dart.library.io) 'platform_image_io.dart'
    as platform_image;

class SimpleCropper extends StatefulWidget {
  final String imagePath;
  const SimpleCropper({super.key, required this.imagePath});

  @override
  State<SimpleCropper> createState() => _SimpleCropperState();
}

class _SimpleCropperState extends State<SimpleCropper> {
  final GlobalKey _key = GlobalKey();
  double _rotation = 0.0;
  double _scale = 1.0;
  double _baseScale = 1.0;

  Future<ui.Image> _capture(double pixelRatio) async {
    final boundary =
        _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: pixelRatio);
    return img;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).cropPhoto)),
      body: Center(
        child: Container(
          width: 320,
          height: 320,
          color: scheme.scrim,
          child: Stack(
            children: [
              RepaintBoundary(
                key: _key,
                child: Center(
                  child: GestureDetector(
                    onScaleStart: (_) => _baseScale = _scale,
                    onScaleUpdate: (details) {
                      setState(() {
                        _scale = (_baseScale * details.scale).clamp(0.5, 4.0);
                      });
                    },
                    onDoubleTap: () => setState(() => _scale = 1.0),
                    child: Transform.rotate(
                      angle: _rotation,
                      child: Transform.scale(
                        scale: _scale,
                        child: SizedBox(
                          width: 320,
                          height: 320,
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: platform_image.buildLocalFileImage(
                              widget.imagePath,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Aspect ratio overlay (square)
              IgnorePointer(
                child: Center(
                  child: Container(
                    width: 300,
                    height: 300,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.8),
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
              // Rotation controls
              Positioned(
                right: 8,
                bottom: 8,
                child: Column(
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'rotate_right',
                      onPressed: () => setState(() => _rotation += 0.1),
                      child: const Icon(Icons.rotate_right),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(
                      heroTag: 'rotate_left',
                      onPressed: () => setState(() => _rotation -= 0.1),
                      child: const Icon(Icons.rotate_left),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'crop_done',
        onPressed: () async {
          final pixelRatio = MediaQuery.of(context).devicePixelRatio;
          final navigator = Navigator.of(context);
          final img = await _capture(pixelRatio);
          try {
            final byteData = await img.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final bytes = byteData!.buffer.asUint8List();
            if (mounted) navigator.pop(bytes);
          } finally {
            img.dispose();
          }
        },
        child: const Icon(Icons.check),
      ),
    );
  }
}
