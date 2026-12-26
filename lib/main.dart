/// Starts the app, and says which page an address opens.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'accounts.dart';
import 'api.dart';
import 'ball_view.dart';
import 'cup.dart';
import 'first.dart';
import 'match3d.dart';
import 'motion.dart';
import 'organise.dart';
import 'sea.dart';
import 'session.dart';
import 'sounds.dart';
import 'theme.dart';
import 'update.dart';
import 'watch.dart';

/// Set with --dart-define=API=https://...; the default is a server on the machine that runs the emulator.
const _api = String.fromEnvironment('API', defaultValue: 'http://10.0.2.2:18080');

/// The sign-in service, set with --dart-define=ACCOUNTS=https://...
const _accounts = String.fromEnvironment('ACCOUNTS', defaultValue: 'http://10.0.2.2:18090');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]).ignore();
  final session = Session(Api(Uri.parse(_api)), Accounts(Uri.parse(_accounts)))..load([.open]);
  await Future.wait([session.restore(), Water.load()]);
  Updates.start(session);
  if (defaultTargetPlatform == TargetPlatform.android) scene3d = Match3d.new;
  AppLifecycleListener(onPause: () => session.foreground(false), onResume: () => session.foreground(true));
  runApp(App(session));
  // After the opening, which must not wait for them.
  Timer(const Duration(seconds: 3), () => session.load(Sound.values));
}

class App extends StatelessWidget {
  const App(this.session, {super.key});
  final Session session;

  @override
  Widget build(BuildContext context) => SessionScope(
    session: session,
    child: MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: theme,
      // A link opens its cup on top of the home page, so that back leads there.
      onGenerateInitialRoutes: (name) => [_route('/'), if (name != '/') _route(name)],
      onGenerateRoute: (settings) => _route(settings.name ?? '/'),
    ),
  );
}

Route<void> _route(String name) => Turn((context) {
  final uri = Uri.tryParse(name) ?? Uri(), token = Uri.splitQueryString(uri.fragment)['token'], cup = CupLink.read(name);
  final code = uri.queryParameters['code'];
  if (uri.path.startsWith('/watch/')) return WatchPage(uri.pathSegments.last);
  if (cup != null) return Entry(page: CupPage(cup));
  final team = RegExp(r'/cups/(\d+)/takeover$').firstMatch(uri.path)?.group(1);
  if (team != null && code != null) return Entry(page: TakeOverPage(int.parse(team), code));
  return Entry(invite: uri.path == '/signup' ? token : null);
});
