import 'dart:io';

import '../models/plate_recognition_result.dart';

abstract interface class PlateRecognitionService {
  bool get isConfigured;

  Future<List<PlateRecognitionResult>> recognize(File image);
}

class UnconfiguredPlateRecognitionService implements PlateRecognitionService {
  const UnconfiguredPlateRecognitionService();

  @override
  bool get isConfigured => false;

  @override
  Future<List<PlateRecognitionResult>> recognize(File image) async {
    throw StateError(
      'A API de reconhecimento em Python ainda não foi configurada.',
    );
  }
}
