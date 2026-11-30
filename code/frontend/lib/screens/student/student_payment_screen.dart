import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../config/api_config.dart';
import '../../models/booking.dart';
import '../../models/driver.dart';
import '../../services/api_service.dart';
import '../../widgets/primary_button.dart';
import 'student_trip_status_screen.dart';

class StudentPaymentScreen extends StatefulWidget {
  final BookingResult booking;
  final String pickupName;
  final String dropName;

  const StudentPaymentScreen({
    super.key,
    required this.booking,
    required this.pickupName,
    required this.dropName,
  });

  @override
  State<StudentPaymentScreen> createState() => _StudentPaymentScreenState();
}

class _StudentPaymentScreenState extends State<StudentPaymentScreen> {
  final _api = ApiService();
  bool _paying = false;
  String? _error;

  DriverInfo? _driver;
  bool _loadingDriver = true;
  String? _driverLoadError;

  @override
  void initState() {
    super.initState();
    _loadDriver();
  }

  Future<void> _loadDriver() async {
    try {
      final driver = await _api.getBookingDriver(widget.booking.bookingId);
      if (!mounted) return;
      setState(() {
        _driver = driver;
        _loadingDriver = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _driverLoadError = 'Could not load driver details.';
        _loadingDriver = false;
      });
    }
  }

  // IMPORTANT — read before wiring up real payments:
  // This screen currently calls POST /bookings/:id/pay directly, which just
  // flips the booking to PAID in the database. That is fine for demoing the
  // matching/queue logic, but it is NOT a real payment: no money moves
  // automatically — the student pays the driver directly via the UPI QR code
  // shown above, and this button is just the student self-confirming they did.
  //
  // To make this fully verified (rather than self-reported):
  //   1. Integrate a gateway SDK here (Razorpay, Cashfree, PhonePe, etc.)
  //      using widget.booking.fare as the amount, routed to each driver's
  //      linked payout account (Razorpay Route / a marketplace split).
  //   2. The gateway's SERVER-SIDE webhook — not this screen — should call
  //      /bookings/:id/pay once it confirms the money actually moved.
  //   3. Remove the direct client call below once the webhook exists.
  Future<void> _pay() async {
    setState(() {
      _paying = true;
      _error = null;
    });
    try {
      await _api.confirmPayment(widget.booking.bookingId);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => StudentTripStatusScreen(
            booking: widget.booking,
            pickupName: widget.pickupName,
            dropName: widget.dropName,
          ),
        ),
      );
    } catch (e) {
      setState(() => _error = 'Payment failed: $e');
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm & Pay')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _row('Pickup', widget.pickupName),
                    _row('Drop', widget.dropName),
                    b.isPrivate ? _row('Ride', 'Private Auto (whole auto)') : _row('Seats', '${b.seats}'),
                    _row(b.pooled ? 'Auto' : 'Auto (newly dispatched)', 'Assigned'),
                    const Divider(height: 24),
                    _row('Fare', '₹${b.fare}', bold: true),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            _DriverCard(
              loading: _loadingDriver,
              error: _driverLoadError,
              driver: _driver,
              onRetry: () {
                setState(() => _loadingDriver = true);
                _loadDriver();
              },
            ),
            const SizedBox(height: 24),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            PrimaryButton(
              label: 'I\'ve Paid ₹${b.fare} — Confirm Seat',
              icon: Icons.payment,
              loading: _paying,
              onPressed: _pay,
            ),
            const SizedBox(height: 12),
            const Text(
              'Scan the driver\'s QR code above to pay via UPI, then tap the button to confirm your seat.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal, fontSize: bold ? 18 : 14)),
        ],
      ),
    );
  }
}

class _DriverCard extends StatelessWidget {
  final bool loading;
  final String? error;
  final DriverInfo? driver;
  final VoidCallback onRetry;

  const _DriverCard({
    required this.loading,
    required this.error,
    required this.driver,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (error != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 8),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final d = driver;
    if (d == null) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.person, color: AppColors.red),
                const SizedBox(width: 8),
                Text('Your Driver', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                if (d.rating != null) ...[
                  const Icon(Icons.star_rounded, color: Color(0xFFF5A623), size: 18),
                  Text(' ${d.rating!.toStringAsFixed(1)} (${d.ratingCount})',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ] else
                  const Text('New driver', style: TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 12),
            _infoRow(Icons.badge_outlined, d.name),
            const SizedBox(height: 6),
            _infoRow(Icons.phone_outlined, d.phone),
            if (d.vehicleNumber != null && d.vehicleNumber!.isNotEmpty) ...[
              const SizedBox(height: 6),
              _infoRow(Icons.directions_car_outlined, d.vehicleNumber!),
            ],
            if (d.qrCodeUrl != null) ...[
              const SizedBox(height: 16),
              const Text('Scan to pay via UPI', style: TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 8),
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    '${ApiConfig.filesBaseUrl}${d.qrCodeUrl}',
                    height: 220,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Could not load QR code image.', style: TextStyle(color: Colors.grey)),
                    ),
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      );
                    },
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey.shade600),
        const SizedBox(width: 8),
        Text(text, style: const TextStyle(fontSize: 14)),
      ],
    );
  }
}
