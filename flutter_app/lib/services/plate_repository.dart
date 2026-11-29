import 'dart:io';

import 'database_service.dart';
import 'image_storage_service.dart';

class PlateRepository {
  PlateRepository._();

  static final PlateRepository instance = PlateRepository._();

  final DatabaseService _database = DatabaseService.instance;

  final ImageStorageService _storage = ImageStorageService.instance;

  static String normalizePlate(String value) {
    return value.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  }

  static bool isValidPlate(String value) {
    final plate = normalizePlate(value);

    return RegExp(
      r'^(?:[A-Z]{3}[0-9]{4}|[A-Z]{3}[0-9][A-Z][0-9]{2})$',
    ).hasMatch(plate);
  }

  Future<int?> registerDetection({
    required String plate,
    required File imageFile,
    required double confidence,
    required String source,
    String confidenceType = 'detection',
    Duration? deduplicateWithin,
  }) async {
    final normalizedPlate = normalizePlate(plate);

    if (!isValidPlate(normalizedPlate)) {
      throw FormatException(
        'A placa informada não possui um formato brasileiro válido.',
      );
    }

    if (confidence < 0 || confidence > 1) {
      throw ArgumentError('A confiança deve estar entre 0 e 1.');
    }

    const allowedConfidenceTypes = {'detection', 'ocr', 'manual'};

    if (!allowedConfidenceTypes.contains(confidenceType)) {
      throw ArgumentError('Tipo de confiança inválido.');
    }

    final capturedAt = DateTime.now();

    if (deduplicateWithin != null) {
      final alreadyRegistered = await _database.hasRecentDetection(
        plate: normalizedPlate,
        since: capturedAt.subtract(deduplicateWithin),
      );

      if (alreadyRegistered) {
        return null;
      }
    }

    final savedImagePath = await _storage.saveImage(
      source: imageFile,
      plate: normalizedPlate,
    );

    try {
      final detectionId = await _database.insertDetection(
        plate: normalizedPlate,
        imagePath: savedImagePath,
        confidence: confidence,
        confidenceType: confidenceType,
        source: source,
        capturedAt: capturedAt,
      );

      return detectionId;
    } catch (error) {
      await _storage.deleteImages([savedImagePath]);
      rethrow;
    }
  }

  Future<void> deletePlate(int plateId) async {
    final imagePaths = await _database.deletePlate(plateId);

    await _storage.deleteImages(imagePaths);
  }
}
