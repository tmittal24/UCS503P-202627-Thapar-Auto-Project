import 'package:web/web.dart' as web;

/// Replaces the current page with login.html, so Back does not return to a
/// signed-out app shell.
bool goToWebLogin() {
  web.window.location.replace('login.html');
  return true;
}
