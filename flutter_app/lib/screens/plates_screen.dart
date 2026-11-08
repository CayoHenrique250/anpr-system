import 'package:flutter/material.dart';

class PlatesScreen extends StatelessWidget {
  const PlatesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Placas mapeadas',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),

      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(30),

          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F0F7),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: const Icon(
                  Icons.directions_car_outlined,
                  color: Color(0xFF174A72),
                  size: 55,
                ),
              ),

              const SizedBox(height: 24),

              const Text(
                'Nenhuma placa registrada',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 10),

              const Text(
                'As placas identificadas serão exibidas '
                'nesta área, juntamente com suas fotografias '
                'e informações de captura.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF667085), height: 1.5),
              ),

              const SizedBox(height: 24),

              OutlinedButton.icon(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Utilize a aba Scanner para capturar uma placa.',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.document_scanner),
                label: const Text('Ir para o scanner'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
