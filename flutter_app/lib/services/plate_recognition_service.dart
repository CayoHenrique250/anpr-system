import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;

import '../core/config/api_config.dart';
import '../models/plate_recognition_result.dart';

abstract interface class PlateRecognitionService {
  bool get isConfigured;

  Future<List<PlateRecognitionResult>> recognize(File image);
}

class RecognitionApiException implements Exception {
  final String message;
  final int? statusCode;

  const RecognitionApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class HttpPlateRecognitionService implements PlateRecognitionService {
  HttpPlateRecognitionService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  @override
  bool get isConfigured => ApiConfig.isConfigured;

  Future<bool> checkHealth() async {
    if (!isConfigured) {
      throw const RecognitionApiException(
        'Configure o endereço da API antes de realizar a conexão.',
      );
    }

    try {
      final response = await _client
          .get(ApiConfig.healthUri)
          .timeout(ApiConfig.requestTimeout);

      if (response.statusCode != 200) {
        throw RecognitionApiException(
          'A API respondeu com o status HTTP ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }

      final data = jsonDecode(response.body);
      return data is Map && data['status'] == 'ok';
    } on SocketException {
      throw const RecognitionApiException(
        'Não foi possível conectar à API. Verifique o endereço, a rede e se o servidor está em execução.',
      );
    } on HttpException catch (error) {
      throw RecognitionApiException(
        'Falha na comunicação com a API: ${error.message}',
      );
    } on FormatException {
      throw const RecognitionApiException(
        'A API retornou uma resposta inválida.',
      );
    } on Exception {
      rethrow;
    }
  }

  @override
  Future<List<PlateRecognitionResult>> recognize(File image) async {
    if (!isConfigured) {
      throw const RecognitionApiException(
        'Endereço da API não configurado. Informe API_BASE_URL ao executar o aplicativo.',
      );
    }

    if (!await image.exists()) {
      throw const RecognitionApiException(
        'O arquivo de imagem não foi encontrado.',
      );
    }

    final extension = p.extension(image.path).toLowerCase();

    final MediaType contentType;

    if (extension == '.jpg' || extension == '.jpeg') {
      contentType = MediaType('image', 'jpeg');
    } else if (extension == '.png') {
      contentType = MediaType('image', 'png');
    } else {
      throw const RecognitionApiException(
        'Formato não suportado. Selecione uma imagem JPG, JPEG ou PNG.',
      );
    }

    final request = http.MultipartRequest('POST', ApiConfig.recognitionUri);

    request.headers['Accept'] = 'application/json';

    request.files.add(
      await http.MultipartFile.fromPath(
        'image',
        image.path,
        contentType: contentType,
      ),
    );

    try {
      final streamedResponse = await _client
          .send(request)
          .timeout(ApiConfig.requestTimeout);

      final response = await http.Response.fromStream(
        streamedResponse,
      ).timeout(ApiConfig.requestTimeout);

      final dynamic decoded;

      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        throw const RecognitionApiException('A API retornou um JSON inválido.');
      }

      if (decoded is! Map) {
        throw const RecognitionApiException(
          'Formato de resposta da API não reconhecido.',
        );
      }

      final data = Map<String, dynamic>.from(decoded);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = data['detail']?.toString();

        throw RecognitionApiException(
          detail ?? 'Falha na API (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }

      final status = data['status']?.toString();

      if (status == 'no_plate') {
        return [];
      }

      if (status != 'success') {
        throw RecognitionApiException(
          data['message']?.toString() ??
              'A API retornou um status de reconhecimento desconhecido.',
        );
      }

      final rawDetections = data['detections'];

      if (rawDetections is! List) {
        throw const RecognitionApiException(
          'A resposta da API não contém uma lista válida de detecções.',
        );
      }

      return rawDetections.map((item) {
        if (item is! Map) {
          throw const RecognitionApiException(
            'Uma das detecções retornadas possui formato inválido.',
          );
        }

        final detection = Map<String, dynamic>.from(item);

        // The API's current response is explicitly marked as detection-only.
        if (data['recognition_stage'] == 'detection_only') {
          detection['recognition_stage'] = 'detection_only';
          detection['is_placeholder'] = true;
        }

        return PlateRecognitionResult.fromJson(detection);
      }).toList();
    } on TimeoutException {
      throw const RecognitionApiException(
        'A API demorou muito para responder. Tente novamente.',
      );
    } on SocketException {
      throw const RecognitionApiException(
        'Não foi possível conectar à API. Verifique se o celular e o computador estão na mesma rede e se o servidor está ativo.',
      );
    } on http.ClientException catch (error) {
      throw RecognitionApiException(
        'Erro na comunicação HTTP: ${error.message}',
      );
    }
  }

  void close() {
    _client.close();
  }
}

/// Kept available for tests that need to simulate an unconfigured service.
class UnconfiguredPlateRecognitionService implements PlateRecognitionService {
  const UnconfiguredPlateRecognitionService();

  @override
  bool get isConfigured => false;

  @override
  Future<List<PlateRecognitionResult>> recognize(File image) async {
    throw const RecognitionApiException(
      'A API de reconhecimento em Python ainda não foi configurada.',
    );
  }
}
