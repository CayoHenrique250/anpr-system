import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'image_review_screen.dart';
import '../services/plate_recognition_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenScanner,
    required this.onOpenWalkScan,
    required this.onOpenPlates,
    required this.recognitionService,
  });

  final PlateRecognitionService recognitionService;
  final VoidCallback onOpenPlates;
  final VoidCallback onOpenScanner;
  final VoidCallback onOpenWalkScan;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ImagePicker _picker = ImagePicker();

  bool _isImporting = false;

  Future<void> _importImage() async {
    if (_isImporting) return;

    setState(() {
      _isImporting = true;
    });

    try {
      final XFile? selectedImage = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );

      if (selectedImage == null || !mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ImageReviewScreen(
            imageFile: File(selectedImage.path),
            origin: 'Galeria',
            recognitionService: widget.recognitionService,
            onOpenPlates: widget.onOpenPlates,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível importar a imagem: $error')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isImporting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.directions_car_filled, color: Color(0xFF174A72)),
            SizedBox(width: 10),
            Text('ANPR Mobile', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      ),

      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF174A72),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.document_scanner, color: Colors.white, size: 38),

                SizedBox(height: 18),

                Text(
                  'Reconhecimento de placas veiculares',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                SizedBox(height: 10),

                Text(
                  'Capture ou importe fotografias para '
                  'identificar e mapear placas automotivas.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          const Text(
            'Começar reconhecimento',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 14),

          _ActionCard(
            icon: Icons.camera_alt_outlined,
            title: 'Abrir câmera',
            description: 'Fotografe diretamente a placa de um veículo.',
            color: colorScheme.primary,
            onTap: widget.onOpenScanner,
          ),

          const SizedBox(height: 12),

          _ActionCard(
            icon: Icons.photo_library_outlined,
            title: 'Importar fotografia',
            description: 'Selecione uma imagem armazenada no celular.',
            color: Colors.teal,
            onTap: _isImporting ? null : _importImage,
            isLoading: _isImporting,
          ),

          const SizedBox(height: 12),

          _ActionCard(
            icon: Icons.directions_walk_outlined,
            title: 'Mapeamento contínuo',
            description:
                'Mantenha a câmera ativa enquanto percorre o ambiente, '
                'identificando placas automaticamente.',
            color: Colors.deepPurple,
            onTap: widget.onOpenWalkScan,
          ),

          const SizedBox(height: 28),

          const Text(
            'Sobre o aplicativo',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 10),

          Card(
            elevation: 0,
            color: Colors.white,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Color(0xFF174A72), size: 26),

                  SizedBox(width: 12),

                  Expanded(
                    child: Text(
                      'O reconhecimento será realizado por '
                      'um serviço de inteligência artificial '
                      'desenvolvido em Python.',
                      style: TextStyle(height: 1.5, color: Color(0xFF455468)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
    required this.onTap,
    this.isLoading = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color color;
  final VoidCallback? onTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EAF0)),
      ),

      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,

        child: Padding(
          padding: const EdgeInsets.all(18),

          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                ),

                child: isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(icon, color: color, size: 27),
              ),

              const SizedBox(width: 15),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 5),

                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF667085),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
