class Detection {
  final int id;
  final int plateId;
  final String imagePath;
  final double confidence;
  final String confidenceType;
  final String source;
  final DateTime capturedAt;

  const Detection({
    required this.id,
    required this.plateId,
    required this.imagePath,
    required this.confidence,
    required this.confidenceType,
    required this.source,
    required this.capturedAt,
  });

  factory Detection.fromMap(Map<String, dynamic> map) {
    return Detection(
      id: map['id'] as int,
      plateId: map['plate_id'] as int,
      imagePath: map['image_path'] as String,
      confidence: (map['confidence'] as num).toDouble(),
      confidenceType: map['confidence_type'] as String? ?? 'detection',
      source: map['source'] as String,
      capturedAt: DateTime.parse(map['captured_at'] as String),
    );
  }
}
