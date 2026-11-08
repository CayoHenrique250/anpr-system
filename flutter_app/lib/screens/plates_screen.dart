import 'dart:io';

import 'package:flutter/material.dart';

import '../models/plate.dart';
import '../services/database_service.dart';
import 'plate_details_screen.dart';

class PlatesScreen extends StatefulWidget {
  const PlatesScreen({super.key});

  @override
  State<PlatesScreen> createState() => _PlatesScreenState();
}

class _PlatesScreenState extends State<PlatesScreen> {
  final TextEditingController _searchController = TextEditingController();

  Future<List<Plate>>? _platesFuture;

  @override
  void initState() {
    super.initState();
    _reloadPlates();
  }

  void _reloadPlates() {
    _platesFuture = DatabaseService.instance.getPlates(
      search: _searchController.text,
    );
  }

  Future<void> _refresh() async {
    setState(_reloadPlates);

    await _platesFuture;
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

  Future<void> _openDetails(Plate plate) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => PlateDetailsScreen(plate: plate)));

    if (!mounted) return;

    _refresh();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Placas mapeadas',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),

        actions: [
          IconButton(
            onPressed: _refresh,
            tooltip: 'Atualizar',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: FutureBuilder<List<Plate>>(
        future: _platesFuture,

        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.red,
                    ),

                    const SizedBox(height: 12),

                    const Text(
                      'Não foi possível carregar as placas.',
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 12),

                    ElevatedButton(
                      onPressed: _refresh,
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              ),
            );
          }

          final plates = snapshot.data ?? [];

          return RefreshIndicator(
            onRefresh: _refresh,

            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),

              children: [
                TextField(
                  controller: _searchController,

                  onChanged: (_) {
                    setState(_reloadPlates);
                  },

                  textCapitalization: TextCapitalization.characters,

                  decoration: InputDecoration(
                    hintText: 'Pesquisar placa...',

                    prefixIcon: const Icon(Icons.search),

                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(_reloadPlates);
                            },
                            icon: const Icon(Icons.close),
                          )
                        : null,

                    filled: true,
                    fillColor: Colors.white,

                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                Text(
                  '${plates.length} placa(s) encontrada(s)',

                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),

                const SizedBox(height: 14),

                if (plates.isEmpty) _buildEmptyState(),

                ...plates.map(
                  (plate) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildPlateCard(plate),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 70),

      child: Column(
        children: [
          const Icon(
            Icons.directions_car_outlined,
            size: 65,
            color: Colors.grey,
          ),

          const SizedBox(height: 16),

          const Text(
            'Nenhuma placa encontrada',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 8),

          const Text(
            'As placas reconhecidas aparecerão nesta área.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildPlateCard(Plate plate) {
    final imagePath = plate.latestImagePath;

    final imageExists = imagePath != null && File(imagePath).existsSync();

    return Card(
      color: Colors.white,
      elevation: 0,

      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EAF0)),
      ),

      child: InkWell(
        borderRadius: BorderRadius.circular(16),

        onTap: () => _openDetails(plate),

        child: Padding(
          padding: const EdgeInsets.all(12),

          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),

                child: SizedBox(
                  width: 82,
                  height: 76,

                  child: imageExists
                      ? Image.file(File(imagePath), fit: BoxFit.cover)
                      : Container(
                          color: const Color(0xFFE8F0F7),
                          child: const Icon(
                            Icons.directions_car,
                            color: Color(0xFF174A72),
                            size: 36,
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
                      plate.plate,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),

                    const SizedBox(height: 6),

                    Text(
                      '${plate.totalDetections} detecção(ões)',
                      style: const TextStyle(color: Color(0xFF667085)),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      _formatDate(plate.lastSeen),
                      style: const TextStyle(
                        color: Color(0xFF667085),
                        fontSize: 11,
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
