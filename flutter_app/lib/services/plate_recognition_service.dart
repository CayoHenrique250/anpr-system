import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;

import '../core/config/api_config.dart';
import '../models/plate_recognition_result.dart';
import '../models/plate_detection_candidate.dart';

abstract interface class PlateRecognitionService {
  bool get isConfigured;

  Future<bool> checkHealth();

  Future<List<PlateRecognitionResult>> recognize(
    File image, {
    bool fastMode = false,
  });

  Future<List<PlateDetectionCandidate>> detect(
    File image, {
    bool fastMode = true,
  });

  Future<Map<int, PlateRecognitionResult>> recognizeCandidates(
    File image,
    List<PlateDetectionCandidate> candidates,
  );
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

  @override
  Future<bool> checkHealth() async {
    if (!isConfigured) {
      throw const RecognitionApiException(
        'Configure o endereço da API antes de realizar a conexão.',
      );
    }

    try {
      final response = await _client
          .get(ApiConfig.healthUri)
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        throw RecognitionApiException(
          'A API respondeu com o status HTTP ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['status'] != 'ok') {
        return false;
      }

      if (decoded['detection_ready'] == false) {
        throw const RecognitionApiException(
          'A API está ativa, mas o detector YOLO não está disponível.',
        );
      }

      return true;
    } on TimeoutException {
      throw const RecognitionApiException(
        'A API não respondeu ao teste de conexão em até 8 segundos.',
      );
    } on SocketException {
      throw const RecognitionApiException(
        'Não foi possível conectar à API. Verifique o endereço, a rede e se o servidor está em execução.',
      );
    } on http.ClientException catch (error) {
      throw RecognitionApiException(
        'Falha ao consultar a API: ${error.message}',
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

  MediaType _contentTypeFor(File image) {
    final extension = p.extension(image.path).toLowerCase();
    if (extension == '.jpg' || extension == '.jpeg') {
      return MediaType('image', 'jpeg');
    }
    if (extension == '.png') return MediaType('image', 'png');
    if (extension == '.webp') return MediaType('image', 'webp');
    throw const RecognitionApiException(
      'Formato não suportado. Utilize JPG, JPEG, PNG ou WebP.',
    );
  }

  Future<http.Response> _sendImageRequest({
    required Uri uri,
    required File image,
    String? formField,
  }) async {
    if (!isConfigured) {
      throw const RecognitionApiException('Endereço da API não configurado.');
    }
    if (!await image.exists()) {
      throw const RecognitionApiException('O arquivo de imagem não foi encontrado.');
    }

    final request = http.MultipartRequest('POST', uri);
    request.headers['Accept'] = 'application/json';
    request.files.add(await http.MultipartFile.fromPath(
      formField ?? 'image',
      image.path,
      contentType: _contentTypeFor(image),
    ));

    try {
      final streamed = await _client.send(request).timeout(ApiConfig.requestTimeout);
      return await http.Response.fromStream(streamed).timeout(ApiConfig.requestTimeout);
    } on TimeoutException {
      throw const RecognitionApiException(
        'A API demorou muito para responder. Tente novamente.',
      );
    } on SocketException {
      throw const RecognitionApiException(
        'Não foi possível conectar à API. Verifique a rede e se o servidor está ativo.',
      );
    } on http.ClientException catch (error) {
      throw RecognitionApiException('Erro na comunicação HTTP: ${error.message}');
    }
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const RecognitionApiException('A API retornou um JSON inválido.');
    }
    if (decoded is! Map) {
      throw const RecognitionApiException('Formato de resposta da API não reconhecido.');
    }
    final data = Map<String, dynamic>.from(decoded);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw RecognitionApiException(
        data['detail']?.toString() ?? 'Falha na API (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return data;
  }

  @override
  Future<List<PlateDetectionCandidate>> detect(
    File image, {
    bool fastMode = true,
  }) async {
    final uri = ApiConfig.detectionUri.replace(
      queryParameters: {'profile': fastMode ? 'fast' : 'quality'},
    );
    final stopwatch = Stopwatch()..start();
    final response = await _sendImageRequest(uri: uri, image: image);
    final data = _decodeResponse(response);

    if (data['status'] == 'no_plate') return [];
    if (data['status'] != 'success' || data['recognition_stage'] != 'detection_only') {
      throw const RecognitionApiException(
        'A API não retornou uma resposta válida de detecção.',
      );
    }

    final raw = data['detections'];
    if (raw is! List) {
      throw const RecognitionApiException('A resposta não contém uma lista de detecções.');
    }

    debugPrint('[ANPR] Detection-only request completed in ${stopwatch.elapsedMilliseconds} ms. API timings: ${data['timings_ms']}');
    return raw.map((item) {
      if (item is! Map) {
        throw const RecognitionApiException('Candidato de detecção inválido.');
      }
      return PlateDetectionCandidate.fromJson(Map<String, dynamic>.from(item));
    }).toList(growable: false);
  }

  @override
  Future<Map<int, PlateRecognitionResult>> recognizeCandidates(
    File image,
    List<PlateDetectionCandidate> candidates,
  ) async {
    if (candidates.isEmpty) return {};
    if (candidates.length > 30) {
      final combined = <int, PlateRecognitionResult>{};
      for (var start = 0; start < candidates.length; start += 30) {
        final end = (start + 30 < candidates.length)
            ? start + 30
            : candidates.length;
        combined.addAll(
          await recognizeCandidates(image, candidates.sublist(start, end)),
        );
      }
      return combined;
    }
    if (!isConfigured) {
      throw const RecognitionApiException('Endereço da API não configurado.');
    }
    if (!await image.exists()) {
      throw const RecognitionApiException('A fotografia da captura não foi encontrada.');
    }
    final request = http.MultipartRequest('POST', ApiConfig.ocrBatchUri);
    request.headers['Accept'] = 'application/json';
    request.fields['candidates'] = jsonEncode(
      candidates.map((candidate) => candidate.toJson()).toList(growable: false),
    );
    request.files.add(await http.MultipartFile.fromPath(
      'image',
      image.path,
      contentType: _contentTypeFor(image),
    ));

    try {
      final streamed = await _client.send(request).timeout(ApiConfig.requestTimeout);
      final response = await http.Response.fromStream(streamed).timeout(ApiConfig.requestTimeout);
      final data = _decodeResponse(response);
      if (data['status'] != 'success' || data['recognition_stage'] != 'ocr_batch') {
        throw RecognitionApiException(
          data['message']?.toString() ?? 'A API não concluiu o reconhecimento em lote.',
        );
      }
      final raw = data['detections'];
      if (raw is! List) {
        throw const RecognitionApiException('A resposta do OCR em lote é inválida.');
      }
      final results = <int, PlateRecognitionResult>{};
      for (final item in raw) {
        if (item is! Map) continue;
        final json = Map<String, dynamic>.from(item);
        final index = json['candidate_index'];
        if (index is! num) continue;
        results[index.toInt()] = PlateRecognitionResult.fromJson(json);
      }
      debugPrint('[ANPR] Deferred OCR completed. API timings: ${data['timings_ms']}');
      return results;
    } on TimeoutException {
      throw const RecognitionApiException(
        'O OCR demorou muito para processar a fila. Tente novamente.',
      );
    } on SocketException {
      throw const RecognitionApiException(
        'Não foi possível conectar à API para processar o OCR.',
      );
    } on http.ClientException catch (error) {
      throw RecognitionApiException('Erro na comunicação HTTP: ${error.message}');
    }
  }

  @override
  Future<List<PlateRecognitionResult>> recognize(
    File image, {
    bool fastMode = false,
  }) async {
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
    } else if (extension == '.webp') {
      contentType = MediaType('image', 'webp');
    } else {
      throw const RecognitionApiException(
        'Formato não suportado. Selecione uma imagem JPG, JPEG, PNG ou WebP.',
      );
    }

    final uri = fastMode
        ? ApiConfig.recognitionUri.replace(queryParameters: {'profile': 'fast'})
        : ApiConfig.recognitionUri;
    final request = http.MultipartRequest('POST', uri);
    final stopwatch = Stopwatch()..start();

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

      debugPrint('[ANPR] ${fastMode ? 'Fast' : 'Quality'} recognition completed in ${stopwatch.elapsedMilliseconds} ms. API timings: ${data['timings_ms']}');

      return rawDetections.map((item) {
        if (item is! Map) {
          throw const RecognitionApiException(
            'Uma das detecções retornadas possui formato inválido.',
          );
        }

        final detection = Map<String, dynamic>.from(item);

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

class UnconfiguredPlateRecognitionService implements PlateRecognitionService {
  const UnconfiguredPlateRecognitionService();

  @override
  bool get isConfigured => false;

  @override
  Future<bool> checkHealth() async {
    throw const RecognitionApiException(
      'A API não está configurada. Execute o aplicativo com API_BASE_URL definido.',
    );
  }

  @override
  Future<List<PlateRecognitionResult>> recognize(
    File image, {
    bool fastMode = false,
  }) async {
    throw const RecognitionApiException(
      'A API de reconhecimento em Python ainda não foi configurada.',
    );
  }

  @override
  Future<List<PlateDetectionCandidate>> detect(
    File image, {
    bool fastMode = true,
  }) async {
    throw const RecognitionApiException(
      'A API de detecção ainda não foi configurada.',
    );
  }

  @override
  Future<Map<int, PlateRecognitionResult>> recognizeCandidates(
    File image,
    List<PlateDetectionCandidate> candidates,
  ) async {
    throw const RecognitionApiException(
      'A API de OCR em lote ainda não foi configurada.',
    );
  }
}
