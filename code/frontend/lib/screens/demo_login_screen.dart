import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import 'driver/driver_dashboard_screen.dart';
import 'student/student_home_screen.dart';

/// One-tap sign-in as a seeded demo account. Only reachable when the backend
/// is in demo mode.
class DemoLoginScreen extends StatefulWidget {
  final Map<String, dynamic> accounts;
  const DemoLoginScreen({super.key, required this.accounts});

  @override
  State<DemoLoginScreen> createState() => _DemoLoginScreenState();
}

class _DemoLoginScreenState extends State<DemoLoginScreen> {
  final _api = ApiService();
  String _role = 'student';
  String? _signingInId;
  String? _error;

  List<Map<String, dynamic>> get _list =>
      ((widget.accounts[_role == 'student' ? 'students' : 'drivers'] as List?) ?? const [])
          .cast<Map<String, dynamic>>();

  String _initials(String name) =>
      name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) => w[0]).take(2).join().toUpperCase();

  Future<void> _signIn(Map<String, dynamic> acc) async {
    setState(() {
      _signingInId = acc['id'] as String;
      _error = null;
    });
    try {
      final role = acc['role'] as String;
      final d = await _api.demoLogin(role: role, id: acc['id'] as String);
      if (!mounted) return;
      final appState = context.read<AppState>();
      if (role == 'student') {
        await appState.loginStudent(
          id: d['id'] as String,
          name: d['name'] as String,
          email: d['email'] as String,
          sessionToken: d['sessionToken'] as String?,
        );
      } else {
        await appState.loginDriver(
          driverId: d['driverId'] as String,
          name: d['name'] as String,
          phone: d['phone'] as String,
          autoId: d['autoId'] as String,
          sessionToken: d['sessionToken'] as String?,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => role == 'student' ? const StudentHomeScreen() : const DriverDashboardScreen(),
        ),
        (route) => false,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _signingInId = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Demo accounts')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'student', label: Text('Student'), icon: Icon(Icons.school)),
                ButtonSegment(value: 'driver', label: Text('Driver'), icon: Icon(Icons.local_taxi)),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() {
                _role = s.first;
                _error = null;
              }),
            ),
            const SizedBox(height: 16),
            for (final acc in _list)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  enabled: _signingInId == null,
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFE11D2A),
                    foregroundColor: Colors.white,
                    child: Text(_initials(acc['name'] as String)),
                  ),
                  title: Text(acc['name'] as String),
                  subtitle: Text(acc['detail'] as String),
                  trailing: _signingInId == acc['id']
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.chevron_right),
                  onTap: () => _signIn(acc),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 8),
            const Text(
              'Demo mode: tap anyone to sign in. No password needed.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
