import 'package:flutter/material.dart';

class SeatSelector extends StatelessWidget {
  final int seats;
  final int maxSeats;
  final ValueChanged<int> onChanged;

  const SeatSelector({
    super.key,
    required this.seats,
    required this.onChanged,
    this.maxSeats = 4, // a single student booking more than 4 seats is unusual; adjust if needed
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Text('Seats', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
        const Spacer(),
        IconButton(
          onPressed: seats > 1 ? () => onChanged(seats - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Text('$seats', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        IconButton(
          onPressed: seats < maxSeats ? () => onChanged(seats + 1) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
