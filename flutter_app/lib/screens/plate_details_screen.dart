import 'dart:io';

import 'package:flutter/material.dart';

import '../models/detection.dart';
import '../models/plate.dart';
import '../services/database_service.dart';
import '../services/plate_repository.dart';
import 'detection_photo_screen.dart';

class PlateDetailsScreen extends StatefulWidget {
  const PlateDetailsScreen({super.key, required this.plate});

  final Plate plate;

  @override
  State<PlateDetailsScreen> createState() => _PlateDetailsScreenState();
}

class _PlateDetailsScreenState extends State<PlateDetailsScreen> {
  late Future<List<Detection>> _detectionsFuture;

  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    _loadDetections();
  }

  void _loadDetections() {
    _detectionsFuture = DatabaseService.instance.getDetections(widget.plate.id);
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();

    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year;

    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');

    return '$day/$month/$year às $hour:$minute';
  }

  Future<void> _deletePlate() async {
    final confirm = await showDialog<bool>(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Excluir placa?'),

          content: const Text(
            'Essa ação removerá o cadastro, todas as detecções '
            'e as fotografias armazenadas desta placa. '
            'Essa operação não poderá ser desfeita.',
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Cancelar'),
            ),

            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Excluir'),
            ),
          ],
        );
      },
    );

    if (confirm != true || !mounted) return;

    setState(() {
      _isDeleting = true;
    });

    try {
      await PlateRepository.instance.deletePlate(widget.plate.id);

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erro ao excluir placa: $error')));
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
      }
    }
  }

  Widget _buildInformation({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),

      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF174A72), size: 22),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),

                const SizedBox(height: 3),

                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openDetectionPhoto(Detection detection) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            DetectionPhotoScreen(plate: widget.plate, detection: detection),
      ),
    );
  }

  Widget _buildDetectionCard(Detection detection) {
   
    final imageFile = File(detection.imagePath);
    final cropPath = detection.plateCropPath;
    final cropFile = cropPath == null ? null : File(cropPath);

    return Card(
      elevation: 0,
      color: Colors.white,

      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: Color(0xFFE5EAF0)),
      ),

      child: Padding(
        padding: const EdgeInsets.all(12),

        child: Row(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: imageFile.existsSync()
                  ? () => _openDetectionPhoto(detection)
                  : null,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 95,
                  height: 85,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      imageFile.existsSync()
                          ? Image.file(
                              imageFile,
                              fit: BoxFit.cover,
                              errorBuilder: (_, error, stackTrace) {
                                return const Icon(Icons.broken_image);
                              },
                            )
                          : Container(
                              color: Colors.grey.shade200,
                              child: const Icon(
                                Icons.image_not_supported_outlined,
                              ),
                            ),
                      if (cropFile != null && cropFile.existsSync())
                        Positioned(
                          left: 4,
                          bottom: 4,
                          child: Container(
                            width: 48,
                            height: 25,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: const Color(0xFF4ADE80),
                              ),
                            ),
                            child: Image.file(cropFile, fit: BoxFit.contain),
                          ),
                        ),
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.zoom_in,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatDate(detection.capturedAt),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 7),

                  Text(
                    detection.confidenceType == 'manual'
                        ? 'Placa confirmada manualmente'
                        : '${detection.confidenceType == 'ocr' ? 'Confiança do OCR' : 'Confiança da localização'}: ${(detection.confidence * 100).toStringAsFixed(1)}%',
                    style: const TextStyle(color: Color(0xFF667085)),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    'Origem: ${detection.source}',
                    style: const TextStyle(color: Color(0xFF667085)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plate = widget.plate;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes da placa'),

        actions: [
          IconButton(
            onPressed: _isDeleting ? null : _deletePlate,
            tooltip: 'Excluir placa',
            icon: const Icon(Icons.delete_outline, color: Colors.red),
          ),
        ],
      ),

      body: FutureBuilder<List<Detection>>(
        future: _detectionsFuture,

        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return const Center(
              child: Text('Não foi possível carregar o histórico.'),
            );
          }

          final detections = snapshot.data ?? [];

          return ListView(
            padding: const EdgeInsets.all(20),

            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),

                decoration: BoxDecoration(
                  color: const Color(0xFF174A72),
                  borderRadius: BorderRadius.circular(18),
                ),

                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PLACA IDENTIFICADA',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        letterSpacing: 1,
                      ),
                    ),

                    const SizedBox(height: 12),

                    Text(
                      plate.plate,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 3,
                      ),
                    ),

                    const SizedBox(height: 14),

                    Text(
                      '${plate.totalDetections} detecção(ões)',
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              const Text(
                'Informações',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
              ),

              const SizedBox(height: 16),

              _buildInformation(
                icon: Icons.calendar_today_outlined,
                title: 'Primeira identificação',
                value: _formatDate(plate.firstSeen),
              ),

              _buildInformation(
                icon: Icons.update,
                title: 'Última identificação',
                value: _formatDate(plate.lastSeen),
              ),

              const SizedBox(height: 14),

              const Text(
                'Histórico de capturas',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
              ),

              const SizedBox(height: 14),

              if (detections.isEmpty)
                const Text('Nenhuma fotografia disponível.'),

              ...detections.map(
                (detection) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildDetectionCard(detection),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
