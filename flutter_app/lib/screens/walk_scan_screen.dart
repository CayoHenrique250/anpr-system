import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../models/plate_recognition_result.dart';
import '../services/plate_recognition_service.dart';
import '../services/plate_repository.dart';
import '../widgets/camera_overlay.dart';

class WalkScanScreen extends StatefulWidget {
  const WalkScanScreen({super.key, required this.recognitionService});

  final PlateRecognitionService recognitionService;

  @override
  State<WalkScanScreen> createState() => _WalkScanScreenState();
}

class _WalkScanScreenState extends State<WalkScanScreen>
    with WidgetsBindingObserver {
  static const Duration _scanInterval = Duration(seconds: 2);
  static const Duration _duplicateWindow = Duration(seconds: 30);

  static const double _minimumOcrConfidence = 0.90;

  CameraController? _controller;

  Timer? _scanTimer;

  bool _isLoading = true;
  bool _isInitializing = false;
  bool _isScanning = false;
  bool _isProcessing = false;
  bool _flashEnabled = false;

  String? _errorMessage;

  String _statusMessage = 'Câmera pronta';

  int _processedFrames = 0;
  int _savedDetections = 0;

  List<String> _recentPlates = [];

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _initializeCamera();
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

  void _startScanning() {
    if (!widget.recognitionService.isConfigured) {
      _showMessage(
        'A API de reconhecimento em Python ainda não foi configurada.',
      );
      return;
    }

    final controller = _controller;

    if (controller == null || !controller.value.isInitialized) {
      _showMessage('A câmera não está pronta.');
      return;
    }

    setState(() {
      _isScanning = true;
      _statusMessage = 'Varredura contínua iniciada';
    });

    _scanTimer?.cancel();

    _scanTimer = Timer.periodic(_scanInterval, (_) => _processFrame());

    unawaited(_processFrame());
  }

  void _stopScanning() {
    _scanTimer?.cancel();
    _scanTimer = null;

    if (!mounted) {
      _isScanning = false;
      return;
    }

    setState(() {
      _isScanning = false;
      _statusMessage = 'Varredura pausada';
    });
  }

  Future<void> _toggleScanning() async {
    if (_isScanning) {
      _stopScanning();
    } else {
      _startScanning();
    }
  }

  Future<void> _processFrame() async {
    if (!_isScanning || _isProcessing) return;

    final controller = _controller;

    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.isTakingPicture) {
      return;
    }

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Capturando e analisando imagem...';
    });

    File? temporaryImage;

    try {
      final XFile captured = await controller.takePicture();

      temporaryImage = File(captured.path);

      if (!_isScanning || !mounted) return;

      final List<PlateRecognitionResult> results = await widget
          .recognitionService
          .recognize(temporaryImage);

      if (!mounted || !_isScanning) return;

      _processedFrames++;

      if (results.isEmpty) {
        setState(() {
          _statusMessage =
              'Nenhuma placa identificada. Movimente a câmera lentamente e mantenha os veículos no enquadramento.';
        });

        return;
      }

      int saved = 0;
      int duplicates = 0;
      int uncertain = 0;
      int invalid = 0;
      int placeholders = 0;

      final List<String> newlySaved = [];

      for (final result in results) {
        if (!mounted || !_isScanning) break;

        final plate = PlateRepository.normalizePlate(result.plate);

        if (!PlateRepository.isValidPlate(plate)) {
          invalid++;
          continue;
        }

        // The current backend only detects plate regions and returns a
        // placeholder text. Never save it as an automatic recognition.
        if (result.isPlaceholder) {
          placeholders++;
          continue;
        }

        if (!result.canBeRegisteredAutomatically ||
            result.ocrConfidence == null ||
            result.ocrConfidence! < _minimumOcrConfidence) {
          uncertain++;
          continue;
        }

        final detectionId = await PlateRepository.instance.registerDetection(
          plate: plate,
          imageFile: temporaryImage,
          confidence: result.ocrConfidence!,
          confidenceType: 'ocr',
          source: 'Mapeamento contínuo',
          deduplicateWithin: _duplicateWindow,
        );

        if (detectionId == null) {
          duplicates++;
          continue;
        }

        saved++;
        newlySaved.add(plate);
      }

      if (!mounted || !_isScanning) return;

      setState(() {
        _savedDetections += saved;

        for (final plate in newlySaved.reversed) {
          _recentPlates.remove(plate);
          _recentPlates.insert(0, plate);
        }

        if (_recentPlates.length > 5) {
          _recentPlates = _recentPlates.take(5).toList();
        }

        if (saved > 0) {
          _statusMessage = saved == 1
              ? '1 nova detecção foi salva.'
              : '$saved novas detecções foram salvas.';
        } else if (placeholders > 0) {
          _statusMessage =
              'A API localizou regiões de placas, mas o OCR ainda não está integrado. Nenhum texto demonstrativo foi salvo.';
        } else if (uncertain > 0) {
          _statusMessage = uncertain == 1
              ? '1 leitura precisa de conferência manual e não foi salva.'
              : '$uncertain leituras precisam de conferência manual e não foram salvas.';
        } else if (duplicates > 0) {
          _statusMessage =
              'As placas já mapeadas recentemente foram ignoradas.';
        } else if (invalid > 0) {
          _statusMessage =
              'O texto reconhecido não corresponde a um formato válido de placa brasileira.';
        } else {
          _statusMessage = 'Nenhuma nova placa foi registrada.';
        }
      });
    } catch (error) {
      if (mounted && _isScanning) {
        setState(() {
          _statusMessage =
              'Não foi possível processar a imagem. Verifique a conexão com a API.';
        });
      }
    } finally {
      if (temporaryImage != null) {
        try {
          if (await temporaryImage.exists()) {
            await temporaryImage.delete();
          }
        } on FileSystemException catch (error) {
          debugPrint('Temporary image cleanup failed: $error');
        }
      }

      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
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
      _scanTimer?.cancel();
      _scanTimer = null;

      _isScanning = false;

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

    _scanTimer?.cancel();
    _scanTimer = null;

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

        const CameraOverlay(),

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

  Widget _buildStatusPanel() {
    final isConfigured = widget.recognitionService.isConfigured;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      color: const Color(0xFF101820),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildCounter('Imagens analisadas', _processedFrames.toString()),
              _buildCounter('Novas detecções', _savedDetections.toString()),
            ],
          ),

          const SizedBox(height: 16),

          Text(
            _statusMessage,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),

          if (!isConfigured) ...[
            const SizedBox(height: 14),

            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.orangeAccent),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'API de reconhecimento não conectada. '
                      'A identificação automática será habilitada após a integração.',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          FilledButton.icon(
            onPressed: !isConfigured ? null : _toggleScanning,

            style: FilledButton.styleFrom(
              backgroundColor: _isScanning
                  ? Colors.red.shade700
                  : const Color(0xFF16A34A),
              minimumSize: const Size.fromHeight(52),
            ),

            icon: Icon(_isScanning ? Icons.stop : Icons.play_arrow),

            label: Text(
              _isScanning
                  ? 'Parar varredura contínua'
                  : 'Iniciar varredura contínua',
            ),
          ),

          const SizedBox(height: 10),

          Text(
            'Intervalo entre capturas: 2 segundos • '
            'Tempo para evitar duplicações: 30 segundos',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),

          if (_recentPlates.isNotEmpty) ...[
            const SizedBox(height: 18),

            const Text(
              'Placas mapeadas recentemente',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 10),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _recentPlates
                  .map(
                    (plate) => Chip(
                      label: Text(plate),
                      backgroundColor: const Color(0xFF263747),
                      labelStyle: const TextStyle(color: Colors.white),
                    ),
                  )
                  .toList(),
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
            fontSize: 24,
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
