import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../state/app_state.dart';
import '../../widgets/primary_button.dart';
import 'driver_dashboard_screen.dart';

/// Mobile number + password sign-in and registration for drivers.
class DriverLoginScreen extends StatefulWidget {
  const DriverLoginScreen({super.key});

  @override
  State<DriverLoginScreen> createState() => _DriverLoginScreenState();
}

class _DriverLoginScreenState extends State<DriverLoginScreen> {
  final _api = ApiService();
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _vehicle = TextEditingController();

  bool _registering = false;
  bool _obscure = true;
  bool _loading = false;
  String? _error;
  int _capacity = 4;

  XFile? _qrImage;
  Uint8List? _qrImageBytes; // preview that works on web too

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    _name.dispose();
    _vehicle.dispose();
    super.dispose();
  }

  Future<void> _pickQrImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() {
      _qrImage = picked;
      _qrImageBytes = bytes;
    });
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_registering && _qrImage == null) {
      setState(() => _error = 'Please upload your UPI QR code so students can pay you.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = _registering
          ? await _api.registerDriver(
              name: _name.text.trim(),
              phone: _phone.text.trim(),
              password: _password.text,
              capacity: _capacity,
              vehicleNumber: _vehicle.text.trim(),
            )
          : await _api.loginDriver(phone: _phone.text.trim(), password: _password.text);

      if (!mounted) return;
      await context.read<AppState>().loginDriver(
            driverId: result['driverId'] as String,
            name: result['name'] as String,
            phone: result['phone'] as String,
            autoId: result['autoId'] as String,
            sessionToken: result['sessionToken'] as String?,
          );

      // The QR upload needs the session that registration just created. A
      // failure is not fatal -- the dashboard has a button to retry it.
      if (_registering && _qrImage != null) {
        try {
          await _api.uploadQrCode(_qrImage!);
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('Account created, but the QR upload failed: $e. '
                  'Use the QR button on your dashboard to try again.'),
            ));
          }
        }
      }

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const DriverDashboardScreen()),
      );
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _field(String label, {String? prefix, Widget? suffix}) => InputDecoration(
        labelText: label,
        prefixText: prefix,
        suffixIcon: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_registering ? 'Register as Driver' : 'Driver Login')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumberNational],
                    decoration: _field('Mobile number', prefix: '+91 '),
                    validator: (v) {
                      final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                      return digits.length == 10 ? null : 'Enter your 10-digit mobile number';
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    decoration: _field(
                      'Password',
                      suffix: IconButton(
                        tooltip: _obscure ? 'Show password' : 'Hide password',
                        icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Enter your password';
                      if (_registering && v.length < 8) return 'Use at least 8 characters';
                      return null;
                    },
                  ),
                  if (_registering) ..._registrationFields(),
                  const SizedBox(height: 16),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
                    ),
                  PrimaryButton(
                    label: _registering ? 'Register & join queue' : 'Sign in',
                    icon: _registering ? Icons.local_taxi : Icons.login,
                    loading: _loading,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () => setState(() {
                              _registering = !_registering;
                              _error = null;
                            }),
                    child: Text(_registering
                        ? 'Already registered? Sign in'
                        : 'New driver? Register your auto'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _registrationFields() => [
        const SizedBox(height: 12),
        TextFormField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: _field('Full name'),
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _vehicle,
          textCapitalization: TextCapitalization.characters,
          decoration: _field('Vehicle number (optional)'),
        ),
        const SizedBox(height: 12),
        const Text('Auto capacity', style: TextStyle(fontWeight: FontWeight.w500)),
        const SizedBox(height: 4),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 4, label: Text('4-seater')),
            ButtonSegment(value: 5, label: Text('5-seater')),
            ButtonSegment(value: 7, label: Text('7-seater')),
          ],
          selected: {_capacity},
          onSelectionChanged: (s) => setState(() => _capacity = s.first),
        ),
        const SizedBox(height: 16),
        const Text('UPI QR code (required)', style: TextStyle(fontWeight: FontWeight.w500)),
        const Text(
          'Upload a screenshot of your PhonePe/GPay/Paytm QR code. Students scan it to pay you.',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        if (_qrImageBytes != null)
          Column(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(_qrImageBytes!, height: 180, fit: BoxFit.contain),
            ),
            TextButton.icon(
              onPressed: _pickQrImage,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Choose a different image'),
            ),
          ])
        else
          OutlinedButton.icon(
            onPressed: _pickQrImage,
            icon: const Icon(Icons.qr_code),
            label: const Text('Upload QR code image'),
          ),
      ];
}
