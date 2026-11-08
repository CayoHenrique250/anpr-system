import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/plate_repository.dart';

class ImageReviewScreen extends StatefulWidget {
  const ImageReviewScreen({
    super.key,
    required this.imageFile,
    required this.origin,
  });

  final File imageFile;
  final String origin;

  @override
  State<ImageReviewScreen> createState() => _ImageReviewScreenState();
}

class _ImageReviewScreenState extends State<ImageReviewScreen> {
  bool _isSaving = false;

  Future<void> _simulateRecognition() async {
    if (_isSaving) return;

    setState(() {
      _isSaving = true;
    });

    try {
      await PlateRepository.instance.registerDetection(
        plate: 'ABC1D23',
        imageFile: widget.imageFile,
        confidence: 0.96,
        source: widget.origin,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Detecção de teste salva com sucesso!')),
      );

      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao salvar detecção: $error')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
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
                'Origem: ${widget.origin}',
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
                ),
              ),

              const SizedBox(height: 20),

              FilledButton.icon(
                onPressed: _isSaving
                    ? null
                    : () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'A API Python ainda não está integrada.',
                            ),
                          ),
                        );
                      },

                icon: const Icon(Icons.document_scanner),

                label: const Text('Reconhecer placa'),

                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
              ),

              if (kDebugMode) ...[
                const SizedBox(height: 12),

                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _simulateRecognition,

                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bug_report_outlined),

                  label: Text(
                    _isSaving ? 'Salvando...' : 'Teste: simular placa ABC1D23',
                  ),

                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                ),
              ],

              const SizedBox(height: 10),

              OutlinedButton(
                onPressed: _isSaving ? null : () => Navigator.of(context).pop(),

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
