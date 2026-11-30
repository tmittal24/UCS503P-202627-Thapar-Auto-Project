import 'package:latlong2/latlong.dart';

/// Where things are on the Thapar campus, for the live map.
///
/// The campus centre and bounds come from OpenStreetMap (the university's
/// mapped outline: about 30.3504–30.3586 N, 76.3586–76.3738 E). The stop
/// positions are laid out along a route inside that outline to match the
/// seeded stop order; they are illustrative until the real stops replace the
/// placeholder names in the backend's V2__seed_campus_stops.sql.
class CampusGeo {
  CampusGeo._();

  static const center = LatLng(30.35454, 76.36580);

  static const Map<String, LatLng> stops = {
    'loc-main-gate': LatLng(30.35120, 76.37130),
    'loc-hostel-a': LatLng(30.35270, 76.36910),
    'loc-hostel-b': LatLng(30.35400, 76.36680),
    'loc-academic-block': LatLng(30.35530, 76.36500),
    'loc-library': LatLng(30.35660, 76.36310),
    'loc-sports-complex': LatLng(30.35770, 76.36080),
  };

  /// Position for a stop: its known coordinate, or a point interpolated along
  /// the campus diagonal by stop order for a stop added later.
  static LatLng positionFor(String id, int stopOrder, int stopCount) {
    final known = stops[id];
    if (known != null) return known;
    final f = stopCount <= 1 ? 0.5 : (stopOrder - 1) / (stopCount - 1);
    return LatLng(30.3512 + (30.3577 - 30.3512) * f, 76.3713 + (76.3608 - 76.3713) * f);
  }
}
