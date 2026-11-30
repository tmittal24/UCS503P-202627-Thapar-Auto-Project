import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/api_config.dart';
import '../models/booking.dart';
import '../services/api_service.dart';

/// Star rating for a completed ride. Returns the updated booking, or null if
/// the rider closed the dialog.
Future<BookingResult?> showRateRideDialog(BuildContext context, BookingResult booking) {
  return showDialog<BookingResult>(
    context: context,
    builder: (_) => _RateRideDialog(booking: booking),
  );
}

class _RateRideDialog extends StatefulWidget {
  final BookingResult booking;
  const _RateRideDialog({required this.booking});

  @override
  State<_RateRideDialog> createState() => _RateRideDialogState();
}

class _RateRideDialogState extends State<_RateRideDialog> {
  int _stars = 0;
  final _comment = TextEditingController();
  bool _saving = false;
  String? _error;

  static const _labels = ['', 'Poor', 'Okay', 'Good', 'Great', 'Excellent'];

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await ApiService()
          .rateBooking(widget.booking.bookingId, _stars, feedback: _comment.text.trim());
      if (mounted) Navigator.of(context).pop(updated);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rate your ride'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${widget.booking.pickupName} → ${widget.booking.dropName}',
              style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i star${i == 1 ? '' : 's'}',
                  onPressed: _saving ? null : () => setState(() => _stars = i),
                  icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                      size: 36, color: const Color(0xFFF5A623)),
                ),
            ],
          ),
          Text(_labels[_stars], style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          TextField(
            controller: _comment,
            maxLength: 300,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'Anything to add? (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
        ],
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(), child: const Text('Later')),
        FilledButton(
          onPressed: _stars == 0 || _saving ? null : _submit,
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Submit'),
        ),
      ],
    );
  }
}

/// SOS options during a ride: call for help, or copy the trip details to
/// share with a friend.
void showSosSheet(BuildContext context, {required String tripSummary}) {
  Future<void> call(String number) async {
    final ok = await launchUrl(Uri(scheme: 'tel', path: number));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not open the dialer. Call $number directly.')));
    }
  }

  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Need help?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('If you feel unsafe, call for help right away.', style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC41422),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => call(ApiConfig.emergencyNumber),
              icon: const Icon(Icons.call),
              label: const Text('Call emergency (${ApiConfig.emergencyNumber})'),
            ),
            if (ApiConfig.campusSecurityNumber.isNotEmpty) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => call(ApiConfig.campusSecurityNumber),
                icon: const Icon(Icons.shield_outlined),
                label: const Text('Call campus security'),
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: tripSummary));
                if (sheet.mounted) Navigator.of(sheet).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Trip details copied. Paste them to a friend.')));
                }
              },
              icon: const Icon(Icons.share_outlined),
              label: const Text('Copy trip details to share'),
            ),
          ],
        ),
      ),
    ),
  );
}
