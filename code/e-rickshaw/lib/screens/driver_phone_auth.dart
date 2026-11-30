// ignore_for_file: use_build_context_synchronously

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../widgets/widget.dart';
import 'driver_gate.dart';

/// Driver sign-in by mobile number.
///
/// One entry point for both new and returning drivers. A driver should not have
/// to know whether he is "signing up" or "logging in" — he types his number,
/// types the code, and the app works out the rest in DriverGate.
class DriverPhoneAuth extends StatefulWidget {
  const DriverPhoneAuth({super.key});

  @override
  State<DriverPhoneAuth> createState() => _DriverPhoneAuthState();
}

enum _Step { number, code }

class _DriverPhoneAuthState extends State<DriverPhoneAuth> {
  final _auth = FirebaseAuth.instance;
  final _number = TextEditingController();
  final _code = TextEditingController();

  _Step _step = _Step.number;
  bool _busy = false;
  String? _verificationId;
  int? _resendToken;
  int _secondsLeft = 0;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    _number.dispose();
    _code.dispose();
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

  void _startResendCountdown() {
    _ticker?.cancel();
    setState(() => _secondsLeft = 45);
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  String _readable(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-phone-number':
        return 'That mobile number is not valid.';
      case 'too-many-requests':
        return 'Too many attempts from this device. Try again later.';
      case 'quota-exceeded':
        // Spark has a tight daily SMS allowance; this is the message that
        // tells you it has run out rather than that the code was wrong.
        return 'Daily SMS limit reached. Try again tomorrow or contact the office.';
      case 'invalid-verification-code':
        return 'Wrong code. Check the SMS and try again.';
      case 'session-expired':
        return 'That code expired. Ask for a new one.';
      default:
        return 'Could not send the code. Check your signal and try again.';
    }
  }

  Future<void> _sendCode({bool resend = false}) async {
    final digits = _number.text.trim();
    if (digits.length != 10) {
      _toast('Enter your 10-digit mobile number');
      return;
    }

    setState(() => _busy = true);

    await _auth.verifyPhoneNumber(
      phoneNumber: '+91$digits',
      forceResendingToken: resend ? _resendToken : null,
      timeout: const Duration(seconds: 60),

      // Android can read the SMS itself and sign in with no typing at all.
      // When that fires there is nothing left for the driver to do.
      verificationCompleted: (PhoneAuthCredential credential) async {
        try {
          await _auth.signInWithCredential(credential);
          if (mounted) _goToGate();
        } on FirebaseAuthException catch (e) {
          if (mounted) _toast(_readable(e));
        }
      },

      verificationFailed: (FirebaseAuthException e) {
        if (!mounted) return;
        setState(() => _busy = false);
        _toast(_readable(e));
      },

      codeSent: (String verificationId, int? resendToken) {
        if (!mounted) return;
        setState(() {
          _verificationId = verificationId;
          _resendToken = resendToken;
          _step = _Step.code;
          _busy = false;
        });
        _startResendCountdown();
      },

      codeAutoRetrievalTimeout: (String verificationId) {
        if (mounted) setState(() => _verificationId = verificationId);
      },
    );
  }

  Future<void> _confirmCode() async {
    final id = _verificationId;
    if (id == null) return;
    if (_code.text.trim().length < 6) {
      _toast('Enter the 6-digit code');
      return;
    }

    setState(() => _busy = true);
    try {
      await _auth.signInWithCredential(
        PhoneAuthProvider.credential(
          verificationId: id,
          smsCode: _code.text.trim(),
        ),
      );
      if (mounted) _goToGate();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(_readable(e));
    }
  }

  void _goToGate() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const DriverGate()),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      child: ListView(
        padding:
            const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xl),
        children: [
          Center(
            child: Container(
              height: 116,
              width: 116,
              decoration: const BoxDecoration(
                color: AppColors.primarySoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                _step == _Step.number
                    ? Icons.phone_android
                    : Icons.sms_outlined,
                size: 54,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            _step == _Step.number ? 'Driver sign in' : 'Enter the code',
            style: AppText.display,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _step == _Step.number
                ? 'We will text you a 6-digit code. No email, no password.'
                : 'Sent to +91 ${_number.text}. It may take a few seconds.',
            style: AppText.bodyMuted,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xl),

          if (_step == _Step.number) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  height: 58,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.field),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Text('+91', style: AppText.body),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppTextField(
                    hint: '10-digit mobile number',
                    controller: _number,
                    keyboardType: TextInputType.phone,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Send code',
              loading: _busy,
              onPressed: () => _sendCode(),
            ),
          ] else ...[
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              autofocus: true,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: 14,
              ),
              decoration: const InputDecoration(counterText: '', hintText: '------'),
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Confirm',
              loading: _busy,
              onPressed: _confirmCode,
            ),
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: TextButton(
                onPressed: _secondsLeft > 0 || _busy
                    ? null
                    : () => _sendCode(resend: true),
                child: Text(_secondsLeft > 0
                    ? 'Resend code in $_secondsLeft s'
                    : 'Resend code'),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _step = _Step.number;
                          _code.clear();
                        }),
                child: const Text('Change number'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
