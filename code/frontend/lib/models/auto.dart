/// Auto states as the server spells them. The API returns SCREAMING_CASE enum
/// names, so compare against these rather than lower-case literals.
class AutoStatus {
  static const idle = 'IDLE';
  static const enroute = 'ENROUTE';
}

class AutoInfo {
  final String id;
  final String status; // IDLE | ENROUTE
  final int capacity;
  final int seatsBooked;
  final int seatsAvailable;
  final String? direction; // FORWARD | BACKWARD
  final int? currentStopOrder;
  final int? endStopOrder;
  final bool online;

  AutoInfo({
    required this.id,
    required this.status,
    required this.capacity,
    required this.seatsBooked,
    required this.seatsAvailable,
    this.direction,
    this.currentStopOrder,
    this.endStopOrder,
    this.online = true,
  });

  bool get isIdle => status == AutoStatus.idle;
  bool get isEnroute => status == AutoStatus.enroute;

  factory AutoInfo.fromJson(Map<String, dynamic> json) => AutoInfo(
        id: json['id'] as String,
        status: json['status'] as String,
        capacity: json['capacity'] as int,
        seatsBooked: json['seatsBooked'] as int,
        seatsAvailable: json['seatsAvailable'] as int,
        direction: json['direction'] as String?,
        currentStopOrder: json['currentStopOrder'] as int?,
        endStopOrder: json['endStopOrder'] as int?,
        online: (json['online'] as bool?) ?? true,
      );
}

/// One auto the student could join, from GET /availability.
class PoolableAuto {
  final String autoId;
  final int capacity;
  final int seatsAvailable;

  PoolableAuto({required this.autoId, required this.capacity, required this.seatsAvailable});

  factory PoolableAuto.fromJson(Map<String, dynamic> json) => PoolableAuto(
        autoId: json['autoId'] as String,
        capacity: json['capacity'] as int,
        seatsAvailable: json['seatsAvailable'] as int,
      );
}

class AvailabilityResult {
  final String direction;
  final List<PoolableAuto> poolableAutos;
  final int idleAutosAvailable;
  final bool hasAnyAuto;
  final int farePerSeat;
  final int privateFare;
  final bool privateAvailable;

  /// Fare the server quotes for the requested seat count.
  final int fare;

  AvailabilityResult({
    required this.direction,
    required this.poolableAutos,
    required this.idleAutosAvailable,
    required this.hasAnyAuto,
    required this.fare,
    this.farePerSeat = 10,
    this.privateFare = 40,
    this.privateAvailable = false,
  });

  factory AvailabilityResult.fromJson(Map<String, dynamic> json) => AvailabilityResult(
        direction: json['direction'] as String,
        poolableAutos: (json['poolableAutos'] as List)
            .map((e) => PoolableAuto.fromJson(e as Map<String, dynamic>))
            .toList(),
        idleAutosAvailable: json['idleAutosAvailable'] as int,
        hasAnyAuto: json['hasAnyAuto'] as bool,
        fare: json['fare'] as int,
        farePerSeat: (json['farePerSeat'] as int?) ?? 10,
        privateFare: (json['privateFare'] as int?) ?? 40,
        privateAvailable: (json['privateAvailable'] as bool?) ?? false,
      );
}
