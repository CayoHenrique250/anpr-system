import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ImageStorageService {
  ImageStorageService._();

  static final ImageStorageService instance = ImageStorageService._();

  Future<String> saveImage({
    required File source,
    required String plate,
  }) async {
    if (!await source.exists()) {
      throw Exception('A imagem original não foi encontrada.');
    }

    final safePlate = plate.toUpperCase().trim();
    final validPlate = RegExp(
      r'^(?:[A-Z]{3}[0-9]{4}|[A-Z]{3}[0-9][A-Z][0-9]{2})$',
    ).hasMatch(safePlate);

    if (!validPlate) {
      throw FormatException('Formato de placa inválido.');
    }

    final appDirectory = await getApplicationDocumentsDirectory();
    final plateDirectory = Directory(
      p.join(appDirectory.path, 'anpr', 'plates', safePlate),
    );
    await plateDirectory.create(recursive: true);

    final originalExtension = p.extension(source.path).toLowerCase();
    final extension = {'.jpg', '.jpeg', '.png', '.webp'}
            .contains(originalExtension)
        ? originalExtension
        : '.jpg';

    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final destination = File(
      p.join(plateDirectory.path, '${safePlate}_$timestamp$extension'),
    );

    final savedFile = await source.copy(destination.path);
    return savedFile.path;
  }

  Future<String> saveScanCapture({
    required File source,
    required String sessionId,
  }) async {
    if (!await source.exists()) {
      throw Exception('A imagem capturada não foi encontrada.');
    }

    final directory = await getApplicationDocumentsDirectory();
    final safeSessionId = sessionId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final captureDirectory = Directory(
      p.join(directory.path, 'anpr', 'scan_sessions', safeSessionId),
    );
    await captureDirectory.create(recursive: true);

    final extension = p.extension(source.path).toLowerCase();
    final safeExtension = {'.jpg', '.jpeg', '.png', '.webp'}.contains(extension)
        ? extension
        : '.jpg';
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final destination = File(
      p.join(captureDirectory.path, 'capture_$timestamp$safeExtension'),
    );
    return (await source.copy(destination.path)).path;
  }

  Future<String> savePlateCrop({
    required Uint8List bytes,
    required String plate,
  }) async {
    if (bytes.isEmpty) {
      throw ArgumentError('O recorte da placa está vazio.');
    }

    final safePlate = plate.toUpperCase().trim();
    final directory = await getApplicationDocumentsDirectory();
    final plateDirectory = Directory(
      p.join(directory.path, 'anpr', 'plates', safePlate, 'crops'),
    );
    await plateDirectory.create(recursive: true);

    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final file = File(
      p.join(plateDirectory.path, '${safePlate}_crop_$timestamp.jpg'),
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<void> deleteImages(List<String> paths) async {
    for (final imagePath in paths) {
      try {
        final file = File(imagePath);
        if (await file.exists()) {
          await file.delete();
        }
      } on FileSystemException catch (error) {
        debugPrint('Não foi possível excluir a imagem $imagePath: $error');
      }
    }
  }
}
