import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/plate_recognition_result.dart';
import '../services/plate_recognition_service.dart';
import '../services/plate_repository.dart';
import '../widgets/camera_overlay.dart';

class ImageReviewScreen extends StatefulWidget {
  const ImageReviewScreen({
    super.key,
    required this.imageFile,
    required this.origin,
    required this.recognitionService,
    required this.onOpenPlates,
    this.capturedAt,
  });

  final File imageFile;
  final String origin;
  final PlateRecognitionService recognitionService;
  final VoidCallback onOpenPlates;
  final DateTime? capturedAt;

  @override
  State<ImageReviewScreen> createState() => _ImageReviewScreenState();
}

class _ReviewItem {
  _ReviewItem(this.result)
    : plateController = TextEditingController(
        text: result.isPlaceholder ? '' : result.plate,
      );

  final PlateRecognitionResult result;
  final TextEditingController plateController;

  bool isSaving = false;
  bool isSaved = false;

  void dispose() {
    plateController.dispose();
  }
}

class _ImageReviewScreenState extends State<ImageReviewScreen> {
  bool _isRecognizing = false;
  bool _hasAnalyzed = false;
  bool _noPlatesFound = false;

  String? _recognitionError;

  List<_ReviewItem> _reviewItems = [];
  late final Future<Size> _imageSizeFuture;

  @override
  void initState() {
    super.initState();
    _imageSizeFuture = _loadImageSize();
  }

  Future<Size> _loadImageSize() async {
    final bytes = await widget.imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      final size = Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
      frame.image.dispose();
      return size;
    } finally {
      codec.dispose();
    }
  }

  @override
  void dispose() {
    for (final item in _reviewItems) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _recognizeImage() async {
    if (_isRecognizing) return;

    if (!widget.recognitionService.isConfigured) {
      _showMessage('O endereço da API ainda não foi configurado.');
      return;
    }

    for (final item in _reviewItems) {
      item.dispose();
    }

    setState(() {
      _isRecognizing = true;
      _recognitionError = null;
      _hasAnalyzed = false;
      _noPlatesFound = false;
      _reviewItems = [];
    });

    try {
      final results = await widget.recognitionService.recognize(
        widget.imageFile,
      );

      if (!mounted) return;

      for (final item in _reviewItems) {
        item.dispose();
      }

      setState(() {
        _reviewItems = results.map(_ReviewItem.new).toList();
        _hasAnalyzed = true;
        _noPlatesFound = results.isEmpty;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _recognitionError = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isRecognizing = false;
        });
      }
    }
  }

  Future<void> _saveDetection(_ReviewItem item) async {
    if (item.isSaving || item.isSaved) return;

    final plate = PlateRepository.normalizePlate(item.plateController.text);

    if (!PlateRepository.isValidPlate(plate)) {
      _showMessage('Informe uma placa brasileira válida: ABC1234 ou ABC1D23.');
      return;
    }

    setState(() {
      item.isSaving = true;
    });

    try {
      final isManualConfirmation =
          item.result.isPlaceholder ||
          item.result.needsConfirmation ||
          item.result.ocrConfidence == null;

      final confidence = isManualConfirmation
          ? 1.0
          : item.result.ocrConfidence!;

      final detectionId = await PlateRepository.instance.registerDetection(
        plate: plate,
        imageFile: widget.imageFile,
        confidence: confidence,
        confidenceType: isManualConfirmation ? 'manual' : 'ocr',
        source: widget.origin,
        plateCropBytes: item.result.plateCropBytes,
        boundingBox: item.result.boundingBox,
        capturedAt: widget.capturedAt,
      );

      if (!mounted) return;

      if (detectionId == null) {
        _showMessage('Esta placa já foi registrada recentemente.');
        return;
      }

      setState(() {
        item.isSaved = true;
      });

      _showMessage('Placa $plate salva com sucesso.');

      final allDetectionsSaved =
          _reviewItems.isNotEmpty &&
          _reviewItems.every((entry) => entry.isSaved);
      if (allDetectionsSaved) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (mounted) widget.onOpenPlates();
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage('Não foi possível salvar a placa: $error');
    } finally {
      if (mounted) {
        setState(() {
          item.isSaving = false;
        });
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildDetectionCard(_ReviewItem item, int index) {
    final result = item.result;
    final ocrAlternatives = result.ocrAlternatives.join(' / ');

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EAF0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Placa detectada ${index + 1}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            if (result.plateCropBytes != null) ...[
              const SizedBox(height: 10),
              Container(
                height: 76,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F4F7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Image.memory(
                  result.plateCropBytes!,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  errorBuilder: (_, error, stackTrace) => const Center(
                    child: Text('Não foi possível exibir o recorte da placa.'),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ] else
              const SizedBox(height: 10),
            if (result.isPlaceholder) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'O detector localizou uma região de placa, mas o OCR não forneceu uma leitura utilizável. '
                  'Confira a fotografia e digite os caracteres reais '
                  'observando a fotografia antes de salvar.',
                  style: TextStyle(
                    color: Color(0xFF8A4B08),
                    height: 1.45,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ] else if (result.ocrError || result.plate.isEmpty) ...[
              const Text(
                'A região da placa foi localizada, mas não foi possível ler os caracteres. Confira a fotografia e informe a placa manualmente.',
                style: TextStyle(color: Color(0xFF8A4B08), fontSize: 12),
              ),
              const SizedBox(height: 10),
            ] else if (result.ocrAmbiguous) ...[
              Text(
                'O OCR encontrou leituras diferentes: '
                '$ocrAlternatives. Confira a fotografia e confirme os caracteres corretos.',
                style: const TextStyle(color: Color(0xFF8A4B08), fontSize: 12),
              ),
              const SizedBox(height: 10),
            ] else if (result.needsConfirmation) ...[
              const Text(
                'A leitura precisa de confirmação. Confira os caracteres e corrija se necessário.',
                style: TextStyle(color: Color(0xFF8A4B08), fontSize: 12),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: item.plateController,
              enabled: !item.isSaved && !item.isSaving,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Placa do veículo',
                hintText: 'Ex.: ABC1D23 ou ABC1234',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Confiança da localização: '
              '${(result.detectionConfidence * 100).toStringAsFixed(1)}%',
              style: const TextStyle(color: Color(0xFF667085), fontSize: 12),
            ),
            if (result.ocrConfidence != null)
              Text(
                'Confiança do OCR: '
                '${(result.ocrConfidence! * 100).toStringAsFixed(1)}%',
                style: const TextStyle(color: Color(0xFF667085), fontSize: 12),
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: item.isSaved || item.isSaving
                  ? null
                  : () => _saveDetection(item),
              icon: item.isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      item.isSaved
                          ? Icons.check_circle_outline
                          : Icons.save_outlined,
                    ),
              label: Text(
                item.isSaved
                    ? 'Placa salva'
                    : item.isSaving
                    ? 'Salvando...'
                    : 'Confirmar e salvar placa',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final placeholderDetected = _reviewItems.any(
      (item) => item.result.isPlaceholder,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Analisar fotografia')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Confira a imagem',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Origem: ${widget.origin}',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 18),
            FutureBuilder<Size>(
              future: _imageSizeFuture,
              builder: (context, snapshot) {
                final detections = _reviewItems
                    .map((item) => item.result)
                    .where((result) => result.boundingBox != null)
                    .toList(growable: false);

                return ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 280,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(color: Colors.black),
                        Image.file(
                          widget.imageFile,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            return const Center(
                              child: Text(
                                'Não foi possível exibir a imagem.',
                                style: TextStyle(color: Colors.white),
                              ),
                            );
                          },
                        ),
                        if (snapshot.hasData && detections.isNotEmpty)
                          CameraOverlay(
                            boundingBoxes: detections
                                .map((result) => result.boundingBox!)
                                .toList(growable: false),
                            sourceImageSize: snapshot.data!,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _isRecognizing ? null : _recognizeImage,
              icon: _isRecognizing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.document_scanner),
              label: Text(
                _isRecognizing ? 'Analisando imagem...' : 'Analisar imagem',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
            if (_recognitionError != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEECEC),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _recognitionError!,
                  style: const TextStyle(color: Color(0xFFB42318)),
                ),
              ),
            ],
            if (_noPlatesFound) ...[
              const SizedBox(height: 18),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Nenhuma placa foi localizada nesta imagem. '
                    'Tente outra fotografia com a placa mais visível.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
            if (placeholderDetected) ...[
              const SizedBox(height: 16),
              const Text(
                'Atenção: uma ou mais regiões foram localizadas, mas o OCR não forneceu caracteres confiáveis. '
                'Confira os caracteres na fotografia antes de salvar.',
                style: TextStyle(
                  color: Color(0xFF8A4B08),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
            if (_reviewItems.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Text(
                'Resultados encontrados',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ..._reviewItems.asMap().entries.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildDetectionCard(entry.value, entry.key),
                ),
              ),
            ],
            if (_hasAnalyzed && _reviewItems.isEmpty && !_noPlatesFound)
              const SizedBox.shrink(),
            if (_reviewItems.any((item) => item.isSaved)) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _isRecognizing ? null : widget.onOpenPlates,
                icon: const Icon(Icons.directions_car_outlined),
                label: const Text('Ver placas mapeadas'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _isRecognizing
                  ? null
                  : () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Voltar'),
            ),
          ],
        ),
      ),
    );
  }
}
