class DriverInfo {
  final String id;
  final String name;
  final String phone;
  final int capacity;
  final String? vehicleNumber;
  final String? qrCodeUrl;
  final double? rating;
  final int ratingCount;

  DriverInfo({
    required this.id,
    required this.name,
    required this.phone,
    required this.capacity,
    this.vehicleNumber,
    this.qrCodeUrl,
    this.rating,
    this.ratingCount = 0,
  });

  factory DriverInfo.fromJson(Map<String, dynamic> json) => DriverInfo(
        id: json['id'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String,
        capacity: json['capacity'] as int,
        vehicleNumber: json['vehicleNumber'] as String?,
        qrCodeUrl: json['qrCodeUrl'] as String?,
        rating: (json['rating'] as num?)?.toDouble(),
        ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 0,
      );
}

/// A driver's earnings card.
class DriverEarnings {
  final int todayEarnings, todayRides, totalEarnings, totalRides, ratingCount;
  final double? rating;

  DriverEarnings({
    required this.todayEarnings,
    required this.todayRides,
    required this.totalEarnings,
    required this.totalRides,
    required this.ratingCount,
    this.rating,
  });

  factory DriverEarnings.fromJson(Map<String, dynamic> j) => DriverEarnings(
        todayEarnings: (j['todayEarnings'] as num).toInt(),
        todayRides: (j['todayRides'] as num).toInt(),
        totalEarnings: (j['totalEarnings'] as num).toInt(),
        totalRides: (j['totalRides'] as num).toInt(),
        ratingCount: (j['ratingCount'] as num).toInt(),
        rating: (j['rating'] as num?)?.toDouble(),
      );
}
