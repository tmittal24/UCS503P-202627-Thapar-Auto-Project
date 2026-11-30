class CampusLocation {
  final String id;
  final String name;
  final int stopOrder;

  CampusLocation({required this.id, required this.name, required this.stopOrder});

  factory CampusLocation.fromJson(Map<String, dynamic> json) => CampusLocation(
        id: json['id'] as String,
        name: json['name'] as String,
        stopOrder: json['stopOrder'] as int,
      );
}
