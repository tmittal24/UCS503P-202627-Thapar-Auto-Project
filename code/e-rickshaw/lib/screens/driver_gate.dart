import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../database.dart';
import '../theme/app_theme.dart';
import 'driver_card/DriverOptions.dart';
import 'driver_pending.dart';
import 'driver_register.dart';

/// Decides where a phone-authenticated driver belongs.
///
///   no drivers/{uid} document  -> collect name and number plate
///   verified == false          -> waiting room
///   verified == true           -> the ride feed
///
/// Listening rather than reading once, so a driver sitting on the waiting
/// screen moves the moment the estate office approves him — no refresh, no
/// "close and reopen the app".
class DriverGate extends StatefulWidget {
  const DriverGate({super.key});

  @override
  State<DriverGate> createState() => _DriverGateState();
}

class _DriverGateState extends State<DriverGate> {
  late final Databases db;
  late final String _uid;

  @override
  void initState() {
    super.initState();
    db = Databases();
    db.initialise();
    _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>?>(
      stream: db.watch_driver(_uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        final driver = snapshot.data;
        if (driver == null) return const DriverRegister();
        if (driver['verified'] != true) {
          return DriverPending(name: driver['name'] as String? ?? '');
        }
        return const DriverOptions();
      },
    );
  }
}
