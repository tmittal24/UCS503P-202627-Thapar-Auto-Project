import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Base URL of the Spring Boot backend (thapar_auto_api).
///
/// - Android emulator -> the host machine's localhost is 10.0.2.2
/// - iOS simulator     -> localhost works directly
/// - Physical phone     -> use your laptop's LAN IP, e.g. http://192.168.1.42:8080/api
///   (phone and laptop must be on the same Wi-Fi network)
/// - Deployed backend   -> replace with your real HTTPS URL
///
/// The kIsWeb branch must come first: dart:io's Platform does not exist on web,
/// so touching it there throws before the branch can be evaluated.
class ApiConfig {
  static const int _port = 8080;

  /// Server origin chosen at build time, e.g.
  ///   flutter build apk --dart-define=API_ORIGIN=http://192.168.1.42:8080
  /// Without it the defaults below suit an emulator or a browser on this
  /// machine -- but 10.0.2.2 is the *emulator's* alias for the host, so an APK
  /// installed on a real phone must be built with this flag to reach the server.
  static const String _originOverride = String.fromEnvironment('API_ORIGIN');

  static String get _origin {
    if (_originOverride.isNotEmpty) return _originOverride;
    if (kIsWeb) return 'http://localhost:$_port';
    if (Platform.isAndroid) return 'http://10.0.2.2:$_port';
    return 'http://localhost:$_port';
  }

  static String get baseUrl => '$_origin/api';

  /// Where uploaded driver QR images are served from (no /api prefix).
  static String get filesBaseUrl => _origin;

  static const String thaparEmailDomain = '@thapar.edu';

  /// India's national emergency number, used by the SOS button.
  static const String emergencyNumber = '112';

  /// Campus security's direct line. Left empty on purpose: fill in the real
  /// number before release. While empty, SOS offers only 112.
  static const String campusSecurityNumber = '';
  static const int minAdvanceBookingMinutes = 10;

  /// Display-only. The server computes the authoritative fare and returns it on
  /// every availability and booking response; this is just for the idle label
  /// shown before the server has been asked.
  static const int farePerSeat = 10;
}
