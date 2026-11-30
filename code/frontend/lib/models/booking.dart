/// Booking lifecycle as the server spells it.
class BookingStatus {
  static const pending = 'PENDING';
  static const paid = 'PAID';
  static const onboard = 'ONBOARD';
  static const completed = 'COMPLETED';
  static const cancelled = 'CANCELLED';
}

class BookingResult {
  final String bookingId;
  final String autoId;
  final String pickupId;
  final String pickupName;
  final String dropId;
  final String dropName;
  final int seats;
  final int fare;
  final String status;
  final bool pooled;

  /// Boarding code the rider shows the driver. Only ever sent to the rider.
  final String? otp;
  final int? rating;
  final String? feedback;
  final DateTime? createdAt;

  /// SHARED (pooled, per seat) or PRIVATE (whole auto, flat fare).
  final String rideType;

  BookingResult({
    required this.bookingId,
    required this.autoId,
    required this.pickupId,
    required this.pickupName,
    required this.dropId,
    required this.dropName,
    required this.seats,
    required this.fare,
    required this.status,
    required this.pooled,
    this.otp,
    this.rating,
    this.feedback,
    this.createdAt,
    this.rideType = 'SHARED',
  });

  bool get isPrivate => rideType == 'PRIVATE';

  bool get isPaid => status == BookingStatus.paid;
  bool get isCompleted => status == BookingStatus.completed;
  bool get isOnboard => status == BookingStatus.onboard;
  bool get isCancelled => status == BookingStatus.cancelled;

  /// Not yet picked up, so the OTP matters and the ride can still be cancelled.
  bool get isWaitingForPickup => status == BookingStatus.pending || status == BookingStatus.paid;
  bool get canRate => isCompleted && rating == null;

  /// The server returns a flat booking object; the old backend nested it under
  /// a "booking" key with a sibling "pooled" flag.
  factory BookingResult.fromJson(Map<String, dynamic> json) => BookingResult(
        bookingId: json['bookingId'] as String,
        autoId: json['autoId'] as String,
        pickupId: json['pickupId'] as String,
        pickupName: json['pickupName'] as String,
        dropId: json['dropId'] as String,
        dropName: json['dropName'] as String,
        seats: json['seats'] as int,
        fare: json['fare'] as int,
        status: json['status'] as String,
        pooled: json['pooled'] as bool,
        otp: json['otp'] as String?,
        rating: json['rating'] as int?,
        feedback: json['feedback'] as String?,
        rideType: (json['rideType'] as String?) ?? 'SHARED',
        createdAt: json['createdAt'] == null ? null : DateTime.tryParse(json['createdAt'] as String)?.toLocal(),
      );
}

/// A row on the driver's passenger manifest.
///
/// Stop names, not raw ids, and no passenger email -- the server deliberately
/// omits it, so a driver sees only what they need to run the trip.
class TripBooking {
  final String bookingId;
  final String passengerName;
  final String pickupName;
  final String dropName;
  final int seats;
  final int fare;
  final String status;

  TripBooking({
    required this.bookingId,
    required this.passengerName,
    required this.pickupName,
    required this.dropName,
    required this.seats,
    required this.fare,
    required this.status,
  });

  factory TripBooking.fromJson(Map<String, dynamic> json) => TripBooking(
        bookingId: json['bookingId'] as String,
        passengerName: json['passengerName'] as String,
        pickupName: json['pickupName'] as String,
        dropName: json['dropName'] as String,
        seats: json['seats'] as int,
        fare: json['fare'] as int,
        status: json['status'] as String,
      );
}
