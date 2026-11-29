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

    final extension = {'.jpg', '.jpeg', '.png'}.contains(originalExtension)
        ? originalExtension
        : '.jpg';

    final timestamp = DateTime.now().microsecondsSinceEpoch;

    final fileName = '${safePlate}_$timestamp$extension';

    final destination = File(p.join(plateDirectory.path, fileName));

    final savedFile = await source.copy(destination.path);

    return savedFile.path;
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
