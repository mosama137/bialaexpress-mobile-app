const String kOtherServiceAreaId = 'OTHER';
const String kDefaultServiceAreaId = 'BILLA';
const String kAreaUnavailableMessage = 'نعمل على التواجد في منطقتك قريباً، شكراً';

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
    id: kDefaultServiceAreaId,
    name: 'مدينة بيلا',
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

class ClientServiceAreasPayload {
  final bool enforceOrders;
  final List<ClientServiceArea> areas;
  final List<String> places;

  const ClientServiceAreasPayload({
    required this.enforceOrders,
    required this.areas,
    this.places = const [],
  });

  factory ClientServiceAreasPayload.fromJson(Map<String, dynamic> json) {
    final rawAreas = json['areas'] as List? ?? const [];
    final rawPlaces = json['places'] as List? ?? const [];
    return ClientServiceAreasPayload(
      enforceOrders: json['enforceOrders'] as bool? ?? false,
      areas: rawAreas
          .whereType<Map>()
          .map((e) => ClientServiceArea.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      places: rawPlaces
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
    );
  }
}
