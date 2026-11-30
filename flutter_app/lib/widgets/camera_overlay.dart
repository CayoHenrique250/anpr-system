import 'package:flutter/material.dart';

import '../models/plate_recognition_result.dart';

class CameraOverlay extends StatelessWidget {
  const CameraOverlay({
    super.key,
    required this.boundingBoxes,
    required this.sourceImageSize,
    this.color = const Color(0xFF4ADE80),
  });

  final List<PlateBoundingBox> boundingBoxes;
  final Size sourceImageSize;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (boundingBoxes.isEmpty ||
        sourceImageSize.width <= 0 ||
        sourceImageSize.height <= 0) {
      return const SizedBox.expand();
    }

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Size(constraints.maxWidth, constraints.maxHeight);
          final fitted = applyBoxFit(BoxFit.contain, sourceImageSize, viewport);
          final destinationRect = Alignment.center.inscribe(
            fitted.destination,
            Offset.zero & viewport,
          );

          return CustomPaint(
            painter: _PlateBoundingBoxPainter(
              boxes: boundingBoxes,
              destinationRect: destinationRect,
              color: color,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _PlateBoundingBoxPainter extends CustomPainter {
  const _PlateBoundingBoxPainter({
    required this.boxes,
    required this.destinationRect,
    required this.color,
  });

  final List<PlateBoundingBox> boxes;
  final Rect destinationRect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    for (final box in boxes) {
      final rect = Rect.fromLTWH(
        destinationRect.left + box.x * destinationRect.width,
        destinationRect.top + box.y * destinationRect.height,
        box.width * destinationRect.width,
        box.height * destinationRect.height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(5)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PlateBoundingBoxPainter oldDelegate) {
    return oldDelegate.boxes != boxes ||
        oldDelegate.destinationRect != destinationRect ||
        oldDelegate.color != color;
  }
}
