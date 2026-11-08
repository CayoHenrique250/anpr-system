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

    return RegExp(r'^[A-Z]{3}[0-9][A-Z0-9][0-9]{2}$').hasMatch(plate);
  }

  Future<int> registerDetection({
    required String plate,
    required File imageFile,
    required double confidence,
    required String source,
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

    final savedImagePath = await _storage.saveImage(
      source: imageFile,
      plate: normalizedPlate,
    );

    try {
      final detectionId = await _database.insertDetection(
        plate: normalizedPlate,
        imagePath: savedImagePath,
        confidence: confidence,
        source: source,
        capturedAt: DateTime.now(),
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
