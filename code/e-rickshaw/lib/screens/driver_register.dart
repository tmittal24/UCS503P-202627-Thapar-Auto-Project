// ignore_for_file: use_build_context_synchronously

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../database.dart';
import '../theme/app_theme.dart';
import '../widgets/widget.dart';

/// Collected once, after the number is confirmed. No email, no password —
/// the verified phone number is the driver's identity.
class DriverRegister extends StatefulWidget {
  const DriverRegister({super.key});

  @override
  State<DriverRegister> createState() => _DriverRegisterState();
}

class _DriverRegisterState extends State<DriverRegister> {
  late final Databases db;
  final _name = TextEditingController();
  final _plate = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    db = Databases();
    db.initialise();
  }

  @override
  void dispose() {
    _name.dispose();
    _plate.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: AppColors.textPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
        ),
        margin: const EdgeInsets.all(AppSpacing.md),
      ));
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) return _toast('Enter your name');
    if (_plate.text.trim().isEmpty) return _toast('Enter your number plate');

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return _toast('Your session expired. Sign in again.');

    setState(() => _busy = true);
    // The phone number comes from the verified token, never from a text field —
    // a driver must not be able to register under someone else's number.
    final phone = (user.phoneNumber ?? '').replaceFirst('+91', '');
    await db.create_driver_phone(
      _name.text.trim(),
      user.uid,
      phone,
      _plate.text.trim().toUpperCase(),
    );
    // DriverGate is listening; it will move us on by itself.
  }

  @override
  Widget build(BuildContext context) {
    final phone =
        (FirebaseAuth.instance.currentUser?.phoneNumber ?? '').replaceFirst('+91', '');

    return AppScaffold(
      showBack: false,
      child: ListView(
        padding:
            const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.xl),
        children: [
          const Text('Register as a driver', style: AppText.display),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Your number +91 $phone is confirmed. The estate office will '
            'approve you before you can take rides.',
            style: AppText.bodyMuted,
          ),
          const SizedBox(height: AppSpacing.xl),
          AppTextField(
            label: 'Full name',
            hint: 'Your name',
            controller: _name,
            prefixIcon: Icons.person_outline,
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Number plate',
            hint: 'PB 11 AB 1234',
            controller: _plate,
            prefixIcon: Icons.confirmation_number_outlined,
          ),
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(
            label: 'Submit for approval',
            loading: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
