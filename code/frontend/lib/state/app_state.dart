import 'package:flutter/foundation.dart';
import '../services/api_service.dart';
import '../services/session_service.dart';
 
enum UserRole { none, student, driver }
 
class AppState extends ChangeNotifier {
  final SessionService _session = SessionService();
 
  UserRole role = UserRole.none;
 
  // Student
  String? studentId;
  String? studentName;
  String? studentEmail;
 
  // Driver
  String? driverId;
  String? driverName;
  String? driverPhone;
  String? autoId;
 
  bool restoring = true;
 
  AppState() {
    _restore();
  }
 
  Future<void> _restore() async {
    final data = await _session.loadSession();
    if (data != null) {
      if (data['role'] == 'student') {
        role = UserRole.student;
        studentId = data['id'];
        studentName = data['name'];
        studentEmail = data['email'];
        ApiService.sessionToken = data['sessionToken'];

        // A stored token may have expired, or been wiped when the server's
        // database was reset. Check before showing a home screen that would
        // fail every call. A network error is not treated as a dead session:
        // me() only returns null when the server actually rejected the token.
        if (ApiService.sessionToken != null) {
          try {
            if (await ApiService().me() == null) {
              await _clearSession();
              restoring = false;
              notifyListeners();
              return;
            }
          } on ApiException {
            // Server unreachable — keep the session and let the user retry.
          }
        } else {
          // Pre-token session from an older build; make them sign in once more.
          await _clearSession();
        }
      } else if (data['role'] == 'driver') {
        role = UserRole.driver;
        driverId = data['id'];
        driverName = data['name'];
        driverPhone = data['phone'];
        autoId = data['autoId'];
        ApiService.sessionToken = data['sessionToken'];

        // Drivers are server-authenticated now, so their restored session gets
        // the same validity check students already had.
        if (ApiService.sessionToken != null) {
          try {
            if (await ApiService().me() == null) {
              await _clearSession();
              restoring = false;
              notifyListeners();
              return;
            }
          } on ApiException {
            // Server unreachable -- keep the session and let the user retry.
          }
        } else {
          // Pre-token driver session from an older build; sign in again.
          await _clearSession();
        }
      }
    }
    restoring = false;
    notifyListeners();
  }
 
  Future<void> loginStudent({
    required String id,
    required String name,
    required String email,
    String? sessionToken,
  }) async {
    role = UserRole.student;
    studentId = id;
    studentName = name;
    studentEmail = email;
    if (sessionToken != null) ApiService.sessionToken = sessionToken;
    await _session.saveStudent(
      id: id,
      name: name,
      email: email,
      sessionToken: sessionToken,
    );
    notifyListeners();
  }

  /// Drops the local session for either role.
  Future<void> _clearSession() async {
    role = UserRole.none;
    studentId = null;
    studentName = null;
    studentEmail = null;
    driverId = null;
    driverName = null;
    driverPhone = null;
    autoId = null;
    ApiService.sessionToken = null;
    await _session.clear();
  }
 
  Future<void> loginDriver({
    required String driverId,
    required String name,
    required String phone,
    required String autoId,
    String? sessionToken,
  }) async {
    role = UserRole.driver;
    this.driverId = driverId;
    driverName = name;
    driverPhone = phone;
    this.autoId = autoId;
    if (sessionToken != null) ApiService.sessionToken = sessionToken;
    await _session.saveDriver(
      driverId: driverId,
      name: name,
      phone: phone,
      autoId: autoId,
      sessionToken: sessionToken,
    );
    notifyListeners();
  }
 
  Future<void> logout() async {
    // Revoke the bearer token server-side for BOTH roles, so a copy taken off
    // the device stops working the moment the user logs out. Previously only
    // the student path did this, leaving a driver's token live after logout.
    await ApiService().logout();

    role = UserRole.none;
    studentId = null;
    studentName = null;
    studentEmail = null;
    driverId = null;
    driverName = null;
    driverPhone = null;
    autoId = null;
    await _session.clear();
    notifyListeners();
  }
}