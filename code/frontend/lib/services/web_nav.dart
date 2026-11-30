// Sends a signed-out web visitor to the standalone login page.
//
// On web, login.html is the front door: it handles sign-in (including
// one-click demo accounts) and then opens the app. Native builds keep using
// the in-app login screens, so there this does nothing.
export 'web_nav_stub.dart' if (dart.library.js_interop) 'web_nav_web.dart';
