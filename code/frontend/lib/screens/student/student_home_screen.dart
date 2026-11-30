import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/location.dart';
import '../../models/auto.dart';
import '../../services/api_service.dart';
import '../../services/saved_places.dart';
import '../../services/web_nav.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/campus_map.dart';
import '../role_select_screen.dart';
import 'my_rides_screen.dart';
import 'student_payment_screen.dart';

/// Uber-style home: the live campus map fills the screen, and a draggable
/// panel asks "Where to?", then offers Shared and Private rides with fare and
/// estimated arrival.
class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  final _api = ApiService();

  List<CampusLocation> _locations = [];
  CampusLocation? _pickup;
  CampusLocation? _drop;
  int _seats = 1;
  String _rideType = 'SHARED';
  List<String> _saved = const [];

  bool _loadingLocations = true;
  String? _loadError;

  AvailabilityResult? _availability;
  bool _checkingAvailability = false;
  bool _booking = false;
  Timer? _debounce;

  bool get _routeChosen => _pickup != null && _drop != null && _pickup!.id != _drop!.id;

  @override
  void initState() {
    super.initState();
    _loadLocations();
    SavedPlaces.load().then((ids) {
      if (mounted) setState(() => _saved = ids);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadLocations() async {
    try {
      final locs = await _api.getLocations();
      if (!mounted) return;
      setState(() {
        _locations = locs;
        _loadingLocations = false;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Could not reach the server. Check your connection and try again.';
        _loadingLocations = false;
      });
    }
  }

  void _onSelectionChanged() {
    setState(() => _availability = null);
    _debounce?.cancel();
    if (!_routeChosen) return;
    _debounce = Timer(const Duration(milliseconds: 300), _checkAvailability);
  }

  Future<void> _checkAvailability() async {
    if (!_routeChosen) return;
    setState(() => _checkingAvailability = true);
    try {
      final result = await _api.getAvailability(pickupId: _pickup!.id, dropId: _drop!.id, seats: _seats);
      if (!mounted) return;
      setState(() {
        _availability = result;
        if (_rideType == 'PRIVATE' && !result.privateAvailable) _rideType = 'SHARED';
      });
    } catch (_) {
      // booking surfaces a clearer error if it truly fails
    } finally {
      if (mounted) setState(() => _checkingAvailability = false);
    }
  }

  // Estimated pickup time. There's no GPS feed, so this is a planning
  // estimate: an auto already on the route is close; a fresh one comes from
  // the stand.
  String _eta(String type) {
    final a = _availability;
    if (a == null) return '—';
    if (type == 'SHARED' && a.poolableAutos.isNotEmpty) return '2 min';
    return a.idleAutosAvailable > 0 ? '4 min' : '—';
  }

  int get _sharedFare => _seats * (_availability?.farePerSeat ?? 10);
  int get _privateFare => _availability?.privateFare ?? 40;

  Future<void> _book() async {
    if (!_routeChosen || _booking) return;
    setState(() => _booking = true);
    try {
      final result = await _api.requestBooking(
        pickupId: _pickup!.id,
        dropId: _drop!.id,
        seats: _rideType == 'PRIVATE' ? 1 : _seats,
        rideType: _rideType,
      );
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => StudentPaymentScreen(booking: result, pickupName: _pickup!.name, dropName: _drop!.name),
      ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _booking = false);
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You\'ll need to sign in again to book a ride.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final appState = context.read<AppState>();
    await appState.logout();
    if (!mounted) return;
    if (goToWebLogin()) return; // web: back to the login page
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const RoleSelectScreen()),
      (route) => false,
    );
  }

  Future<void> _pick({required bool pickup}) async {
    final chosen = await showModalBottomSheet<CampusLocation>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PlacePicker(
        title: pickup ? 'Pickup point' : 'Where to?',
        locations: _locations,
        saved: _saved,
        exclude: pickup ? _drop?.id : _pickup?.id,
        onToggleSaved: (id) async {
          final ids = await SavedPlaces.toggle(id);
          if (mounted) setState(() => _saved = ids);
          return ids;
        },
      ),
    );
    if (chosen == null) return;
    setState(() => pickup ? _pickup = chosen : _drop = chosen);
    _onSelectionChanged();
  }

  void _swap() {
    setState(() {
      final p = _pickup;
      _pickup = _drop;
      _drop = p;
    });
    _onSelectionChanged();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final first = appState.studentName?.split(' ').first ?? 'there';

    if (_loadingLocations) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_loadError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.wifi_off_rounded, size: 48, color: AppColors.muted),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  setState(() => _loadingLocations = true);
                  _loadLocations();
                },
                child: const Text('Retry'),
              ),
            ]),
          ),
        ),
      );
    }

    return Scaffold(
      body: LayoutBuilder(builder: (context, box) {
        return Stack(children: [
          // the live map, edge to edge
          Positioned.fill(
            child: CampusMap(
              stops: _locations,
              pickupId: _pickup?.id,
              dropId: _drop?.id,
              height: box.maxHeight,
              borderRadius: 0,
              showOverlay: false,
              fitPadding: EdgeInsets.fromLTRB(40, 110, 40, box.maxHeight * 0.5),
            ),
          ),

          // floating top bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(children: [
                _Pill(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: AppColors.red,
                      child: Text(first.isEmpty ? '?' : first[0].toUpperCase(),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                    const SizedBox(width: 8),
                    Text('Hi, $first', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                ),
                const Spacer(),
                _RoundButton(
                  icon: Icons.receipt_long_rounded,
                  tooltip: 'My rides',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyRidesScreen())),
                ),
                const SizedBox(width: 8),
                _RoundButton(icon: Icons.logout_rounded, tooltip: 'Log out', onTap: _logout),
              ]),
            ),
          ),

          // the booking panel
          DraggableScrollableSheet(
            initialChildSize: 0.5,
            minChildSize: 0.28,
            maxChildSize: 0.9,
            builder: (context, scroll) => Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 24, offset: Offset(0, -4))],
              ),
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(_routeChosen ? 'Choose a ride' : 'Where to, $first?',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 14),
                  _routeCard(),
                  if (_saved.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _savedChips(),
                  ],
                  const SizedBox(height: 18),
                  if (_routeChosen) ..._rideOptions() else _hint(),
                ],
              ),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _routeCard() {
    Widget row({required bool pickup}) {
      final loc = pickup ? _pickup : _drop;
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _pick(pickup: pickup),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Row(children: [
            pickup
                ? Container(
                    width: 12,
                    height: 12,
                    decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle))
                : Container(width: 12, height: 12, color: AppColors.red),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                loc?.name ?? (pickup ? 'Pickup point' : 'Where to?'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: loc == null ? FontWeight.w500 : FontWeight.w700,
                  color: loc == null ? AppColors.muted : AppColors.ink,
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ]),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Expanded(
          child: Column(children: [
            row(pickup: true),
            const Divider(height: 1, indent: 30),
            row(pickup: false),
          ]),
        ),
        IconButton(
          tooltip: 'Swap pickup and drop',
          onPressed: _pickup == null && _drop == null ? null : _swap,
          icon: const Icon(Icons.swap_vert_rounded),
        ),
      ]),
    );
  }

  Widget _savedChips() {
    final saved = _locations.where((l) => _saved.contains(l.id)).toList();
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: saved.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final l = saved[i];
          return ActionChip(
            avatar: const Icon(Icons.star_rounded, color: AppColors.star, size: 18),
            label: Text(l.name),
            onPressed: () {
              setState(() {
                if (_pickup?.id == l.id) return;
                _drop = l;
              });
              _onSelectionChanged();
            },
          );
        },
      ),
    );
  }

  Widget _hint() => Row(children: [
        const Icon(Icons.bolt_rounded, color: AppColors.red),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Shared rides from ₹${_availability?.farePerSeat ?? 10} a seat. Star your hostel or class for one-tap booking.',
            style: const TextStyle(color: AppColors.muted),
          ),
        ),
      ]);

  List<Widget> _rideOptions() {
    final a = _availability;
    final pooledSeats = a?.poolableAutos.isNotEmpty == true ? a!.poolableAutos.first.seatsAvailable : null;
    return [
      _RideOption(
        selected: _rideType == 'SHARED',
        enabled: a == null || a.hasAnyAuto,
        icon: Icons.groups_rounded,
        title: 'Shared Auto',
        subtitle: a == null
            ? 'Checking…'
            : !a.hasAnyAuto
                ? 'No autos free right now'
                : pooledSeats != null
                    ? 'Join an auto on your route · $pooledSeats seats left'
                    : 'A fresh auto from the stand',
        eta: _eta('SHARED'),
        price: '₹$_sharedFare',
        onTap: () => setState(() => _rideType = 'SHARED'),
        trailingExtra: _rideType == 'SHARED'
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                _StepButton(
                  icon: Icons.remove,
                  onTap: _seats > 1
                      ? () {
                          setState(() => _seats--);
                          _onSelectionChanged();
                        }
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text('$_seats seat${_seats == 1 ? '' : 's'}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                _StepButton(
                  icon: Icons.add,
                  onTap: _seats < 4
                      ? () {
                          setState(() => _seats++);
                          _onSelectionChanged();
                        }
                      : null,
                ),
              ])
            : null,
      ),
      const SizedBox(height: 10),
      _RideOption(
        selected: _rideType == 'PRIVATE',
        enabled: a?.privateAvailable ?? false,
        icon: Icons.electric_rickshaw_rounded,
        title: 'Private Auto',
        subtitle: a == null
            ? 'Checking…'
            : a.privateAvailable
                ? 'The whole auto, just for you'
                : 'No free autos right now',
        eta: _eta('PRIVATE'),
        price: '₹$_privateFare',
        onTap: () => setState(() => _rideType = 'PRIVATE'),
      ),
      const SizedBox(height: 18),
      FilledButton(
        onPressed: _booking || _checkingAvailability || a == null || !a.hasAnyAuto ? null : _book,
        child: _booking
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
            : Text(_rideType == 'PRIVATE'
                ? 'Book Private Auto · ₹$_privateFare'
                : 'Book Shared Auto · ₹$_sharedFare'),
      ),
    ];
  }
}

class _RideOption extends StatelessWidget {
  final bool selected, enabled;
  final IconData icon;
  final String title, subtitle, eta, price;
  final VoidCallback onTap;
  final Widget? trailingExtra;

  const _RideOption({
    required this.selected,
    required this.enabled,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.eta,
    required this.price,
    required this.onTap,
    this.trailingExtra,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? AppColors.redSoft : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? AppColors.red : AppColors.line, width: selected ? 2 : 1.2),
          ),
          child: Column(children: [
            Row(children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: selected ? AppColors.red : AppColors.canvas,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: selected ? Colors.white : AppColors.ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(width: 8),
                    if (eta != '—')
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(6)),
                        child: Text('$eta away',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted)),
                      ),
                  ]),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ]),
              ),
              Text(price, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            ]),
            if (trailingExtra != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: trailingExtra!),
            ],
          ]),
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _StepButton({required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: onTap == null ? AppColors.line : AppColors.red, width: 1.5),
          ),
          child: Icon(icon, size: 18, color: onTap == null ? AppColors.line : AppColors.red),
        ),
      );
}

class _Pill extends StatelessWidget {
  final Widget child;
  const _Pill({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(30),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 12, offset: Offset(0, 3))],
        ),
        child: child,
      );
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.white,
          shape: const CircleBorder(),
          elevation: 3,
          shadowColor: const Color(0x33000000),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(11), child: Icon(icon, size: 22)),
          ),
        ),
      );
}

/// Searchable stop list with stars for saved places.
class _PlacePicker extends StatefulWidget {
  final String title;
  final List<CampusLocation> locations;
  final List<String> saved;
  final String? exclude;
  final Future<List<String>> Function(String id) onToggleSaved;

  const _PlacePicker({
    required this.title,
    required this.locations,
    required this.saved,
    required this.exclude,
    required this.onToggleSaved,
  });

  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  String _query = '';
  late List<String> _saved = widget.saved;

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final items = widget.locations
        .where((l) => l.id != widget.exclude && (q.isEmpty || l.name.toLowerCase().contains(q)))
        .toList()
      ..sort((a, b) {
        final sa = _saved.contains(a.id) ? 0 : 1, sb = _saved.contains(b.id) ? 0 : 1;
        return sa != sb ? sa - sb : a.stopOrder.compareTo(b.stopOrder);
      });

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              TextField(
                autofocus: false,
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'Search campus stops',
                ),
              ),
            ]),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) {
                final l = items[i];
                final isSaved = _saved.contains(l.id);
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.place_rounded, color: AppColors.red),
                  ),
                  title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('Stop ${l.stopOrder} on the campus route'),
                  trailing: IconButton(
                    tooltip: isSaved ? 'Remove from saved' : 'Save place',
                    icon: Icon(isSaved ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: isSaved ? AppColors.star : AppColors.muted),
                    onPressed: () async {
                      final ids = await widget.onToggleSaved(l.id);
                      if (mounted) setState(() => _saved = ids);
                    },
                  ),
                  onTap: () => Navigator.of(context).pop(l),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
