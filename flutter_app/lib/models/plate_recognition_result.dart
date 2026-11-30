import 'dart:convert';
import 'dart:typed_data';

class PlateBoundingBox {
  final double x;
  final double y;
  final double width;
  final double height;

  const PlateBoundingBox({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  factory PlateBoundingBox.fromJson(Map<String, dynamic> json) {
    final x = (json['x'] as num).toDouble();
    final y = (json['y'] as num).toDouble();
    final width = (json['width'] as num).toDouble();
    final height = (json['height'] as num).toDouble();

    if (![x, y, width, height].every((value) => value.isFinite) ||
        x < 0 ||
        y < 0 ||
        width <= 0 ||
        height <= 0 ||
        x > 1 ||
        y > 1 ||
        width > 1 ||
        height > 1 ||
        x + width > 1.001 ||
        y + height > 1.001) {
      throw const FormatException('Invalid normalized bounding box.');
    }

    return PlateBoundingBox(x: x, y: y, width: width, height: height);
  }
}

class PlateRecognitionResult {
  final String plate;
  final double detectionConfidence;
  final double? ocrConfidence;
  final bool validFormat;
  final bool needsConfirmation;
  final bool isPlaceholder;
  final bool ocrError;
  final bool ocrAmbiguous;
  final List<String> ocrAlternatives;
  final PlateBoundingBox? boundingBox;
  final Uint8List? plateCropBytes;

  const PlateRecognitionResult({
    required this.plate,
    required this.detectionConfidence,
    required this.ocrConfidence,
    required this.validFormat,
    required this.needsConfirmation,
    required this.isPlaceholder,
    this.ocrError = false,
    this.ocrAmbiguous = false,
    this.ocrAlternatives = const [],
    this.boundingBox,
    this.plateCropBytes,
  });

  bool get canBeRegisteredAutomatically {
    return !isPlaceholder &&
        validFormat &&
        !needsConfirmation &&
        ocrConfidence != null;
  }

  factory PlateRecognitionResult.fromJson(Map<String, dynamic> json) {
    final detectionScore =
        json['detection_confidence'] ?? json['confidence'] ?? 0;
    final rawOcrScore = json['ocr_confidence'];
    final rawBoundingBox = json['bbox'];

    PlateBoundingBox? boundingBox;
    if (rawBoundingBox is Map) {
      try {
        boundingBox = PlateBoundingBox.fromJson(
          Map<String, dynamic>.from(rawBoundingBox),
        );
      } on FormatException {
        boundingBox = null;
      } on TypeError {
        boundingBox = null;
      }
    }

    return PlateRecognitionResult(
      plate: (json['plate'] ?? '').toString(),
      detectionConfidence: (detectionScore as num).toDouble(),
      ocrConfidence: rawOcrScore is num ? rawOcrScore.toDouble() : null,
      validFormat: json['valid_format'] == true,
      needsConfirmation: json['needs_confirmation'] != false,
      isPlaceholder:
          json['is_placeholder'] == true ||
          json['recognition_stage'] == 'detection_only',
      ocrError: json['ocr_error'] == true,
      ocrAmbiguous: json['ocr_ambiguous'] == true,
      ocrAlternatives: json['ocr_alternatives'] is List
          ? (json['ocr_alternatives'] as List)
                .map((value) => value.toString())
                .toList(growable: false)
          : const [],
      boundingBox: boundingBox,
      plateCropBytes: json['plate_crop_base64'] is String
          ? base64Decode(json['plate_crop_base64'] as String)
          : null,
    );
  }
}
