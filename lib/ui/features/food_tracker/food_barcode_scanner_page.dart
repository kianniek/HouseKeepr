import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Live EAN/UPC barcode scanner backed by `mobile_scanner` for Food Snap.
class FoodBarcodeScannerPage extends StatefulWidget {
  const FoodBarcodeScannerPage({super.key});

  @override
  State<FoodBarcodeScannerPage> createState() => _FoodBarcodeScannerPageState();
}

class _FoodBarcodeScannerPageState extends State<FoodBarcodeScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const <BarcodeFormat>[
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
    ],
  );
  bool _scanned = false;
  bool _torchOn = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      backgroundColor: scheme.scrim,
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            MobileScanner(
              controller: _controller,
              onDetect: (capture) {
                if (_scanned) return;
                for (final barcode in capture.barcodes) {
                  final raw = (barcode.rawValue ?? '').trim();
                  if (raw.isNotEmpty) {
                    _scanned = true;
                    Navigator.of(context).pop(raw);
                    return;
                  }
                }
              },
            ),
            Center(
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final boxWidth = constraints.maxWidth * 0.78;
                  final boxHeight = boxWidth * 0.5;
                  return Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      ClipPath(
                        clipper: _BarcodeHoleClipper(
                          width: boxWidth,
                          height: boxHeight,
                        ),
                        child: Container(
                          color: scheme.scrim.withAlpha((0.48 * 255).round()),
                        ),
                      ),
                      Container(
                        width: boxWidth,
                        height: boxHeight,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.92),
                            width: 2,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Text(
                    'Scan food barcode',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      _torchOn ? Icons.flash_on : Icons.flash_off,
                      color: Colors.white,
                    ),
                    tooltip: 'Toggle torch',
                    onPressed: () async {
                      try {
                        await _controller.toggleTorch();
                        if (mounted) setState(() => _torchOn = !_torchOn);
                      } catch (_) {}
                    },
                  ),
                ],
              ),
            ),
            Positioned(
              bottom: 100,
              left: 24,
              right: 24,
              child: Text(
                'Align the EAN/UPC barcode inside the frame',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
            ),
            Positioned(
              bottom: 24,
              left: 24,
              right: 24,
              child: Center(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHighest,
                    foregroundColor: scheme.onSurfaceVariant,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                  label: const Text('Cancel'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarcodeHoleClipper extends CustomClipper<Path> {
  _BarcodeHoleClipper({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Path getClip(Size s) {
    final outer = Path()..addRect(Rect.fromLTWH(0, 0, s.width, s.height));
    final hole = Rect.fromCenter(
      center: Offset(s.width / 2, s.height / 2),
      width: width,
      height: height,
    );
    return Path.combine(PathOperation.difference, outer, Path()..addRect(hole));
  }

  @override
  bool shouldReclip(covariant _BarcodeHoleClipper oldClipper) =>
      oldClipper.width != width || oldClipper.height != height;
}
