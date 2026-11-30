import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/booking.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ride_actions.dart';
import 'student_trip_status_screen.dart';

/// The rider's trips, newest first, with a Rate button on finished rides.
class MyRidesScreen extends StatefulWidget {
  const MyRidesScreen({super.key});

  @override
  State<MyRidesScreen> createState() => _MyRidesScreenState();
}

class _MyRidesScreenState extends State<MyRidesScreen> {
  final _api = ApiService();
  late Future<List<BookingResult>> _rides = _api.myBookings();

  Future<void> _reload() async {
    setState(() => _rides = _api.myBookings());
    await _rides;
  }

  static ({String label, Color color}) _status(BookingResult b) => switch (b.status) {
        BookingStatus.pending => (label: 'Awaiting payment', color: Colors.orange),
        BookingStatus.paid => (label: 'Auto on the way', color: Colors.blue),
        BookingStatus.onboard => (label: 'On ride', color: Colors.green),
        BookingStatus.completed => (label: 'Completed', color: Colors.grey),
        BookingStatus.cancelled => (label: 'Cancelled', color: Colors.red),
        _ => (label: b.status, color: Colors.grey),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My rides')),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<List<BookingResult>>(
          future: _rides,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Could not load your rides: ${snap.error}', textAlign: TextAlign.center),
                ),
              ]);
            }
            final rides = snap.data!;
            if (rides.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 120),
                Icon(Icons.electric_rickshaw, size: 56, color: Colors.grey),
                SizedBox(height: 12),
                Text('No rides yet. Book your first one!', textAlign: TextAlign.center),
              ]);
            }
            final when = DateFormat('d MMM, h:mm a');
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rides.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final b = rides[i];
                final s = _status(b);
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      if (b.isCompleted || b.isCancelled) {
                        await _showReceipt(context, b);
                        return;
                      }
                      await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => StudentTripStatusScreen(
                            booking: b, pickupName: b.pickupName, dropName: b.dropName),
                      ));
                      _reload();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                              child: Text('${b.pickupName} → ${b.dropName}',
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                            ),
                            Text('₹${b.fare}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          ]),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (b.createdAt != null) when.format(b.createdAt!),
                              if (!b.isPrivate) '${b.seats} seat${b.seats == 1 ? '' : 's'}',
                              b.isPrivate ? 'Private' : (b.pooled ? 'Shared · pooled' : 'Shared'),
                            ].join(' · '),
                            style: const TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                          const SizedBox(height: 8),
                          Row(children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: s.color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(s.label,
                                  style: TextStyle(color: s.color, fontSize: 12, fontWeight: FontWeight.w600)),
                            ),
                            const Spacer(),
                            if (b.rating != null)
                              Row(children: [
                                for (var k = 1; k <= 5; k++)
                                  Icon(k <= b.rating! ? Icons.star_rounded : Icons.star_outline_rounded,
                                      size: 18, color: AppColors.star),
                              ])
                            else if (b.canRate)
                              TextButton.icon(
                                onPressed: () async {
                                  final updated = await showRateRideDialog(context, b);
                                  if (updated != null) _reload();
                                },
                                icon: const Icon(Icons.star_outline_rounded),
                                label: const Text('Rate'),
                              ),
                          ]),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Uber-style receipt for a finished ride.
Future<void> _showReceipt(BuildContext context, BookingResult b) {
  final when = DateFormat('EEE d MMM yyyy, h:mm a');
  Widget line(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Text(k, style: TextStyle(color: bold ? AppColors.ink : AppColors.muted, fontWeight: bold ? FontWeight.w800 : null)),
          const Spacer(),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: bold ? 18 : 14)),
        ]),
      );
  final perSeat = b.seats == 0 ? b.fare : b.fare ~/ b.seats;
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: AppColors.redSoft, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.receipt_long_rounded, color: AppColors.red),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b.isCancelled ? 'Cancelled ride' : 'Ride receipt',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                if (b.createdAt != null)
                  Text(when.format(b.createdAt!), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              ]),
            ),
          ]),
          const SizedBox(height: 18),
          Row(children: [
            Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Text(b.pickupName, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 4), child: Container(width: 2, height: 16, color: AppColors.line))),
          Row(children: [
            Container(width: 10, height: 10, color: AppColors.red),
            const SizedBox(width: 12),
            Text(b.dropName, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
          const Divider(height: 30),
          line('Ride type', b.isPrivate ? 'Private Auto' : 'Shared Auto'),
          if (b.isPrivate)
            line('Flat fare', '₹${b.fare}')
          else
            line('${b.seats} seat${b.seats == 1 ? '' : 's'} × ₹$perSeat', '₹${b.fare}'),
          line('Booking ID', b.bookingId.substring(0, 8).toUpperCase()),
          const Divider(height: 24),
          b.isCancelled ? line('Charged', '₹0', bold: true) : line('Total paid (UPI)', '₹${b.fare}', bold: true),
          if (b.rating != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              const Text('Your rating', style: TextStyle(color: AppColors.muted)),
              const Spacer(),
              for (var k = 1; k <= 5; k++)
                Icon(k <= b.rating! ? Icons.star_rounded : Icons.star_outline_rounded, size: 18, color: AppColors.star),
            ]),
          ],
          const SizedBox(height: 18),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
        ]),
      ),
    ),
  );
}
