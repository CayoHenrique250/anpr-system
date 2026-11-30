import 'plate_recognition_result.dart';

class PlateDetectionCandidate {
  final int candidateIndex;
  final double detectionConfidence;
  final PlateBoundingBox boundingBox;

  const PlateDetectionCandidate({
    required this.candidateIndex,
    required this.detectionConfidence,
    required this.boundingBox,
  });

  factory PlateDetectionCandidate.fromJson(Map<String, dynamic> json) {
    final rawBox = json['bbox'];
    if (rawBox is! Map) {
      throw const FormatException(
        'Detection response has no valid bounding box.',
      );
    }

    return PlateDetectionCandidate(
      candidateIndex: (json['candidate_index'] as num).toInt(),
      detectionConfidence: ((json['detection_confidence'] ?? 0) as num)
          .toDouble(),
      boundingBox: PlateBoundingBox.fromJson(Map<String, dynamic>.from(rawBox)),
    );
  }

  Map<String, dynamic> toJson() => {
    'candidate_index': candidateIndex,
    'detection_confidence': detectionConfidence,
    'bbox': {
      'x': boundingBox.x,
      'y': boundingBox.y,
      'width': boundingBox.width,
      'height': boundingBox.height,
    },
  };
}

class PendingPlateCandidate {
  final int id;
  final int candidateIndex;
  final double detectionConfidence;
  final PlateBoundingBox boundingBox;

  const PendingPlateCandidate({
    required this.id,
    required this.candidateIndex,
    required this.detectionConfidence,
    required this.boundingBox,
  });

  factory PendingPlateCandidate.fromMap(Map<String, dynamic> map) {
    return PendingPlateCandidate(
      id: map['id'] as int,
      candidateIndex: map['candidate_index'] as int,
      detectionConfidence: (map['detection_confidence'] as num).toDouble(),
      boundingBox: PlateBoundingBox.fromJson({
        'x': map['bbox_x'],
        'y': map['bbox_y'],
        'width': map['bbox_width'],
        'height': map['bbox_height'],
      }),
    );
  }
}

class PendingScanCapture {
  final int id;
  final String sessionId;
  final String imagePath;
  final DateTime capturedAt;
  final List<PendingPlateCandidate> candidates;

  const PendingScanCapture({
    required this.id,
    required this.sessionId,
    required this.imagePath,
    required this.capturedAt,
    required this.candidates,
  });
}
