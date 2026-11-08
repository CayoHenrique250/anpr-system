class Plate {
  final int id;
  final String plate;
  final DateTime firstSeen;
  final DateTime lastSeen;
  final int totalDetections;
  final String? latestImagePath;

  const Plate({
    required this.id,
    required this.plate,
    required this.firstSeen,
    required this.lastSeen,
    required this.totalDetections,
    this.latestImagePath,
  });

  factory Plate.fromMap(Map<String, dynamic> map) {
    return Plate(
      id: map['id'] as int,
      plate: map['plate'] as String,
      firstSeen: DateTime.parse(map['first_seen'] as String),
      lastSeen: DateTime.parse(map['last_seen'] as String),
      totalDetections: map['total_detections'] as int,
      latestImagePath: map['latest_image_path'] as String?,
    );
  }
}
