import 'package:shared_preferences/shared_preferences.dart';

/// Persists just enough to restore a logged-in session on next app launch.
///
/// The student's bearer token is stored here so they are not sent back through
/// Google sign-in on every launch. SharedPreferences is not a secure store —
/// on a rooted device or a shared browser profile it is readable — which is why
/// the token is short-lived server-side and revoked on logout. Move it to
/// flutter_secure_storage if this ever holds anything more sensitive.
class SessionService {
  static const _kRole = 'role'; // 'student' | 'driver'
  static const _kStudentId = 'student_id';
  static const _kStudentName = 'student_name';
  static const _kStudentEmail = 'student_email';
  static const _kStudentToken = 'student_token';
  static const _kDriverId = 'driver_id';
  static const _kDriverName = 'driver_name';
  static const _kDriverPhone = 'driver_phone';
  static const _kAutoId = 'auto_id';
  static const _kDriverToken = 'driver_token';

  Future<void> saveStudent({
    required String id,
    required String name,
    required String email,
    String? sessionToken,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRole, 'student');
    await prefs.setString(_kStudentId, id);
    await prefs.setString(_kStudentName, name);
    await prefs.setString(_kStudentEmail, email);
    if (sessionToken != null) await prefs.setString(_kStudentToken, sessionToken);
  }

  Future<void> saveDriver({
    required String driverId,
    required String name,
    required String phone,
    required String autoId,
    String? sessionToken,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRole, 'driver');
    await prefs.setString(_kDriverId, driverId);
    await prefs.setString(_kDriverName, name);
    await prefs.setString(_kDriverPhone, phone);
    await prefs.setString(_kAutoId, autoId);
    if (sessionToken != null) await prefs.setString(_kDriverToken, sessionToken);
  }

  Future<Map<String, String>?> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString(_kRole);
    if (role == 'student') {
      final id = prefs.getString(_kStudentId);
      final name = prefs.getString(_kStudentName);
      final email = prefs.getString(_kStudentEmail);
      if (id == null || name == null || email == null) return null;
      return {
        'role': 'student',
        'id': id,
        'name': name,
        'email': email,
        if (prefs.getString(_kStudentToken) != null)
          'sessionToken': prefs.getString(_kStudentToken)!,
      };
    }
    if (role == 'driver') {
      final id = prefs.getString(_kDriverId);
      final name = prefs.getString(_kDriverName);
      final phone = prefs.getString(_kDriverPhone);
      final autoId = prefs.getString(_kAutoId);
      if (id == null || name == null || phone == null || autoId == null) return null;
      return {
        'role': 'driver',
        'id': id,
        'name': name,
        'phone': phone,
        'autoId': autoId,
        if (prefs.getString(_kDriverToken) != null)
          'sessionToken': prefs.getString(_kDriverToken)!,
      };
    }
    return null;
  }

  /// Removes only the session. Other on-device data, such as saved places,
  /// survives logout; prefs.clear() would have wiped it too.
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in [_kRole, _kStudentId, _kStudentName, _kStudentEmail, _kStudentToken,
                       _kDriverId, _kDriverName, _kDriverPhone, _kAutoId, _kDriverToken]) {
      await prefs.remove(key);
    }
  }
}
