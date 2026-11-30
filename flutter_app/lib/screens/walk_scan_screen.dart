import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../core/config/api_config.dart';
import '../models/plate_recognition_result.dart';
import '../models/plate_detection_candidate.dart';
import '../services/plate_recognition_service.dart';
import '../services/plate_repository.dart';
import '../services/database_service.dart';
import '../services/image_storage_service.dart';
import '../widgets/camera_overlay.dart';

class WalkScanScreen extends StatefulWidget {
  const WalkScanScreen({
    super.key,
    required this.recognitionService,
    required this.onOpenPlates,
  });

  final PlateRecognitionService recognitionService;
  final VoidCallback onOpenPlates;

  @override
  State<WalkScanScreen> createState() => _WalkScanScreenState();
}

class _WalkScanScreenState extends State<WalkScanScreen>
    with WidgetsBindingObserver {
  
  static const Duration _captureInterval = Duration(milliseconds: 1500);
  static const Duration _duplicateWindow = Duration(seconds: 30);
  static const int _maxPendingFrames = 2;
  static const double _minimumOcrConfidence = 0.95;

  CameraController? _controller;
  Timer? _captureTimer;
  final Queue<_CapturedFrame> _pendingFrames = Queue<_CapturedFrame>();

  bool _isLoading = true;
  bool _isInitializing = false;
  bool _isStarting = false;
  bool _isScanning = false;
  bool _isCapturingFrame = false;
  bool _isProcessing = false;
  bool _flashEnabled = false;

  int _consecutiveFailures = 0;
  int _scanSessionId = 0;
  int _capturedFrames = 0;
  int _processedFrames = 0;
  int _savedDetections = 0;
  int _detectedCandidates = 0;
  int _pendingOcrCount = 0;
  int _reviewCandidateCount = 0;
  int _droppedFrames = 0;
  int _ocrProgressDone = 0;
  int _ocrProgressTotal = 0;
  bool _isProcessingOcr = false;
  String _sessionId = '';

  String? _errorMessage;
  String _statusMessage = 'Câmera pronta';

  List<String> _recentPlates = [];
  List<PlateDetectionCandidate> _visibleDetections = [];
  Uint8List? _lastAnalyzedFrameBytes;
  Size? _lastAnalyzedFrameSize;
  DateTime? _lastFrameCapturedAt;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _initializeCamera();
    _refreshPendingCounts();
  }

  Future<void> _initializeCamera() async {
    if (_isInitializing) return;

    _isInitializing = true;

    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final cameras = await availableCameras();

      if (cameras.isEmpty) {
        throw Exception('Nenhuma câmera foi encontrada.');
      }

      final backCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        backCamera,
        ResolutionPreset.medium,
        enableAudio: false,
      );

      _controller = controller;

      await controller.initialize();

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _errorMessage = null;
        _statusMessage = 'Câmera pronta';
        _flashEnabled = false;
      });
    } on CameraException catch (error) {
      _controller = null;

      if (mounted) {
        setState(() {
          _errorMessage = error.code == 'CameraAccessDenied'
              ? 'Permissão da câmera foi negada. Ative o acesso à câmera nas configurações do app.'
              : 'Não foi possível inicializar a câmera: ${error.description ?? error.code}';
        });
      }
    } catch (error) {
      _controller = null;

      if (mounted) {
        setState(() {
          _errorMessage = error.toString();
        });
      }
    } finally {
      _isInitializing = false;

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _startScanning() async {
    if (_isStarting || _isScanning) return;

    if (!widget.recognitionService.isConfigured) {
      const message =
          'O endereço da API não foi configurado. Execute o Flutter com API_BASE_URL apontando para o computador.';
      if (mounted) setState(() => _statusMessage = message);
      _showMessage(message);
      return;
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      const message = 'A câmera ainda não está pronta. Tente novamente.';
      if (mounted) setState(() => _statusMessage = message);
      _showMessage(message);
      return;
    }

    setState(() {
      _isStarting = true;
      _statusMessage = 'Verificando a conexão com a API...';
    });

    try {
      final ready = await widget.recognitionService.checkHealth().timeout(
        const Duration(seconds: 10),
      );

      if (!mounted) return;
      if (!ready) {
        throw const RecognitionApiException(
          'A API respondeu, mas não confirmou que o reconhecimento está pronto.',
        );
      }

      final activeController = _controller;
      if (activeController == null || !activeController.value.isInitialized) {
        throw const RecognitionApiException(
          'A câmera foi interrompida antes do início da varredura.',
        );
      }

      _captureTimer?.cancel();
      _captureTimer = null;
      _consecutiveFailures = 0;
      await _discardPendingFrames();
      _scanSessionId++;
      _capturedFrames = 0;
      _processedFrames = 0;
      _savedDetections = 0;
      _detectedCandidates = 0;
      _droppedFrames = 0;
      _recentPlates = [];
      _sessionId = DateTime.now().microsecondsSinceEpoch.toString();
      _lastAnalyzedFrameBytes = null;
      _lastAnalyzedFrameSize = null;
      _lastFrameCapturedAt = null;

      setState(() {
        _isScanning = true;
        _visibleDetections = [];
        _statusMessage = 'Varredura iniciada. Capturando imagens...';
      });

      _captureTimer = Timer.periodic(
        _captureInterval,
        (_) => unawaited(_captureFrame()),
      );
      unawaited(_captureFrame());
    } on TimeoutException {
      const message =
          'A API não respondeu ao teste de conexão em até 10 segundos.';
      if (mounted) setState(() => _statusMessage = message);
      _showMessage(message);
    } catch (error) {
      final message = 'Não foi possível iniciar a varredura: $error';
      if (mounted) setState(() => _statusMessage = message);
      _showMessage(message);
      debugPrint('[ANPR] Failed to start continuous scanning: $error');
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  void _stopScanning() {
    _captureTimer?.cancel();
    _captureTimer = null;

    if (!mounted) {
      _isScanning = false;
      return;
    }

    setState(() {
      _isScanning = false;
      _statusMessage = _pendingFrames.isEmpty
          ? 'Coleta encerrada. As placas detectadas estão aguardando OCR.'
          : 'Coleta encerrada. Finalizando as imagens já capturadas...';
    });

    if (!_isProcessing && _pendingFrames.isNotEmpty) {
      unawaited(_processPendingFrames());
    }
  }

  Future<void> _toggleScanning() async {
    if (_isStarting) return;
    if (_isScanning) {
      _stopScanning();
      return;
    }
    await _startScanning();
  }

  Future<void> _captureFrame() async {
    if (!mounted || !_isScanning || _isCapturingFrame) return;

    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.isTakingPicture) {
      return;
    }

    _isCapturingFrame = true;
    final captureSessionId = _scanSessionId;
    File? capturedFile;

    try {
      final XFile capture = await controller.takePicture();
      capturedFile = File(capture.path);

      if (!mounted || !_isScanning || captureSessionId != _scanSessionId) {
        await _deleteTemporaryImage(capturedFile);
        return;
      }

      final frame = _CapturedFrame(
        imageFile: capturedFile,
        capturedAt: DateTime.now(),
        sessionId: captureSessionId,
      );
      capturedFile = null; // Ownership moves to the pending queue.

      _capturedFrames++;

      if (_pendingFrames.length >= _maxPendingFrames) {
        final outdatedFrame = _pendingFrames.removeFirst();
        _droppedFrames++;
        unawaited(_deleteTemporaryImage(outdatedFrame.imageFile));
      }

      _pendingFrames.addLast(frame);

      setState(() {
        _statusMessage = _isProcessing
            ? 'Nova imagem capturada. Aguardando análise...'
            : 'Imagem capturada. Iniciando análise...';
      });

      unawaited(_processPendingFrames());
    } catch (error, stackTrace) {
      debugPrint('[ANPR] Camera capture failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted && _isScanning) {
        setState(() {
          _consecutiveFailures++;
          _statusMessage = 'Falha ao capturar imagem: $error';
        });
      }
    } finally {
      if (capturedFile != null) {
        await _deleteTemporaryImage(capturedFile);
      }
      _isCapturingFrame = false;
    }
  }

  Future<void> _processPendingFrames() async {
    if (!mounted || _isProcessing || _pendingFrames.isEmpty) {
      return;
    }

    _isProcessing = true;

    try {
      while (mounted && _pendingFrames.isNotEmpty) {
        final frame = _pendingFrames.removeFirst();
        try {
          if (frame.sessionId == _scanSessionId) {
            await _processCapturedFrame(frame);
          }
        } catch (error, stackTrace) {
          _consecutiveFailures++;
          debugPrint('[ANPR] Frame processing failed: $error');
          debugPrintStack(stackTrace: stackTrace);
          if (mounted && frame.sessionId == _scanSessionId) {
            setState(() {
              _statusMessage =
                  'Falha ao localizar placas (tentativa $_consecutiveFailures): $error';
            });
          }
        } finally {
          await _deleteTemporaryImage(frame.imageFile);
        }
      }
    } finally {
      _isProcessing = false;
      if (mounted) {
        setState(() {});
      }
      if (mounted && _pendingFrames.isNotEmpty) {
        unawaited(_processPendingFrames());
      }
    }
  }

  Future<void> _processCapturedFrame(_CapturedFrame frame) async {
    if (!mounted || frame.sessionId != _scanSessionId) return;

    if (mounted) {
      setState(() {
        _statusMessage = 'Localizando placas na imagem...';
      });
    }

    final candidates = await widget.recognitionService.detect(
      frame.imageFile,
      fastMode: true,
    );

    if (!mounted || frame.sessionId != _scanSessionId) return;

    _consecutiveFailures = 0;
    _processedFrames++;

    if (candidates.isEmpty) {
      setState(() {
        _statusMessage =
            'Nenhuma placa localizada nesta captura. A coleta continuará.';
      });
      return;
    }

    final bytes = await frame.imageFile.readAsBytes();
    final imageSize = await _readImageSize(bytes);
    final storedImagePath = await ImageStorageService.instance.saveScanCapture(
      source: frame.imageFile,
      sessionId: _sessionId,
    );

    try {
      await DatabaseService.instance.insertScanCapture(
        sessionId: _sessionId,
        imagePath: storedImagePath,
        capturedAt: frame.capturedAt,
        candidates: candidates,
      );
    } catch (_) {
      await ImageStorageService.instance.deleteImages([storedImagePath]);
      rethrow;
    }

    if (!mounted || frame.sessionId != _scanSessionId) return;

    final pendingCount = await DatabaseService.instance
        .getPendingOcrCandidateCount();
    final reviewCount = await DatabaseService.instance
        .getReviewCandidateCount();

    setState(() {
      _detectedCandidates += candidates.length;
      _pendingOcrCount = pendingCount;
      _reviewCandidateCount = reviewCount;
      _lastAnalyzedFrameBytes = bytes;
      _lastAnalyzedFrameSize = imageSize;
      _lastFrameCapturedAt = frame.capturedAt;
      _visibleDetections = candidates;
      _statusMessage = candidates.length == 1
          ? '1 placa localizada e salva para reconhecimento posterior.'
          : '${candidates.length} placas localizadas e salvas para reconhecimento posterior.';
    });
  }

  Future<void> _refreshPendingCounts() async {
    try {
      final pending = await DatabaseService.instance
          .getPendingOcrCandidateCount();
      final review = await DatabaseService.instance.getReviewCandidateCount();
      if (!mounted) return;
      setState(() {
        _pendingOcrCount = pending;
        _reviewCandidateCount = review;
      });
    } catch (error) {
      debugPrint('[ANPR] Could not refresh pending OCR counters: $error');
    }
  }

  Future<void> _processCollectedPlates() async {
    if (_isScanning ||
        _isProcessingOcr ||
        _isProcessing ||
        _pendingFrames.isNotEmpty) {
      return;
    }

    final captures = await DatabaseService.instance.getPendingScanCaptures();
    final total = captures.fold<int>(
      0,
      (sum, capture) => sum + capture.candidates.length,
    );

    if (total == 0) {
      await _refreshPendingCounts();
      _showMessage('Não há placas aguardando reconhecimento.');
      return;
    }

    setState(() {
      _isProcessingOcr = true;
      _ocrProgressDone = 0;
      _ocrProgressTotal = total;
      _statusMessage = 'Iniciando reconhecimento das placas coletadas...';
    });

    var savedThisRun = 0;
    var reviewThisRun = 0;
    var failedCaptures = 0;

    try {
      for (final capture in captures) {
        if (!mounted) break;
        final imageFile = File(capture.imagePath);
        if (!await imageFile.exists()) {
          for (final candidate in capture.candidates) {
            await DatabaseService.instance.updatePlateCandidate(
              candidateId: candidate.id,
              status: 'error',
              errorMessage: 'A fotografia original não foi encontrada.',
            );
            _ocrProgressDone++;
          }
          failedCaptures++;
          await DatabaseService.instance.finalizeScanCapture(capture.id);
          continue;
        }

        Map<int, PlateRecognitionResult> results;
        try {
          final apiCandidates = capture.candidates
              .map(
                (candidate) => PlateDetectionCandidate(
                  candidateIndex: candidate.candidateIndex,
                  detectionConfidence: candidate.detectionConfidence,
                  boundingBox: candidate.boundingBox,
                ),
              )
              .toList(growable: false);
          results = await widget.recognitionService.recognizeCandidates(
            imageFile,
            apiCandidates,
          );
        } catch (error) {
          failedCaptures++;
          if (mounted) {
            setState(() {
              _statusMessage =
                  'Falha ao reconhecer uma captura. Os itens permanecem pendentes: $error';
            });
          }
      
          break;
        }

        for (final candidate in capture.candidates) {
          final result = results[candidate.candidateIndex];
          if (result == null) {
            await DatabaseService.instance.updatePlateCandidate(
              candidateId: candidate.id,
              status: 'error',
              errorMessage: 'A API não retornou resultado para este candidato.',
            );
            reviewThisRun++;
            _ocrProgressDone++;
            continue;
          }

          final plate = PlateRepository.normalizePlate(result.plate);
          final confidence = result.ocrConfidence ?? 0;
          final canSave =
              !result.isPlaceholder &&
              !result.ocrError &&
              result.validFormat &&
              !result.needsConfirmation &&
              confidence >= _minimumOcrConfidence &&
              PlateRepository.isValidPlate(plate);

          if (!canSave) {
            await DatabaseService.instance.updatePlateCandidate(
              candidateId: candidate.id,
              status: 'review',
              recognizedPlate: result.plate.isEmpty ? null : result.plate,
              ocrConfidence: result.ocrConfidence,
              errorMessage: result.ocrError ? 'Falha no OCR.' : null,
            );
            reviewThisRun++;
            _ocrProgressDone++;
            continue;
          }

          final detectionId = await PlateRepository.instance.registerDetection(
            plate: plate,
            imageFile: imageFile,
            confidence: confidence,
            confidenceType: 'ocr',
            source: 'Mapeamento contínuo',
            deduplicateWithin: _duplicateWindow,
            plateCropBytes: result.plateCropBytes,
            boundingBox: candidate.boundingBox,
            capturedAt: capture.capturedAt,
          );

          if (detectionId == null) {
            await DatabaseService.instance.updatePlateCandidate(
              candidateId: candidate.id,
              status: 'duplicate',
              recognizedPlate: plate,
              ocrConfidence: confidence,
            );
          } else {
            await DatabaseService.instance.updatePlateCandidate(
              candidateId: candidate.id,
              status: 'saved',
              recognizedPlate: plate,
              ocrConfidence: confidence,
            );
            savedThisRun++;
            _recentPlates.remove(plate);
            _recentPlates.insert(0, plate);
            if (_recentPlates.length > 5) {
              _recentPlates = _recentPlates.take(5).toList();
            }
          }
          _ocrProgressDone++;
          if (mounted) {
            setState(() {
              _savedDetections += detectionId == null ? 0 : 1;
              _statusMessage =
                  'Reconhecendo placas coletadas: $_ocrProgressDone de $_ocrProgressTotal.';
            });
          }
        }

        final disposablePath = await DatabaseService.instance
            .finalizeScanCapture(capture.id);
        if (disposablePath != null) {
          await ImageStorageService.instance.deleteImages([disposablePath]);
        }
      }

      await _refreshPendingCounts();
      if (mounted) {
        setState(() {
          _statusMessage = failedCaptures > 0
              ? 'Processamento interrompido. Algumas capturas continuam pendentes.'
              : 'Reconhecimento concluído: $savedThisRun placas salvas e $reviewThisRun para revisão.';
        });
      }
    } catch (error, stackTrace) {
      debugPrint('[ANPR] Deferred OCR processing failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() {
          _statusMessage = 'Erro ao processar as placas coletadas: $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingOcr = false;
        });
      }
      await _refreshPendingCounts();
    }
  }

  Future<void> _discardPendingFrames() async {
    while (_pendingFrames.isNotEmpty) {
      final frame = _pendingFrames.removeFirst();
      await _deleteTemporaryImage(frame.imageFile);
    }
  }

  Future<void> _deleteTemporaryImage(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      debugPrint('[ANPR] Temporary image cleanup failed: $error');
    }
  }

  Future<Size> _readImageSize(Uint8List bytes) async {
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

  String _formatCaptureTime(DateTime date) {
    final local = date.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final second = local.second.toString().padLeft(2, '0');
    return '$hour:$minute:$second';
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;

    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    try {
      final newMode = _flashEnabled ? FlashMode.off : FlashMode.torch;

      await controller.setFlashMode(newMode);

      if (!mounted) return;

      setState(() {
        _flashEnabled = !_flashEnabled;
      });
      // ignore: unused_catch_clause
    } on CameraException catch (error) {
      _showMessage('Não foi possível alterar o modo do flash.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _captureTimer?.cancel();
      _captureTimer = null;
      _scanSessionId++;
      _isScanning = false;
      unawaited(_discardPendingFrames());
      _visibleDetections = [];
      _lastAnalyzedFrameBytes = null;
      _lastAnalyzedFrameSize = null;
      _lastFrameCapturedAt = null;

      final controller = _controller;
      _controller = null;

      if (controller != null) {
        unawaited(controller.dispose());
      }

      _flashEnabled = false;
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_initializeCamera());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _captureTimer?.cancel();
    _captureTimer = null;
    _scanSessionId++;
    unawaited(_discardPendingFrames());

    final controller = _controller;
    _controller = null;

    if (controller != null) {
      unawaited(controller.dispose());
    }

    super.dispose();
  }

  Widget _buildCameraPreview() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.camera_alt_outlined,
                color: Colors.white,
                size: 55,
              ),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _initializeCamera,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      );
    }

    final controller = _controller;

    if (controller == null || !controller.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreview(controller),

        _buildFloatingLastFramePreview(),

        Positioned(
          top: 16,
          left: 16,
          right: 16,
          child: Row(
            children: [
              Icon(
                _isScanning ? Icons.circle : Icons.pause_circle_outline,
                color: _isScanning ? Colors.greenAccent : Colors.white,
                size: 13,
              ),
              const SizedBox(width: 7),
              Text(
                _isScanning ? 'VARREDURA ATIVA' : 'CÂMERA PRONTA',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),

        Positioned(
          bottom: 18,
          left: 18,
          right: 18,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _isScanning
                  ? 'Movimente a câmera lentamente e mantenha-a apontada para as placas dos veículos.'
                  : 'Inicie a varredura quando estiver pronto para mapear as placas ao redor.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ),

        if (_isProcessing)
          const Positioned(
            top: 45,
            right: 18,
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFloatingLastFramePreview() {
    final bytes = _lastAnalyzedFrameBytes;
    final imageSize = _lastAnalyzedFrameSize;
    final capturedAt = _lastFrameCapturedAt;
    final boxes = _visibleDetections
        .map((result) => result.boundingBox)
        .whereType<PlateBoundingBox>()
        .toList(growable: false);

    if (bytes == null || imageSize == null || boxes.isEmpty) {
      return const SizedBox.shrink();
    }

    return Positioned(
      top: 48,
      right: 12,
      child: GestureDetector(
        onTap: _showLastFrameDialog,
        child: Container(
          width: 126,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 118,
                  height: 66,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(color: Colors.black),
                      Image.memory(bytes, fit: BoxFit.contain),
                      CameraOverlay(
                        boundingBoxes: boxes,
                        sourceImageSize: imageSize,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                capturedAt == null
                    ? 'Última detecção'
                    : 'Detectada • ${_formatCaptureTime(capturedAt)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLastFrameDialog() async {
    final bytes = _lastAnalyzedFrameBytes;
    final imageSize = _lastAnalyzedFrameSize;
    final capturedAt = _lastFrameCapturedAt;
    final boxes = _visibleDetections
        .map((result) => result.boundingBox)
        .whereType<PlateBoundingBox>()
        .toList(growable: false);

    if (bytes == null || imageSize == null || boxes.isEmpty) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: const Color(0xFF101820),
          insetPadding: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Última imagem com placa detectada',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (capturedAt != null)
                      Text(
                        _formatCaptureTime(capturedAt),
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
                Container(
                  height: MediaQuery.of(context).size.height * 0.55,
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 5,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(bytes, fit: BoxFit.contain),
                        CameraOverlay(
                          boundingBoxes: boxes,
                          sourceImageSize: imageSize,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'A imagem permanece no tamanho original. Amplie com dois dedos para conferir as placas.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white60, fontSize: 11),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusPanel() {
    final isConfigured = widget.recognitionService.isConfigured;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      color: const Color(0xFF101820),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildCounter('Capturadas', _capturedFrames.toString()),
              ),
              Expanded(
                child: _buildCounter('Analisadas', _processedFrames.toString()),
              ),
              Expanded(
                child: _buildCounter(
                  'Placas detectadas',
                  _detectedCandidates.toString(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _statusMessage,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            'Capturas aguardando YOLO: ${_pendingFrames.length}/$_maxPendingFrames • Descartadas: $_droppedFrames',
            style: const TextStyle(color: Colors.white54, fontSize: 10),
          ),
          const SizedBox(height: 4),
          Text(
            'Placas aguardando OCR: $_pendingOcrCount • Para revisão: $_reviewCandidateCount',
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          if (_savedDetections > 0) ...[
            const SizedBox(height: 3),
            Text(
              'Placas salvas nesta sessão: $_savedDetections',
              style: const TextStyle(color: Colors.greenAccent, fontSize: 11),
            ),
          ],
          if (!isConfigured) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
              ),
              child: const Text(
                'Endereço da API não configurado. Execute o Flutter com --dart-define=API_BASE_URL=http://IP_DO_COMPUTADOR:8000.',
                style: TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
          ],
          if (isConfigured) ...[
            const SizedBox(height: 4),
            Text(
              'Servidor: ${ApiConfig.normalizedBaseUrl}',
              style: const TextStyle(color: Colors.white38, fontSize: 10),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed:
                _isLoading ||
                    _isStarting ||
                    (!_isScanning &&
                        (_isProcessing ||
                            _isProcessingOcr ||
                            _pendingFrames.isNotEmpty))
                ? null
                : _toggleScanning,
            style: FilledButton.styleFrom(
              backgroundColor: _isScanning
                  ? Colors.red.shade700
                  : const Color(0xFF16A34A),
              minimumSize: const Size.fromHeight(48),
            ),
            icon: _isStarting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(_isScanning ? Icons.stop : Icons.play_arrow),
            label: Text(
              _isStarting
                  ? 'Verificando conexão...'
                  : _isScanning
                  ? 'Parar varredura contínua'
                  : 'Iniciar varredura contínua',
            ),
          ),
          if (!_isScanning && _pendingOcrCount > 0) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed:
                  _isProcessingOcr || _isProcessing || _pendingFrames.isNotEmpty
                  ? null
                  : _processCollectedPlates,
              icon: _isProcessingOcr
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.text_snippet_outlined),
              label: Text(
                _isProcessingOcr
                    ? 'Reconhecendo placas ($_ocrProgressDone/$_ocrProgressTotal)...'
                    : 'Processar $_pendingOcrCount placas coletadas',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF174A72),
                minimumSize: const Size.fromHeight(46),
              ),
            ),
          ],
          if (_isProcessingOcr) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: _ocrProgressTotal == 0
                  ? null
                  : _ocrProgressDone / _ocrProgressTotal,
              backgroundColor: Colors.white12,
              color: Colors.lightBlueAccent,
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Captura a cada ${(_captureInterval.inMilliseconds / 1000).toStringAsFixed(1)} s • YOLO detecta durante a caminhada • OCR somente após encerrar',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white54, fontSize: 10),
          ),
          if (_recentPlates.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Placas mapeadas recentemente',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 4),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _recentPlates
                    .map(
                      (plate) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(plate),
                          backgroundColor: const Color(0xFF263747),
                          labelStyle: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCounter(String title, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 21,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          title,
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101820),

      appBar: AppBar(
        backgroundColor: const Color(0xFF101820),
        foregroundColor: Colors.white,
        title: const Text('Mapeamento contínuo'),
        actions: [
          if (_savedDetections > 0 || _detectedCandidates > 0)
            IconButton(
              tooltip: 'Ver placas mapeadas',
              onPressed: () {
                _stopScanning();
                widget.onOpenPlates();
              },
              icon: const Icon(Icons.directions_car_outlined),
            ),
          IconButton(
            onPressed: _toggleFlash,
            tooltip: _flashEnabled ? 'Desativar flash' : 'Ativar flash',
            icon: Icon(_flashEnabled ? Icons.flash_on : Icons.flash_off),
          ),
        ],
      ),

      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildCameraPreview()),

            _buildStatusPanel(),
          ],
        ),
      ),
    );
  }
}

class _CapturedFrame {
  const _CapturedFrame({
    required this.imageFile,
    required this.capturedAt,
    required this.sessionId,
  });

  final File imageFile;
  final DateTime capturedAt;
  final int sessionId;
}
