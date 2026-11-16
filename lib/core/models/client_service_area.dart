class AreaCenter {
  final double latitude;
  final double longitude;

  const AreaCenter({required this.latitude, required this.longitude});

  factory AreaCenter.fromJson(Map<String, dynamic> json) {
    return AreaCenter(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
  };
}

class ClientServiceArea {
  final String id;
  final String name;
  final AreaCenter center;

  const ClientServiceArea({
    required this.id,
    required this.name,
    required this.center,
  });

  factory ClientServiceArea.fromJson(Map<String, dynamic> json) {
    return ClientServiceArea(
      id: json['id'] as String,
      name: json['name'] as String,
      center: AreaCenter.fromJson(
        Map<String, dynamic>.from(json['center'] as Map),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'center': center.toJson(),
  };

  static const ClientServiceArea defaultBiala = ClientServiceArea(
    id: 'biala',
    name: 'بيلا (المدينة)',
    center: AreaCenter(latitude: 31.178000, longitude: 31.221000),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClientServiceArea &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
