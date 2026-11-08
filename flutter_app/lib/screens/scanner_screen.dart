import 'package:flutter/material.dart';

class ScannerScreen extends StatelessWidget {
  const ScannerScreen({
    super.key,
    required this.onOpenSingleCapture,
    required this.onOpenWalkScan,
  });

  final VoidCallback onOpenSingleCapture;
  final VoidCallback onOpenWalkScan;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Scanner de placas',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),

      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Escolha o modo de reconhecimento',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 8),

          const Text(
            'Selecione como deseja identificar e mapear '
            'as placas dos veículos.',
            style: TextStyle(color: Color(0xFF667085), height: 1.5),
          ),

          const SizedBox(height: 28),

          _ScannerModeCard(
            icon: Icons.camera_alt_outlined,
            title: 'Captura individual',
            description:
                'Aponte a câmera para uma placa e capture '
                'uma fotografia para reconhecimento.',

            color: const Color(0xFF174A72),

            onTap: onOpenSingleCapture,
          ),

          const SizedBox(height: 16),

          _ScannerModeCard(
            icon: Icons.directions_walk_outlined,
            title: 'Mapeamento contínuo',
            description:
                'Mantenha a câmera ativa enquanto percorre '
                'o ambiente. O sistema procurará placas '
                'automaticamente.',

            color: Colors.deepPurple,

            onTap: onOpenWalkScan,
          ),

          const SizedBox(height: 24),

          Card(
            elevation: 0,
            color: const Color(0xFFEFF4F8),

            child: const Padding(
              padding: EdgeInsets.all(16),

              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Color(0xFF174A72)),

                  SizedBox(width: 12),

                  Expanded(
                    child: Text(
                      'O mapeamento contínuo utiliza a câmera '
                      'para capturar imagens periodicamente. '
                      'O reconhecimento automático depende '
                      'da conexão com o serviço Python.',
                      style: TextStyle(
                        color: Color(0xFF455468),
                        height: 1.5,
                        fontSize: 13,
                      ),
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

class _ScannerModeCard extends StatelessWidget {
  const _ScannerModeCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,

      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE5EAF0)),
      ),

      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),

        child: Padding(
          padding: const EdgeInsets.all(20),

          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,

                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                ),

                child: Icon(icon, color: color, size: 30),
              ),

              const SizedBox(width: 16),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 7),

                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF667085),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
