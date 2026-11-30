import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/booking.dart';
import '../../models/driver.dart';
import '../../models/location.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/campus_map.dart';
import '../../widgets/ride_actions.dart';
import 'student_home_screen.dart';

/// The rider's live ride, Rapido-style: map on top, then a sheet with the
/// boarding OTP, the driver card (number plate, rating, call), and the
/// actions that fit the ride's state. The booking is polled every 5 seconds.
///
/// The auto's position on the map is simulated along the campus route; the
/// system has no GPS feed from drivers' phones yet.
class StudentTripStatusScreen extends StatefulWidget {
  final BookingResult booking;
  final String pickupName;
  final String dropName;

  const StudentTripStatusScreen({
    super.key,
    required this.booking,
    required this.pickupName,
    required this.dropName,
    this.driver,
  });

  /// The driver, if the caller already has it; otherwise it's fetched.
  final DriverInfo? driver;

  @override
  State<StudentTripStatusScreen> createState() => _StudentTripStatusScreenState();
}

class _StudentTripStatusScreenState extends State<StudentTripStatusScreen> {
  final _api = ApiService();
  late BookingResult _booking = widget.booking;
  late final Future<List<CampusLocation>> _stops = _api.getLocations();
  late DriverInfo? _driver = widget.driver;
  Timer? _poller;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _api.getBookingDriver(_booking.bookingId).then((d) {
      if (mounted) setState(() => _driver = d);
    }).catchError((_) {});
    _poller = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _poller?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final b = await _api.getBooking(_booking.bookingId);
      if (!mounted) return;
      final justFinished = !_booking.isCompleted && b.isCompleted;
      setState(() => _booking = b);
      if (b.isCompleted || b.isCancelled) _poller?.cancel();
      if (justFinished && b.canRate) _rate();
    } catch (_) {
      // transient network failure: the next tick retries
    }
  }

  Future<void> _cancel() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this ride?'),
        content: const Text('Your seat goes back to other students.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep ride')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel ride'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final b = await _api.cancelBooking(_booking.bookingId);
      if (mounted) setState(() => _booking = b);
      _poller?.cancel();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rate() async {
    final updated = await showRateRideDialog(context, _booking);
    if (updated != null && mounted) {
      setState(() => _booking = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thanks for the rating!')));
    }
  }

  String get _tripSummary {
    final d = _driver;
    return 'I\'m on a Thapar Auto ride: ${widget.pickupName} → ${widget.dropName}. '
        '${d == null ? '' : 'Driver ${d.name}, ${d.vehicleNumber ?? ''} (${d.phone}). '}'
        'Booking ${_booking.bookingId.substring(0, 8)}.';
  }

  void _sos() => showSosSheet(context, tripSummary: _tripSummary);

  Future<void> _callDriver() async {
    final phone = _driver?.phone;
    if (phone == null) return;
    final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Call ${_driver!.name} on $phone')));
    }
  }

  Future<void> _share() async {
    await Clipboard.setData(ClipboardData(text: _tripSummary));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Trip details copied. Paste them to a friend.')));
    }
  }

  void _home() => Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
        (route) => false,
      );

  (String, String, Color) get _status {
    final b = _booking;
    if (b.isCancelled) return ('Ride cancelled', 'Your seat was released.', AppColors.muted);
    if (b.isCompleted) return ('You\'ve arrived', 'Hope it was a smooth ride.', AppColors.green);
    if (b.isOnboard) return ('On the way to ${widget.dropName}', 'OTP verified. Sit back.', AppColors.green);
    return ('Auto arriving', 'Meet your driver at ${widget.pickupName}', AppColors.red);
  }

  @override
  Widget build(BuildContext context) {
    final b = _booking;
    final (title, sub, colour) = _status;
    final live = b.isWaitingForPickup || b.isOnboard;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: LayoutBuilder(builder: (context, box) {
        final mapH = b.isCancelled ? MediaQuery.of(context).padding.top + 70 : box.maxHeight * 0.42;
        return Column(children: [
          SizedBox(
            height: mapH,
            child: Stack(children: [
              if (!b.isCancelled)
                Positioned.fill(
                  child: FutureBuilder<List<CampusLocation>>(
                    future: _stops,
                    builder: (context, snap) => !snap.hasData
                        ? const Center(child: CircularProgressIndicator())
                        : CampusMap(
                            stops: snap.data!,
                            pickupId: b.pickupId,
                            dropId: b.dropId,
                            mode: CampusMapMode.trip,
                            height: mapH,
                            borderRadius: 0,
                            showOverlay: false,
                            fitPadding: const EdgeInsets.fromLTRB(40, 80, 40, 30),
                          ),
                  ),
                ),
              // floating top buttons
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Row(children: [
                    _CircleBtn(icon: Icons.arrow_back_rounded, onTap: _home, tooltip: 'Back to home'),
                    const Spacer(),
                    if (live)
                      Material(
                        color: AppColors.red,
                        borderRadius: BorderRadius.circular(30),
                        elevation: 3,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(30),
                          onTap: _sos,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.warning_rounded, color: Colors.white, size: 20),
                              SizedBox(width: 6),
                              Text('SOS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ]),
          ),
          // the ride sheet
          Expanded(
            child: Material(
              color: AppColors.canvas,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                children: [
                  // status header
                  Row(children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: colour, shape: BoxShape.circle)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    ),
                    if (b.isWaitingForPickup)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(8)),
                        child: const Text('~3 min',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                      ),
                  ]),
                  Padding(
                    padding: const EdgeInsets.only(left: 20, top: 2),
                    child: Text(sub, style: const TextStyle(color: AppColors.muted)),
                  ),
                  const SizedBox(height: 16),

                  if (b.isWaitingForPickup && b.otp != null) ...[
                    _OtpCard(otp: b.otp!),
                    const SizedBox(height: 12),
                  ],

                  if (_driver != null) ...[
                    _DriverCard(
                      driver: _driver!,
                      live: live,
                      onCall: _callDriver,
                      onShare: _share,
                      onSos: _sos,
                    ),
                    const SizedBox(height: 12),
                  ],

                  _TripCard(booking: b, pickupName: widget.pickupName, dropName: widget.dropName),

                  if (b.isCompleted && b.rating != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.star_rounded, color: AppColors.star),
                        title: Text('You rated this ride ${b.rating} star${b.rating == 1 ? '' : 's'}'),
                        subtitle: b.feedback == null ? null : Text('"${b.feedback}"'),
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  if (b.canRate)
                    FilledButton.icon(
                        onPressed: _rate, icon: const Icon(Icons.star_rounded), label: const Text('Rate your ride')),
                  if (b.isWaitingForPickup)
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _cancel,
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('Cancel ride'),
                    ),
                  if (b.isCompleted || b.isCancelled) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _home, child: const Text('Book another ride')),
                  ],
                ],
              ),
            ),
          ),
        ]);
      }),
    );
  }
}

class _OtpCard extends StatelessWidget {
  final String otp;
  const _OtpCard({required this.otp});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [AppColors.red, AppColors.redDark]),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(children: [
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('START OTP',
                  style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1.2)),
              SizedBox(height: 4),
              Text('Tell this to your driver when you board',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ]),
          ),
          Semantics(
            label: 'OTP ${otp.split('').join(' ')}',
            excludeSemantics: true,
            child: Row(
              children: [
                for (final d in otp.split(''))
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    width: 34,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                    child: Text(d,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.ink)),
                  ),
              ],
            ),
          ),
        ]),
      );
}

class _DriverCard extends StatelessWidget {
  final DriverInfo driver;
  final bool live;
  final VoidCallback onCall, onShare, onSos;
  const _DriverCard(
      {required this.driver, required this.live, required this.onCall, required this.onShare, required this.onSos});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Row(children: [
            Stack(clipBehavior: Clip.none, children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppColors.redSoft,
                child: Text(driver.name.isEmpty ? '?' : driver.name[0],
                    style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w800, fontSize: 20)),
              ),
              Positioned(
                bottom: -6,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.star_rounded, size: 12, color: AppColors.star),
                      Text(driver.rating == null ? 'New' : driver.rating!.toStringAsFixed(1),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ),
            ]),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(driver.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text('E-auto · ${driver.capacity}-seater'
                    '${driver.ratingCount > 0 ? ' · ${driver.ratingCount} rating${driver.ratingCount == 1 ? '' : 's'}' : ''}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              ]),
            ),
            if (driver.vehicleNumber != null) _NumberPlate(driver.vehicleNumber!),
          ]),
          if (live) ...[
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: _ActionTile(icon: Icons.call_rounded, label: 'Call', onTap: onCall)),
              const SizedBox(width: 10),
              Expanded(child: _ActionTile(icon: Icons.share_rounded, label: 'Share trip', onTap: onShare)),
              const SizedBox(width: 10),
              Expanded(child: _ActionTile(icon: Icons.shield_rounded, label: 'Safety', onTap: onSos, danger: true)),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Indian-style number plate: white plate, black border, blue IND strip.
class _NumberPlate extends StatelessWidget {
  final String number;
  const _NumberPlate(this.number);

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: AppColors.ink, width: 1.6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 14,
            height: 30,
            decoration: const BoxDecoration(
              color: Color(0xFF1E40AF),
              borderRadius: BorderRadius.horizontal(left: Radius.circular(3)),
            ),
            alignment: Alignment.center,
            child: const RotatedBox(
              quarterTurns: 3,
              child: Text('IND', style: TextStyle(color: Colors.white, fontSize: 7, fontWeight: FontWeight.w800)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(number.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 0.8)),
          ),
        ]),
      );
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  const _ActionTile({required this.icon, required this.label, required this.onTap, this.danger = false});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: danger ? AppColors.redSoft : AppColors.canvas,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(children: [
            Icon(icon, color: danger ? AppColors.red : AppColors.ink),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 12, color: danger ? AppColors.red : AppColors.ink)),
          ]),
        ),
      );
}

class _TripCard extends StatelessWidget {
  final BookingResult booking;
  final String pickupName, dropName;
  const _TripCard({required this.booking, required this.pickupName, required this.dropName});

  @override
  Widget build(BuildContext context) {
    final b = booking;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Expanded(child: Text(pickupName, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Container(width: 2, height: 18, color: AppColors.line),
          ),
          Row(children: [
            Container(width: 10, height: 10, color: AppColors.red),
            const SizedBox(width: 12),
            Expanded(child: Text(dropName, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
          const Divider(height: 26),
          Row(children: [
            Text(b.isPrivate ? 'Private Auto' : 'Shared · ${b.seats} seat${b.seats == 1 ? '' : 's'}',
                style: const TextStyle(color: AppColors.muted)),
            const Spacer(),
            Text('₹${b.fare}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          ]),
        ]),
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  const _CircleBtn({required this.icon, required this.onTap, required this.tooltip});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.white,
          shape: const CircleBorder(),
          elevation: 3,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(11), child: Icon(icon)),
          ),
        ),
      );
}
