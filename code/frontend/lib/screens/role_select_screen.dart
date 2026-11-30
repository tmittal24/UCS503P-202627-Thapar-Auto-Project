import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'demo_login_screen.dart';
import 'student/student_login_screen.dart';
import 'driver/driver_login_screen.dart';

class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.red, AppColors.redDark],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Container(
                  width: 84,
                  height: 84,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
                  child: const Icon(Icons.electric_rickshaw_rounded, size: 48, color: AppColors.red),
                ),
                const SizedBox(height: 22),
                const Text('Thapar Auto',
                    style: TextStyle(fontSize: 38, fontWeight: FontWeight.w900, color: Colors.white, height: 1)),
                const SizedBox(height: 8),
                const Text('Campus rides in a tap.\nShared from ₹10 a seat.',
                    style: TextStyle(fontSize: 17, color: Colors.white70, height: 1.35)),
                const Spacer(flex: 2),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.red),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const StudentLoginScreen()),
                  ),
                  icon: const Icon(Icons.school_rounded),
                  label: const Text("I'm a Student"),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70, width: 1.5),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DriverLoginScreen()),
                  ),
                  icon: const Icon(Icons.electric_rickshaw_rounded),
                  label: const Text("I'm a Captain (driver)"),
                ),
                // Only appears when the backend is in demo mode.
                FutureBuilder<Map<String, dynamic>?>(
                  future: ApiService().demoAccounts(),
                  builder: (context, snap) {
                    final accounts = snap.data;
                    if (accounts == null) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: Colors.white),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => DemoLoginScreen(accounts: accounts)),
                        ),
                        icon: const Icon(Icons.bolt_rounded),
                        label: const Text('Try a demo account'),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
