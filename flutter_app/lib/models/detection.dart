import 'plate_recognition_result.dart';

class Detection {
  final int id;
  final int plateId;
  final String imagePath;
  final String? plateCropPath;
  final PlateBoundingBox? boundingBox;
  final double confidence;
  final String confidenceType;
  final String source;
  final DateTime capturedAt;

  const Detection({
    required this.id,
    required this.plateId,
    required this.imagePath,
    this.plateCropPath,
    this.boundingBox,
    required this.confidence,
    required this.confidenceType,
    required this.source,
    required this.capturedAt,
  });

  factory Detection.fromMap(Map<String, dynamic> map) {
    PlateBoundingBox? boundingBox;
    final x = map['bbox_x'];
    final y = map['bbox_y'];
    final width = map['bbox_width'];
    final height = map['bbox_height'];

    if (x is num && y is num && width is num && height is num) {
      try {
        boundingBox = PlateBoundingBox.fromJson({
          'x': x,
          'y': y,
          'width': width,
          'height': height,
        });
      } on FormatException {
        boundingBox = null;
      }
    }

    return Detection(
      id: map['id'] as int,
      plateId: map['plate_id'] as int,
      imagePath: map['image_path'] as String,
      plateCropPath: map['plate_crop_path'] as String?,
      boundingBox: boundingBox,
      confidence: (map['confidence'] as num).toDouble(),
      confidenceType: map['confidence_type'] as String? ?? 'detection',
      source: map['source'] as String,
      capturedAt: DateTime.parse(map['captured_at'] as String),
    );
  }
}
