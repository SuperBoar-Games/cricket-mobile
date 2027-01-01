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
import 'look.dart';
import 'match.dart';
import 'match3d.dart';
import 'motion.dart';
import 'organise.dart';
import 'sea.dart';
import 'session.dart';
import 'sounds.dart';
import 'theme.dart';
import 'trail.dart';
import 'update.dart';
import 'watch.dart';

/// Set with --dart-define=API=https://...; the default is a server on the machine that runs the emulator.
const _api = String.fromEnvironment('API', defaultValue: 'http://10.0.2.2:18080');

/// The sign-in service, set with --dart-define=ACCOUNTS=https://...
const _accounts = String.fromEnvironment('ACCOUNTS', defaultValue: 'http://10.0.2.2:18090');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  trail.follow();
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

class App extends StatefulWidget {
  const App(this.session, {super.key});
  final Session session;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  final _entry = GlobalKey<EntryState>(), _way = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    // Before the MaterialApp does, which would open a link over the frame.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation told) async {
    final (page, invite) = _read('${told.uri}');
    _alone(page) ? _way.currentState!.push(Turn<void>((_) => page!)).ignore() : _entry.currentState!.follow(page, invite);
    return true;
  }

  @override
  void didChangePlatformBrightness() {
    super.didChangePlatformBrightness();
    widget.session.look.show();
  }

  /// Watching a cup needs no account.
  bool _alone(Widget? page) => page is WatchPage && widget.session.user == null;

  @override
  Widget build(BuildContext context) => SessionScope(
    session: widget.session,
    child: MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: theme,
      navigatorKey: _way,
      builder: (_, child) => LookFade(child: child!),
      onGenerateInitialRoutes: (name) {
        final (page, invite) = _read(name);
        final alone = _alone(page);
        return [Turn<void>((_) => Entry(key: _entry, page: alone ? null : page, invite: invite)), if (alone) Turn<void>((_) => page!)];
      },
      onGenerateRoute: (_) => null,
    ),
  );
}

/// The page that an address opens on top of the home page, so that back leads there, or the invitation in it.
(Widget?, String?) _read(String name) {
  final uri = Uri.tryParse(name) ?? Uri(), code = uri.queryParameters['code'];
  if (uri.path.startsWith('/watch/')) {
    return (WatchPage(uri.pathSegments.last, match: int.tryParse(uri.queryParameters['match'] ?? '')), null);
  }
  final match = RegExp(r'/matches/(\d+)$').firstMatch(uri.path)?.group(1);
  if (match != null) return (MatchPage(int.parse(match)), null);
  final joins = RegExp(r'/join/(\d+)$').firstMatch(uri.path)?.group(1);
  if (joins != null && code != null) return (MatchPage(int.parse(joins), invite: code), null);
  if (CupLink.read(name) case final cup?) return (CupPage(cup, part: cup.part), null);
  final team = RegExp(r'/cups/(\d+)(?:-[^/]*)?/takeover$').firstMatch(uri.path)?.group(1);
  if (team != null && code != null) return (TakeOverPage(int.parse(team), code), null);
  return (null, uri.path == '/signup' ? Uri.splitQueryString(uri.fragment)['token'] : null);
}
