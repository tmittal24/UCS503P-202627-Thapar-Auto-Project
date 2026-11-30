import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../config/campus_geo.dart';
import '../models/location.dart';

enum CampusMapMode {
  /// A few autos patrol the route so the map looks alive.
  roaming,

  /// One auto drives to the pickup, waits, then rides to the drop.
  trip,
}

/// Live map of the Thapar campus on OpenStreetMap tiles.
///
/// Autos are animated along the route between stops. There is no GPS feed in
/// the system, so their positions are simulated from the stop order; the map,
/// streets and stops are real.
class CampusMap extends StatefulWidget {
  final List<CampusLocation> stops;
  final String? pickupId;
  final String? dropId;
  final CampusMapMode mode;
  final double height;

  /// Length of the simulated trip (trip mode).
  final Duration tripDuration;

  /// Corner rounding; 0 for an edge-to-edge background map.
  final double borderRadius;

  /// Space kept clear when fitting the route, e.g. under a bottom sheet.
  final EdgeInsets fitPadding;

  /// Show the LIVE badge and status chip (off when the screen draws its own).
  final bool showOverlay;

  const CampusMap({
    super.key,
    required this.stops,
    this.pickupId,
    this.dropId,
    this.mode = CampusMapMode.roaming,
    this.height = 240,
    this.tripDuration = const Duration(seconds: 60),
    this.borderRadius = 14,
    this.fitPadding = const EdgeInsets.fromLTRB(40, 48, 40, 32),
    this.showOverlay = true,
  });

  @override
  State<CampusMap> createState() => _CampusMapState();
}

class _CampusMapState extends State<CampusMap> with SingleTickerProviderStateMixin {
  static const _red = Color(0xFFE11D2A);

  late final AnimationController _clock;
  late List<CampusLocation> _sorted;
  late List<LatLng> _path;           // full route, stops plus road bends
  late List<int> _stopIndex;         // index in _path of each sorted stop

  @override
  void initState() {
    super.initState();
    _buildRoute();
    _clock = AnimationController(
      vsync: this,
      duration: widget.mode == CampusMapMode.trip ? widget.tripDuration : const Duration(seconds: 40),
    );
    if (widget.mode == CampusMapMode.trip) {
      _clock.forward();
    } else {
      _clock.repeat();
    }
  }

  @override
  void didUpdateWidget(CampusMap old) {
    super.didUpdateWidget(old);
    if (old.stops != widget.stops) _buildRoute();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  void _buildRoute() {
    _sorted = [...widget.stops]..sort((a, b) => a.stopOrder.compareTo(b.stopOrder));
    _path = [];
    _stopIndex = [];
    for (var i = 0; i < _sorted.length; i++) {
      final p = _pos(_sorted[i]);
      _stopIndex.add(_path.length);
      _path.add(p);
      if (i < _sorted.length - 1) {
        // a right-angle bend between stops, so the route reads like campus roads
        final next = _pos(_sorted[i + 1]);
        _path.add(LatLng(next.latitude, p.longitude));
      }
    }
  }

  LatLng _pos(CampusLocation s) => CampusGeo.positionFor(s.id, s.stopOrder, _sorted.length);

  int _indexOfStop(String? id) => id == null ? -1 : _sorted.indexWhere((s) => s.id == id);

  /// The road between two stops, in travel order.
  List<LatLng> _segment(int fromStop, int toStop) {
    if (fromStop < 0 || toStop < 0 || _path.isEmpty) return const [];
    final a = _stopIndex[fromStop], b = _stopIndex[toStop];
    return a <= b ? _path.sublist(a, b + 1) : _path.sublist(b, a + 1).reversed.toList();
  }

  /// Point a fraction [t] of the way along [pts], by distance.
  static LatLng _along(List<LatLng> pts, double t) {
    if (pts.isEmpty) return CampusGeo.center;
    if (pts.length == 1) return pts.first;
    final lens = <double>[];
    var total = 0.0;
    for (var i = 1; i < pts.length; i++) {
      final d = math.sqrt(math.pow(pts[i].latitude - pts[i - 1].latitude, 2) +
          math.pow(pts[i].longitude - pts[i - 1].longitude, 2));
      lens.add(d);
      total += d;
    }
    if (total == 0) return pts.first;
    var target = t.clamp(0.0, 1.0) * total;
    for (var i = 0; i < lens.length; i++) {
      if (target <= lens[i] || i == lens.length - 1) {
        final f = lens[i] == 0 ? 0.0 : (target / lens[i]).clamp(0.0, 1.0);
        return LatLng(
          pts[i].latitude + (pts[i + 1].latitude - pts[i].latitude) * f,
          pts[i].longitude + (pts[i + 1].longitude - pts[i].longitude) * f,
        );
      }
      target -= lens[i];
    }
    return pts.last;
  }

  // ---------------- trip timeline ----------------
  // 0.00-0.45 approach the pickup, 0.45-0.55 boarding, 0.55-1.00 ride to drop

  ({LatLng pos, String status}) _tripState(double t) {
    final p = _indexOfStop(widget.pickupId), d = _indexOfStop(widget.dropId);
    if (p < 0 || d < 0) return (pos: CampusGeo.center, status: 'Locating your auto…');
    final forward = p < d;
    final start = (forward ? p - 1 : p + 1).clamp(0, _sorted.length - 1);
    final approach = _segment(start, p);
    final ride = _segment(p, d);
    final secs = widget.tripDuration.inSeconds;
    String clock(double frac) {
      final s = (frac * secs).ceil();
      return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    }

    if (t < 0.45) {
      return (
        pos: approach.length < 2 ? _pos(_sorted[p]) : _along(approach, t / 0.45),
        status: 'Auto arriving at ${_sorted[p].name} in ${clock(0.45 - t)}',
      );
    }
    if (t < 0.55) return (pos: _pos(_sorted[p]), status: 'Auto is at ${_sorted[p].name}: hop in');
    if (t < 1.0) {
      return (
        pos: _along(ride, (t - 0.55) / 0.45),
        status: 'On the way to ${_sorted[d].name}, ${clock(1.0 - t)} left',
      );
    }
    return (pos: _pos(_sorted[d]), status: 'Arrived at ${_sorted[d].name}');
  }

  // ---------------- widgets ----------------

  Widget _autoMarker({bool mine = false}) => Container(
        decoration: BoxDecoration(
          color: mine ? _red : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: _red, width: 2),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))],
        ),
        child: Icon(Icons.electric_rickshaw, size: 18, color: mine ? Colors.white : _red),
      );

  Widget _stopMarker(CampusLocation s) {
    final isPickup = s.id == widget.pickupId, isDrop = s.id == widget.dropId;
    final color = isPickup ? Colors.green.shade700 : isDrop ? _red : Colors.grey.shade700;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Text(
            s.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
          ),
        ),
        const SizedBox(height: 2),
        Icon(isPickup ? Icons.trip_origin : isDrop ? Icons.flag : Icons.circle,
            size: isPickup || isDrop ? 18 : 10, color: color),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_sorted.isEmpty) {
      return SizedBox(height: widget.height, child: const Center(child: Text('Loading map…')));
    }
    final p = _indexOfStop(widget.pickupId), d = _indexOfStop(widget.dropId);
    final chosen = p >= 0 && d >= 0 && p != d ? _segment(p, d) : const <LatLng>[];

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCameraFit: CameraFit.bounds(
                  bounds: LatLngBounds.fromPoints(_path),
                  padding: widget.fitPadding,
                ),
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.thapar_auto_app',
                ),
                PolylineLayer(polylines: [
                  Polyline(points: _path, strokeWidth: 4, color: _red.withValues(alpha: 0.35)),
                  if (chosen.isNotEmpty) Polyline(points: chosen, strokeWidth: 6, color: _red),
                ]),
                MarkerLayer(markers: [
                  for (final s in _sorted)
                    Marker(point: _pos(s), width: 110, height: 44, alignment: Alignment.topCenter,
                        child: _stopMarker(s)),
                ]),
                AnimatedBuilder(
                  animation: _clock,
                  builder: (context, _) {
                    final t = _clock.value;
                    final markers = <Marker>[];
                    if (widget.mode == CampusMapMode.trip) {
                      markers.add(Marker(point: _tripState(t).pos, width: 32, height: 32,
                          child: _autoMarker(mine: true)));
                    } else {
                      // three autos patrolling, out and back, at different phases
                      for (final offset in const [0.0, 0.37, 0.71]) {
                        final u = (t + offset) % 1.0;
                        final pingPong = u < 0.5 ? u * 2 : (1 - u) * 2;
                        markers.add(Marker(point: _along(_path, pingPong), width: 30, height: 30,
                            child: _autoMarker()));
                      }
                    }
                    return MarkerLayer(markers: markers);
                  },
                ),
                const SimpleAttributionWidget(source: Text('OpenStreetMap contributors')),
              ],
            ),
            // live badge, plus the trip status line in trip mode
            if (widget.showOverlay) Positioned(
              left: 10,
              top: 10,
              right: 10,
              child: Row(
                children: [
                  _LiveBadge(),
                  if (widget.mode == CampusMapMode.trip) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: AnimatedBuilder(
                        animation: _clock,
                        builder: (context, _) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)],
                          ),
                          child: Text(
                            _tripState(_clock.value).status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveBadge extends StatefulWidget {
  @override
  State<_LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<_LiveBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFE11D2A),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            opacity: Tween(begin: 0.3, end: 1.0).animate(_pulse),
            child: const Icon(Icons.circle, size: 8, color: Colors.white),
          ),
          const SizedBox(width: 5),
          const Text('LIVE',
              style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .5)),
        ],
      ),
    );
  }
}
