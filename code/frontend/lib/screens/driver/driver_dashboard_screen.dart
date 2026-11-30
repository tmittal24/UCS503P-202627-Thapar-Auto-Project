import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../models/auto.dart';
import '../../models/booking.dart';
import '../../models/driver.dart';
import '../../models/location.dart';
import '../../widgets/campus_map.dart';
import '../../services/api_service.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';

class DriverDashboardScreen extends StatefulWidget {
  const DriverDashboardScreen({super.key});

  @override
  State<DriverDashboardScreen> createState() => _DriverDashboardScreenState();
}

class _DriverDashboardScreenState extends State<DriverDashboardScreen> {
  final _api = ApiService();
  // Stops change rarely; fetch once rather than on every 5-second refresh.
  late final Future<List<CampusLocation>> _stops = _api.getLocations();
  Timer? _poller;

  AutoInfo? _auto;
  List<TripBooking> _bookings = [];
  int? _queuePosition;
  DriverEarnings? _earnings;
  bool _completing = false;
  bool _switching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
    // Poll for updates (new pooled bookings, queue movement) every 5s.
    // A production build would use WebSocket push instead — see README.
    _poller = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _poller?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      // Every driver route acts on the signed-in driver's own auto, resolved
      // server-side from the session, so no auto id is sent from here.
      final auto = await _api.getMyAuto();
      final bookings = auto.isEnroute ? await _api.getMyManifest() : <TripBooking>[];
      final position = auto.isIdle ? await _api.getMyQueuePosition() : null;
      final earnings = await _api.getEarnings();
      if (!mounted) return;
      setState(() {
        _auto = auto;
        _bookings = bookings;
        _queuePosition = position;
        _earnings = earnings;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not refresh status.');
    }
  }

  /// Re-uploads the UPI QR. Sign-in treats a failed upload as non-fatal, so
  /// this is the driver's way to fix it — without a QR, riders cannot pay.
  Future<void> _uploadQr() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;
    try {
      await _api.uploadQrCode(picked);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('UPI QR code updated.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('QR upload failed: $e')),
      );
    }
  }

  /// Asks for the OTP the passenger shows, then starts their ride.
  Future<void> _startRide(TripBooking b) async {
    final otp = await showDialog<String>(
      context: context,
      builder: (ctx) => _OtpDialog(passenger: b.passengerName),
    );
    if (otp == null || !mounted) return;
    try {
      await _api.boardPassenger(b.bookingId, otp);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${b.passengerName} is on board. Ride started.')));
      await _refresh();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _completeTrip() async {
    setState(() => _completing = true);
    try {
      await _api.completeTrip();
      await _refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  /// Online/offline, like a Rapido Captain. Offline drivers leave the queue
  /// and get no new riders; the server refuses it mid-trip.
  Future<void> _toggleOnline(bool online) async {
    setState(() => _switching = true);
    try {
      final auto = await _api.setOnline(online);
      if (!mounted) return;
      setState(() => _auto = auto);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(online ? 'You\'re online. Riders can book you.' : 'You\'re offline. Take a break.'),
      ));
      await _refresh();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final auto = _auto;
    final first = (appState.driverName ?? 'Captain').split(' ').first;
    final online = auto?.online ?? true;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: auto == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  // Captain header: name, online switch, earnings
                  Container(
                    padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 14, 12, 22),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: online
                            ? const [AppColors.red, AppColors.redDark]
                            : const [Color(0xFF4B5563), Color(0xFF1F2937)],
                      ),
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: Colors.white24,
                          child: Text(first.isEmpty ? '?' : first[0],
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('CAPTAIN',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                            Text(first,
                                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                          ]),
                        ),
                        IconButton(
                          icon: const Icon(Icons.qr_code_2_rounded, color: Colors.white),
                          tooltip: 'Update UPI QR code',
                          onPressed: _uploadQr,
                        ),
                        IconButton(
                          icon: const Icon(Icons.logout_rounded, color: Colors.white),
                          tooltip: 'Log out',
                          onPressed: () => appState.logout(),
                        ),
                      ]),
                      const SizedBox(height: 18),
                      _OnlineSwitch(
                        online: online,
                        busy: _switching || auto.isEnroute,
                        onChanged: _toggleOnline,
                        hint: auto.isEnroute ? 'Finish your trip to go offline' : null,
                      ),
                      if (_earnings != null) ...[
                        const SizedBox(height: 18),
                        _EarningsCard(earnings: _earnings!),
                      ],
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(_error!, style: const TextStyle(color: AppColors.red)),
                        ),
                      _StatusCard(auto: auto, queuePosition: _queuePosition),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: FutureBuilder<List<CampusLocation>>(
                          future: _stops,
                          builder: (context, snap) {
                            final stops = snap.data;
                            if (stops == null) return const SizedBox(height: 220);
                            String? idAt(int? order) {
                              for (final st in stops) {
                                if (st.stopOrder == order) return st.id;
                              }
                              return null;
                            }
                            final from = idAt(auto.currentStopOrder), to = idAt(auto.endStopOrder);
                            final onTrip = auto.isEnroute && from != null && to != null && from != to;
                            return CampusMap(
                              // a new trip restarts the animation; 5-second refreshes do not
                              key: ValueKey('${auto.status}-$from-$to'),
                              stops: stops,
                              pickupId: onTrip ? from : null,
                              dropId: onTrip ? to : null,
                              mode: onTrip ? CampusMapMode.trip : CampusMapMode.roaming,
                              height: 220,
                            );
                          },
                        ),
                      ),
                      if (auto.isEnroute) ...[
                        const SizedBox(height: 20),
                        Text('Riders this trip (${_bookings.length})',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        if (_bookings.isEmpty)
                          const Text('No riders yet.', style: TextStyle(color: AppColors.muted))
                        else
                          ..._bookings.map((b) => _RiderTile(booking: b, onStart: () => _startRide(b))),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: _completing ? null : _completeTrip,
                          icon: _completing
                              ? const SizedBox(
                                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.flag_rounded),
                          label: const Text('Complete trip'),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Completing the trip sends you to the back of the queue.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ]),
                  ),
                ],
              ),
            ),
    );
  }
}

class _OnlineSwitch extends StatelessWidget {
  final bool online, busy;
  final ValueChanged<bool> onChanged;
  final String? hint;
  const _OnlineSwitch({required this.online, required this.busy, required this.onChanged, this.hint});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: online ? AppColors.green : AppColors.muted, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(online ? 'You\'re online' : 'You\'re offline',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text(hint ?? (online ? 'Getting rides from the queue' : 'Go online to start earning'),
                  style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
          Switch(
            value: online,
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.green,
            onChanged: busy ? null : onChanged,
          ),
        ]),
      );
}

class _RiderTile extends StatelessWidget {
  final TripBooking booking;
  final VoidCallback onStart;
  const _RiderTile({required this.booking, required this.onStart});

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final onboard = b.status == BookingStatus.onboard;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: onboard ? const Color(0xFFE7F7EE) : AppColors.redSoft,
            child: Text(b.passengerName.isEmpty ? '?' : b.passengerName[0],
                style: TextStyle(color: onboard ? AppColors.green : AppColors.red, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.passengerName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 2),
              Text('${b.pickupName} → ${b.dropName}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              Text('${b.seats} seat${b.seats == 1 ? '' : 's'} · ₹${b.fare}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
          onboard
              ? const Chip(
                  avatar: Icon(Icons.check_circle_rounded, size: 16, color: AppColors.green),
                  label: Text('On board'),
                )
              : FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                  onPressed: onStart,
                  child: const Text('Enter OTP'),
                ),
        ]),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final AutoInfo auto;
  final int? queuePosition;
  const _StatusCard({required this.auto, required this.queuePosition});

  @override
  Widget build(BuildContext context) {
    final String title, sub;
    final IconData icon;
    if (!auto.online) {
      title = 'Offline';
      sub = 'You\'re out of the queue. No new rides.';
      icon = Icons.bedtime_rounded;
    } else if (auto.isEnroute) {
      title = 'On a trip · ${auto.direction == 'BACKWARD' ? 'Inbound' : 'Outbound'}';
      sub = '${auto.seatsBooked} of ${auto.capacity} seats filled';
      icon = Icons.electric_rickshaw_rounded;
    } else {
      title = queuePosition == 1 ? 'You\'re next in line' : 'In queue${queuePosition == null ? '' : ' · #$queuePosition'}';
      sub = 'You\'ll be dispatched automatically when a rider books.';
      icon = Icons.hourglass_top_rounded;
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: AppColors.redSoft, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: AppColors.red),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 2),
              Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            ]),
          ),
          if (auto.isEnroute)
            SizedBox(
              width: 44,
              height: 44,
              child: Stack(alignment: Alignment.center, children: [
                CircularProgressIndicator(
                  value: auto.capacity == 0 ? 0 : auto.seatsBooked / auto.capacity,
                  strokeWidth: 5,
                  backgroundColor: AppColors.line,
                  color: AppColors.red,
                ),
                Text('${auto.seatsBooked}/${auto.capacity}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Today's earnings at a glance, like a Rapido Captain card.
class _EarningsCard extends StatelessWidget {
  final DriverEarnings earnings;
  const _EarningsCard({required this.earnings});

  @override
  Widget build(BuildContext context) {
    Widget stat(String value, String label) => Expanded(
          child: Column(children: [
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(children: [
        const Text("Today's earnings", style: TextStyle(color: Colors.white70, fontSize: 13)),
        const SizedBox(height: 4),
        Text('₹${earnings.todayEarnings}',
            style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Row(children: [
          stat('${earnings.todayRides}', 'rides today'),
          stat(earnings.rating == null ? 'New' : '★ ${earnings.rating!.toStringAsFixed(1)}',
              earnings.ratingCount == 0 ? 'no ratings yet' : '${earnings.ratingCount} rating${earnings.ratingCount == 1 ? "" : "s"}'),
          stat('₹${earnings.totalEarnings}', 'all time'),
        ]),
      ]),
    );
  }
}

/// Four-digit OTP entry for starting a passenger's ride.
class _OtpDialog extends StatefulWidget {
  final String passenger;
  const _OtpDialog({required this.passenger});

  @override
  State<_OtpDialog> createState() => _OtpDialogState();
}

class _OtpDialogState extends State<_OtpDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Start ${widget.passenger}\'s ride'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Ask the passenger for the 4-digit OTP shown in their app.'),
        const SizedBox(height: 12),
        TextField(
          controller: _ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 4,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 28, letterSpacing: 10, fontWeight: FontWeight.bold),
          decoration: const InputDecoration(counterText: '', hintText: '••••', border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
          onSubmitted: (v) {
            if (v.trim().length == 4) Navigator.of(context).pop(v.trim());
          },
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: _ctrl.text.trim().length == 4 ? () => Navigator.of(context).pop(_ctrl.text.trim()) : null,
          child: const Text('Start ride'),
        ),
      ],
    );
  }
}
