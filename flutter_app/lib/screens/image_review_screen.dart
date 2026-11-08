import 'dart:io';

import 'package:flutter/material.dart';

class ImageReviewScreen extends StatelessWidget {
  const ImageReviewScreen({
    super.key,
    required this.imageFile,
    required this.origin,
  });

  final File imageFile;
  final String origin;

  void _showIntegrationMessage(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Imagem carregada. A integração com a API Python '
          'será implementada na próxima etapa.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pré-visualização')),

      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Confira a imagem',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 8),

              Text(
                'Origem: $origin',
                style: const TextStyle(color: Colors.grey),
              ),

              const SizedBox(height: 20),

              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(18),
                  ),

                  clipBehavior: Clip.antiAlias,

                  child: Image.file(
                    imageFile,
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
                ),
              ),

              const SizedBox(height: 20),

              FilledButton.icon(
                onPressed: () {
                  _showIntegrationMessage(context);
                },

                icon: const Icon(Icons.document_scanner),

                label: const Text('Preparar para reconhecimento'),

                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
              ),

              const SizedBox(height: 10),

              OutlinedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },

                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),

                child: const Text('Voltar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
