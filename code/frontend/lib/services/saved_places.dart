import 'package:shared_preferences/shared_preferences.dart';

/// Stops the rider has starred, Uber-style, for one-tap booking. Kept on the
/// device; nothing is sent to the server.
class SavedPlaces {
  static const _key = 'saved_place_ids';

  static Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key) ?? const [];
  }

  static Future<List<String>> toggle(String stopId) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = [...(prefs.getStringList(_key) ?? const <String>[])];
    ids.contains(stopId) ? ids.remove(stopId) : ids.add(stopId);
    await prefs.setStringList(_key, ids);
    return ids;
  }
}
