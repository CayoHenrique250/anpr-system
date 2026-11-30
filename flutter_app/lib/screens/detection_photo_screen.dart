import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/detection.dart';
import '../models/plate.dart';
import '../widgets/camera_overlay.dart';

class DetectionPhotoScreen extends StatelessWidget {
  const DetectionPhotoScreen({
    super.key,
    required this.plate,
    required this.detection,
  });

  final Plate plate;
  final Detection detection;

  Future<Size> _readImageSize(File file) async {
    final bytes = await file.readAsBytes();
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

  Widget _buildZoomablePhoto({
    required String title,
    required File file,
    bool showPlateBoundingBox = false,
  }) {
    if (!file.existsSync()) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Esta imagem não está mais disponível no dispositivo.'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 10),
        FutureBuilder<Size>(
          future: _readImageSize(file),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const SizedBox(
                height: 180,
                child: Center(
                  child: Text('Não foi possível carregar a imagem.'),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const SizedBox(
                height: 180,
                child: Center(child: CircularProgressIndicator()),
              );
            }

            return Container(
              height: 320,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(14),
              ),
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                panEnabled: true,
                child: SizedBox.expand(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.file(file, fit: BoxFit.contain),
                      if (showPlateBoundingBox && detection.boundingBox != null)
                        CameraOverlay(
                          boundingBoxes: [detection.boundingBox!],
                          sourceImageSize: snapshot.data!,
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        const Text(
          'Amplie com dois dedos para conferir os detalhes.',
          style: TextStyle(color: Color(0xFF667085), fontSize: 12),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final originalFile = File(detection.imagePath);
    final cropPath = detection.plateCropPath;
    final cropFile = cropPath == null ? null : File(cropPath);

    return Scaffold(
      appBar: AppBar(title: Text('Captura ${plate.plate}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF4F8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.directions_car, color: Color(0xFF174A72)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Placa ${plate.plate} • ${detection.source}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _buildZoomablePhoto(
              title: 'Fotografia completa',
              file: originalFile,
              showPlateBoundingBox: true,
            ),
            if (cropFile != null && cropFile.existsSync()) ...[
              const SizedBox(height: 26),
              _buildZoomablePhoto(
                title: 'Recorte da placa reconhecida',
                file: cropFile,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
