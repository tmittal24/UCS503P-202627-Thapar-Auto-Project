import 'package:flutter/material.dart';
import '../models/location.dart';

class LocationDropdown extends StatelessWidget {
  final String label;
  final List<CampusLocation> locations;
  final CampusLocation? value;
  final ValueChanged<CampusLocation?> onChanged;

  const LocationDropdown({
    super.key,
    required this.label,
    required this.locations,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<CampusLocation>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      items: locations
          .map((loc) => DropdownMenuItem(value: loc, child: Text(loc.name, overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged: onChanged,
      validator: (v) => v == null ? 'Required' : null,
    );
  }
}
