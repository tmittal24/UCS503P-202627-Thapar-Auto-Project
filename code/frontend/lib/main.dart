import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'services/web_nav.dart';
import 'theme/app_theme.dart';
import 'state/app_state.dart';
import 'screens/role_select_screen.dart';
import 'screens/student/student_home_screen.dart';
import 'screens/driver/driver_dashboard_screen.dart';
 
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
 
 
  runApp(const ThaparAutoApp());
}
 
class ThaparAutoApp extends StatelessWidget {
  const ThaparAutoApp({super.key});
 
  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState(),
      child: MaterialApp(
        title: 'Thapar Auto',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const _Root(),
      ),
    );
  }
}
 
/// Restores a saved session (student or driver) on launch, otherwise shows
/// the role picker.
class _Root extends StatelessWidget {
  const _Root();
 
  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    if (appState.restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    switch (appState.role) {
      case UserRole.student:
        return const StudentHomeScreen();
      case UserRole.driver:
        return const DriverDashboardScreen();
      case UserRole.none:
        // Web: login.html is the front door, so leave the app for it. Native:
        // show the in-app role picker and login screens.
        if (goToWebLogin()) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return const RoleSelectScreen();
    }
  }
}
 