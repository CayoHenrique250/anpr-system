class PlateRecognitionResult {
  final String plate;
  final double detectionConfidence;
  final double? ocrConfidence;
  final bool validFormat;
  final bool needsConfirmation;
  final bool isPlaceholder;

  const PlateRecognitionResult({
    required this.plate,
    required this.detectionConfidence,
    required this.ocrConfidence,
    required this.validFormat,
    required this.needsConfirmation,
    required this.isPlaceholder,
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

    return PlateRecognitionResult(
      plate: (json['plate'] ?? '').toString(),
      detectionConfidence: (detectionScore as num).toDouble(),
      ocrConfidence: rawOcrScore is num ? rawOcrScore.toDouble() : null,
      validFormat: json['valid_format'] == true,
      needsConfirmation: json['needs_confirmation'] != false,
      isPlaceholder:
          json['is_placeholder'] == true ||
          json['recognition_stage'] == 'detection_only',
    );
  }
}
