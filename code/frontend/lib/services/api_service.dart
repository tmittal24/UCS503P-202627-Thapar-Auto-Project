import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:http_parser/http_parser.dart' show MediaType;
import '../config/api_config.dart';
import '../models/location.dart';
import '../models/auto.dart';
import '../models/booking.dart';
import '../models/driver.dart';

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

/// Raised when the server rejects our session token — the caller should send
/// the user back to the login screen rather than showing a generic error.
class SessionExpiredException extends ApiException {
  SessionExpiredException(super.message);
}

/// The single gateway to the Spring Boot backend.
///
/// Every request carries the bearer token issued at sign-in; the server derives
/// the caller's identity from it and ignores any id we might send, so none of
/// these methods takes a student or driver id for "who am I" purposes.
class ApiService {
  final String _base = ApiConfig.baseUrl;

  /// Bearer token from sign-in. Static so every ApiService instance in the
  /// widget tree shares it; restored from SharedPreferences on launch.
  static String? sessionToken;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (sessionToken != null) 'Authorization': 'Bearer $sessionToken',
      };

  Map<String, String> get _authOnly => {
        if (sessionToken != null) 'Authorization': 'Bearer $sessionToken',
      };

  /// Every error response from this backend is `{"error": ..., "status": n}`,
  /// so one decoder covers them all.
  dynamic _decode(http.Response res) {
    dynamic body;
    try {
      body = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body);
    } on FormatException {
      // A proxy or crash can return HTML; do not let that surface as a
      // FormatException from deep inside a screen.
      if (res.statusCode >= 400) {
        throw ApiException('Server error (${res.statusCode})');
      }
      rethrow;
    }

    if (res.statusCode == 401) {
      throw SessionExpiredException(_errorOf(body) ?? 'Please sign in again');
    }
    if (res.statusCode >= 400) {
      throw ApiException(_errorOf(body) ?? 'Request failed (${res.statusCode})');
    }
    return body;
  }

  String? _errorOf(dynamic body) =>
      body is Map<String, dynamic> ? body['error']?.toString() : null;

  Map<String, dynamic> _object(http.Response res) =>
      _decode(res) as Map<String, dynamic>;

  List<dynamic> _list(http.Response res) => _decode(res) as List<dynamic>;

  // --- Locations (public) ---

  Future<List<CampusLocation>> getLocations() async {
    final res = await http.get(Uri.parse('$_base/locations'));
    return _list(res)
        .map((e) => CampusLocation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // --- Authentication ---
  //
  // Students sign in with their @thapar.edu email, drivers with their mobile
  // number; both with a password the server stores only as a BCrypt hash.
  // Each call returns a session token that _headers then sends everywhere.

  Future<Map<String, dynamic>> _authenticate(String path, Map<String, dynamic> body) async {
    final res = await http.post(
      Uri.parse('$_base$path'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    // A 401 here means "wrong credentials", not "session expired", so surface
    // the server's message as a plain ApiException.
    try {
      final result = _object(res);
      sessionToken = result['sessionToken'] as String?;
      return result;
    } on SessionExpiredException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<Map<String, dynamic>> registerStudent({
    required String name,
    required String email,
    required String password,
  }) =>
      _authenticate('/auth/student/register',
          {'name': name, 'email': email, 'password': password});

  Future<Map<String, dynamic>> loginStudent({
    required String email,
    required String password,
  }) =>
      _authenticate('/auth/student/login', {'email': email, 'password': password});

  Future<Map<String, dynamic>> registerDriver({
    required String name,
    required String phone,
    required String password,
    required int capacity,
    String? vehicleNumber,
  }) =>
      _authenticate('/auth/driver/register', {
        'name': name,
        'phone': phone,
        'password': password,
        'capacity': capacity,
        if (vehicleNumber != null && vehicleNumber.isNotEmpty) 'vehicleNumber': vehicleNumber,
      });

  Future<Map<String, dynamic>> loginDriver({
    required String phone,
    required String password,
  }) =>
      _authenticate('/auth/driver/login', {'phone': phone, 'password': password});

  // --- Demo mode ---
  //
  // When the backend runs in demo mode it lists sample accounts and signs in
  // as any of them without a password. Outside demo mode the routes 404 and
  // demoAccounts() returns null, so the app simply hides the option.

  Future<Map<String, dynamic>?> demoAccounts() async {
    try {
      final res = await http
          .get(Uri.parse('$_base/demo/accounts'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> demoLogin({required String role, required String id}) =>
      _authenticate('/demo/login', {'role': role, 'id': id});

  // --- Session ---

  /// Checks a restored session is still valid; returns null if the server
  /// rejected it. Other failures (server unreachable) propagate.
  Future<Map<String, dynamic>?> me() async {
    try {
      return _object(await http.get(Uri.parse('$_base/auth/me'), headers: _headers));
    } on SessionExpiredException {
      return null;
    }
  }

  Future<void> logout() async {
    try {
      await http.post(Uri.parse('$_base/auth/logout'), headers: _headers);
    } catch (_) {
      // Best effort: the local session is cleared regardless.
    }
    sessionToken = null;
  }

  // --- Student: availability and booking ---

  Future<AvailabilityResult> getAvailability({
    required String pickupId,
    required String dropId,
    required int seats,
  }) async {
    final uri = Uri.parse('$_base/availability').replace(queryParameters: {
      'pickupId': pickupId,
      'dropId': dropId,
      'seats': '$seats',
    });
    return AvailabilityResult.fromJson(_object(await http.get(uri, headers: _headers)));
  }

  /// Books seats for the signed-in student. No studentId parameter by design:
  /// the server takes it from the session token.
  Future<BookingResult> requestBooking({
    required String pickupId,
    required String dropId,
    required int seats,
    String rideType = 'SHARED',
  }) async {
    final res = await http.post(
      Uri.parse('$_base/bookings'),
      headers: _headers,
      body: jsonEncode({'pickupId': pickupId, 'dropId': dropId, 'seats': seats, 'rideType': rideType}),
    );
    return BookingResult.fromJson(_object(res));
  }

  Future<BookingResult> getBooking(String bookingId) async {
    final res = await http.get(Uri.parse('$_base/bookings/$bookingId'), headers: _headers);
    return BookingResult.fromJson(_object(res));
  }

  /// The driver assigned to one of the caller's own bookings.
  Future<DriverInfo> getBookingDriver(String bookingId) async {
    final res =
        await http.get(Uri.parse('$_base/bookings/$bookingId/driver'), headers: _headers);
    return DriverInfo.fromJson(_object(res));
  }

  /// Marks the booking paid. This is still a self-report by the student: the
  /// project has no payment gateway, so nothing verifies that money moved.
  Future<BookingResult> confirmPayment(String bookingId) async {
    final res = await http.post(
      Uri.parse('$_base/bookings/$bookingId/pay'),
      headers: _headers,
    );
    return BookingResult.fromJson(_object(res));
  }

  Future<BookingResult> cancelBooking(String bookingId) async {
    final res = await http.post(
      Uri.parse('$_base/bookings/$bookingId/cancel'),
      headers: _headers,
    );
    return BookingResult.fromJson(_object(res));
  }

  /// Rate the driver after a completed ride: 1-5 stars, optional comment.
  Future<BookingResult> rateBooking(String bookingId, int rating, {String? feedback}) async {
    final res = await http.post(
      Uri.parse('$_base/bookings/$bookingId/rate'),
      headers: _headers,
      body: jsonEncode({'rating': rating, if (feedback != null && feedback.isNotEmpty) 'feedback': feedback}),
    );
    return BookingResult.fromJson(_object(res));
  }

  Future<List<BookingResult>> myBookings() async {
    final res = await http.get(Uri.parse('$_base/students/me/bookings'), headers: _headers);
    return _list(res)
        .map((e) => BookingResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // --- Driver: own profile and trip ---

  Future<DriverInfo> getMyDriverProfile() async {
    final res = await http.get(Uri.parse('$_base/drivers/me'), headers: _headers);
    return DriverInfo.fromJson(_object(res));
  }

  /// Uploads the driver's UPI QR image. Requires an authenticated driver
  /// session, so it happens after sign-in rather than as part of it.
  Future<String> uploadQrCode(XFile image) async {
    final request = http.MultipartRequest('POST', Uri.parse('$_base/drivers/me/qr'))
      ..headers.addAll(_authOnly);

    // XFile.readAsBytes works on web too, unlike dart:io File.
    final bytes = await image.readAsBytes();
    request.files.add(http.MultipartFile.fromBytes(
      'qrCode',
      bytes,
      filename: image.name,
      // The server rejects anything that is not a real image, and checks the
      // bytes as well as this header.
      contentType: _mediaTypeFor(image),
    ));

    final res = await http.Response.fromStream(await request.send());
    return _object(res)['qrCodeUrl'] as String;
  }

  MediaType _mediaTypeFor(XFile image) {
    final declared = image.mimeType;
    if (declared != null && declared.contains('/')) {
      final parts = declared.split('/');
      return MediaType(parts[0], parts[1]);
    }
    final name = image.name.toLowerCase();
    if (name.endsWith('.png')) return MediaType('image', 'png');
    if (name.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  Future<AutoInfo> getMyAuto() async {
    final res = await http.get(Uri.parse('$_base/autos/mine'), headers: _headers);
    return AutoInfo.fromJson(_object(res));
  }

  Future<List<TripBooking>> getMyManifest() async {
    final res = await http.get(Uri.parse('$_base/autos/mine/manifest'), headers: _headers);
    return _list(res)
        .map((e) => TripBooking.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int?> getMyQueuePosition() async {
    final res =
        await http.get(Uri.parse('$_base/autos/mine/queue-position'), headers: _headers);
    return _object(res)['position'] as int?;
  }

  /// Driver starts a passenger's ride by entering the OTP the rider shows them.
  Future<TripBooking> boardPassenger(String bookingId, String otp) async {
    final res = await http.post(
      Uri.parse('$_base/autos/mine/bookings/$bookingId/board'),
      headers: _headers,
      body: jsonEncode({'otp': otp}),
    );
    return TripBooking.fromJson(_object(res));
  }

  /// Driver goes online (joins the queue) or offline (stops getting rides).
  Future<AutoInfo> setOnline(bool online) async {
    final res = await http.post(
      Uri.parse('$_base/autos/mine/online'),
      headers: _headers,
      body: jsonEncode({'online': online}),
    );
    return AutoInfo.fromJson(_object(res));
  }

  Future<DriverEarnings> getEarnings() async {
    final res = await http.get(Uri.parse('$_base/drivers/me/earnings'), headers: _headers);
    return DriverEarnings.fromJson(_object(res));
  }

  Future<AutoInfo> completeTrip() async {
    final res = await http.post(
      Uri.parse('$_base/autos/mine/complete-trip'),
      headers: _headers,
    );
    return AutoInfo.fromJson(_object(res));
  }
}
