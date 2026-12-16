import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

String normalizeScannedBarcode(String code) {
  final value = code.trim();
  final isNumeric = RegExp(r'^\d+$').hasMatch(value);
  if (isNumeric && value.length == 14 && value.startsWith('0')) {
    return value.substring(1);
  }
  return value;
}

class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({super.key});

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _manualController = TextEditingController();

  bool _popped = false;

  @override
  void dispose() {
    _manualController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _returnResult(String code) {
    final value = code.trim();
    if (value.isEmpty || _popped) {
      return;
    }

    _popped = true;
    Navigator.of(context).pop(value);
  }

  void _handleDetect(BarcodeCapture capture) {
    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) {
      return;
    }

    for (final barcode in barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && raw.trim().isNotEmpty) {
        _returnResult(normalizeScannedBarcode(raw));
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          MobileScanner(controller: _controller, onDetect: _handleDetect),
          IgnorePointer(
            child: Center(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = (constraints.maxWidth * 0.86).clamp(
                    260.0,
                    520.0,
                  );
                  final height = (width * 0.40).clamp(140.0, 220.0);

                  return CustomPaint(
                    size: Size(constraints.maxWidth, constraints.maxHeight),
                    painter: _ScannerOverlayPainter(
                      holeSize: Size(width, height),
                      radius: 18,
                      dimColor: Colors.black.withValues(alpha: 0.35),
                      redLineColor: const Color(0xFFE53935),
                    ),
                  );
                },
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(
                children: [
                  _TopIconButton(
                    icon: Icons.close,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ScannerSearchField(
                      controller: _manualController,
                      onSubmitted: _returnResult,
                    ),
                  ),
                  const SizedBox(width: 12),
                  _TopIconButton(
                    icon: Icons.flashlight_on_outlined,
                    onTap: _controller.toggleTorch,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 300,
            child: Text(
              'Поместите штрихкод в рамку, чтобы\nнайти его в каталоге',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.90),
                fontSize: 16,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassBox extends StatelessWidget {
  const _GlassBox({
    required this.child,
    this.radius = 18,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          height: 44,
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.32),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _TopIconButton extends StatelessWidget {
  const _TopIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _GlassBox(
      radius: 14,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(child: Icon(icon, color: Colors.white, size: 22)),
          ),
        ),
      ),
    );
  }
}

class _ScannerSearchField extends StatelessWidget {
  const _ScannerSearchField({
    required this.controller,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    return _GlassBox(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onSubmitted: onSubmitted,
        style: const TextStyle(color: Colors.white, fontSize: 16),
        cursorColor: Colors.white,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: 'Код товара',
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.70)),
          prefixIcon: Icon(
            Icons.search,
            color: Colors.white.withValues(alpha: 0.70),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  _ScannerOverlayPainter({
    required this.holeSize,
    required this.radius,
    required this.dimColor,
    required this.redLineColor,
  });

  final Size holeSize;
  final double radius;
  final Color dimColor;
  final Color redLineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCenter(
      center: center,
      width: holeSize.width,
      height: holeSize.height,
    );
    final holeRRect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    final overlayPath = Path()..addRect(Offset.zero & size);
    final holePath = Path()..addRRect(holeRRect);
    final dimPaint =
        Paint()
          ..color = dimColor
          ..style = PaintingStyle.fill;

    canvas.drawPath(
      Path.combine(PathOperation.difference, overlayPath, holePath),
      dimPaint,
    );

    final y = rect.center.dy;
    final linePaint =
        Paint()
          ..color = redLineColor
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(rect.left + 14, y),
      Offset(rect.right - 14, y),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerOverlayPainter oldDelegate) {
    return oldDelegate.holeSize != holeSize ||
        oldDelegate.radius != radius ||
        oldDelegate.dimColor != dimColor ||
        oldDelegate.redLineColor != redLineColor;
  }
}
