/// Updates the Android app from GitHub releases, in builds with --dart-define=RELEASES=owner/name only.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'map.dart' show card;
import 'models.dart';
import 'scene.dart';
import 'sections.dart' show Segments;
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// A public repository. A whole address instead of owner/name asks another server, for tests.
const _releases = String.fromEnvironment('RELEASES');

/// One version that can be installed. `tool/release.sh` puts both the name and Android's version code into the file's name.
class Release {
  const Release(this.name, this.code, this.notes, this.size, this.url, this.sha256);
  final String name, notes, url, sha256;
  final int code, size;

  static final _file = RegExp(r'^(?:gullysquare|cricket)-(.+)-(\d+)-arm64\.apk$');

  static Release? of(Json release) {
    for (final asset in (release['assets'] as List).cast<Json>()) {
      final file = _file.firstMatch(asset['name']);
      final String digest = asset['digest'] ?? '';
      if (file == null || !digest.startsWith('sha256:')) continue;
      final url = asset['browser_download_url'], notes = (release['body'] as String? ?? '').trim();
      return Release(file[1]!, int.parse(file[2]!), notes, asset['size'], url, digest.substring(7));
    }
    return null;
  }
}

/// With [nightly] a full release counts too, so nobody stays on a nightly version that is older than the stable one.
Release? newest(List<dynamic> releases, {required bool nightly}) {
  Release? best;
  for (final r in releases.cast<Json>()) {
    if (r['draft'] || r['prerelease'] && !nightly) continue;
    final release = Release.of(r);
    if (release != null && release.code > (best?.code ?? 0)) best = release;
  }
  return best;
}

/// Every version after [code] up to the newest one, that one first.
List<Release> since(int code, List<dynamic> releases, {required bool nightly}) => [
  for (final r in releases.cast<Json>())
    if (!r['draft'] && (nightly || !r['prerelease']))
      if (Release.of(r) case final release? when release.code > code) release,
]..sort((a, b) => b.code.compareTo(a.code));

/// Whether an auction or a match of this person runs now, from the server's lists of [cups] and [matches].
/// The tournaments of their franchise are in none of the two.
bool playing(List<dynamic> cups, List<dynamic> matches, [List<dynamic> tournaments = const []]) =>
    cups.any((c) => CupSummary(c).yours && c['status'] == 'auction') ||
    tournaments.any((t) => t['status'] == 'auction') ||
    matches.any((m) => const {'toss', 'teams', 'playing'}.contains(m['status']));

enum Stage { idle, checking, found, loading, ready, installing }

class Updates extends ChangeNotifier {
  Updates._(this._session);

  static bool get on => _releases != '' && Platform.isAndroid;
  static Updates? _one;

  /// The newer version that Home tells of, until its bar is closed.
  static final news = ValueNotifier<Release?>(null);

  /// What the version that was just installed brought, until it was looked at or closed.
  static final brought = ValueNotifier<List<Release>>([]);

  static void seen() {
    _one
      ?.._seen = _one!.code
      .._save();
    brought.value = [];
  }

  /// What an update to [to] brings, with the versions that were skipped.
  static List<Release> upTo(Release to) => switch (_one) {
    final u? => since(u.code, u._list, nightly: u.nightly),
    null => [to],
  };

  static void start(Session session) {
    if (on) _one = Updates._(session).._start().ignore();
  }

  /// Home says nothing more of this version. The settings still offer it.
  static void close() {
    _one
      ?.._closed = news.value?.code
      .._save();
    news.value = null;
  }

  static const _phone = MethodChannel('cricket/updates');
  static const _every = Duration(hours: 6);

  final Session _session;
  final _github = Api(Uri.parse('https://api.github.com/repos/').resolve('$_releases/'));
  final _kept = Kept('releases'), _saved = Kept('update');
  final _folder = Directory('${Directory.systemTemp.path}/update');

  /// The installed version.
  String name = '';
  int code = 0;

  Stage stage = Stage.idle;
  Release? release;
  String? error;
  final loaded = ValueNotifier(0);

  /// When GitHub last answered, and when it was last asked.
  DateTime? checked, _tried;

  List<dynamic> _list = [];

  /// Why [release] is not installed by itself: `ask` at the next start, `asked` already, or `refused` by Android or the check.
  String? _held;

  /// The version whose bar on Home was closed.
  int? _closed;

  /// The version up to which this person knows what is new.
  int _seen = 0;
  HttpClient? _client;
  bool _cancelled = false;
  Timer? _away;

  bool get auto => _session.settings['autoUpdate'] ?? true;
  bool get nightly => _session.settings['nightly'] ?? false;
  bool get busy => stage == Stage.checking || stage == Stage.loading || stage == Stage.installing;

  File _file(String end) => File('${_folder.path}/${release!.code}.$end');

  Future<Json> _here() async => (await _phone.invokeMapMethod<String, dynamic>('here'))!;

  Future<void> _start() async {
    _phone.setMethodCallHandler((call) async => _answer(call.arguments['status'], call.arguments['why']));
    AppLifecycleListener(onPause: _leave, onResume: _back);
    await _folder.create();
    final here = await _here();
    name = here['name'];
    code = here['code'];
    _list = await _kept.read() ?? [];
    final Json? saved = await _saved.read();
    checked = _time(saved?['checked']);
    _tried = _time(saved?['tried']);
    release = newest(_list, nightly: nightly);
    if (saved?['of'] == release?.code) _held = saved?['held'];
    _closed = saved?['closed'];
    // A version before 0.0.9 kept no 'seen', and somebody new has nothing to catch up on.
    _seen = saved == null ? code : saved['seen'] ?? code - 1;
    brought.value = [
      for (final r in since(_seen, _list, nightly: nightly))
        if (r.code <= code && r.notes != '') r,
    ];
    // More often than [_every], or the look after six hours would fall a moment short of them.
    Timer.periodic(const Duration(hours: 1), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) _auto().ignore();
    });
    _look();
    // A link may lead to an auction, so nothing is asked on the way there.
    bool may() => auto && stage == Stage.ready && _held == 'ask';
    if (may() && WidgetsBinding.instance.platformDispatcher.defaultRouteName == '/' && await _free() && may()) {
      _hold('asked');
      return install();
    }
    await _auto();
  }

  /// Their auction or match also goes on while its page is closed. Without an answer from the server it may be running.
  Future<bool> _free() async {
    if (_session.user == null) return true;
    try {
      final [cups, matches, career] = await Future.wait([
        for (final path in ['cups?limit=50', 'matches', 'gullyverse']) _session.api.call('GET', '/v1/$path'),
      ]);
      return !playing(cups['cups'], matches['matches'], career['tournaments']);
    } on Exception {
      return false;
    }
  }

  void _hold(String? held) {
    _held = held;
    _save();
  }

  static DateTime? _time(int? saved) => saved == null ? null : DateTime.fromMillisecondsSinceEpoch(saved);

  void _save() {
    final checked = this.checked?.millisecondsSinceEpoch, tried = _tried?.millisecondsSinceEpoch;
    _saved
        .write('', jsonEncode({'checked': checked, 'tried': tried, 'of': release?.code, 'held': _held, 'closed': _closed, 'seen': _seen}))
        .ignore();
  }

  bool get _newer => release != null && release!.code > code && _held != 'refused';

  void _set(Stage to, [String? wrong]) {
    stage = to;
    error = wrong;
    news.value = _newer && release!.code != _closed ? release : null;
    notifyListeners();
  }

  /// Settles on the version to offer, and drops the files of every other one.
  void _look([String? wrong]) {
    final before = release?.code, found = newest(_list, nightly: nightly);
    release = found;
    if (found?.code != before) _held = null;
    for (final f in _folder.listSync()) {
      if (!_newer || !f.path.contains('/${found!.code}.')) f.deleteSync();
    }
    _set(
      !_newer
          ? Stage.idle
          : _file('apk').existsSync()
          ? Stage.ready
          : Stage.found,
      wrong,
    );
  }

  Future<void> check({bool byHand = true}) async {
    if (busy) return;
    _set(Stage.checking);
    String? wrong;
    _tried = DateTime.now();
    try {
      final answer = await _github.call('GET', 'releases?per_page=100', within: const Duration(seconds: 30), kept: _kept);
      if (answer != null) _list = answer;
      checked = _tried;
      if (byHand) _held = null;
    } on NoAnswer {
      if (byHand) wrong = 'GitHub did not answer. Check your connection, or try again in an hour.';
    }
    _look(wrong);
    _save();
  }

  /// Without anyone asking: a check now and then, and with [auto] the download where it costs nothing.
  Future<void> _auto() async {
    if (busy) return;
    final here = await _here();
    if (here['busy'] || !here['online']) return;
    if (_tried == null || DateTime.now().difference(_tried!) >= _every) await check(byHand: false);
    if (auto && stage == Stage.found && _held == null && !here['metered']) await download(byHand: false);
  }

  Future<void> download({bool byHand = true}) async {
    if (busy) return;
    final r = release!, part = _file('part');
    _cancelled = false;
    loaded.value = part.existsSync() ? part.lengthSync() : 0;
    _set(Stage.loading);
    try {
      if (loaded.value < r.size) await _fetch(r, part);
      if (part.lengthSync() < r.size) throw const HttpException('Too short');
      if (await _phone.invokeMethod<String>('sha256', part.path) != r.sha256) {
        part.deleteSync();
        _hold('refused');
        return _look('The file is damaged and was not installed. Try again later.');
      }
      part.renameSync(_file('apk').path);
      _look();
    } on FileSystemException {
      _look('There is not enough room on this phone. Free some space and try again.');
    } on Exception {
      _look(_cancelled || !byHand ? null : 'The download broke off. Try again: it goes on where it stopped.');
    } finally {
      _client?.close(force: true);
      _client = null;
    }
  }

  Future<void> _fetch(Release r, File part) async {
    final client = _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    final request = await client.getUrl(Uri.parse(r.url));
    if (loaded.value > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=${loaded.value}-');
    final response = await request.close().timeout(const Duration(seconds: 30));
    final more = response.statusCode == HttpStatus.partialContent;
    if (!more) {
      loaded.value = 0;
      if (response.statusCode != HttpStatus.ok) {
        if (part.existsSync()) part.deleteSync();
        throw const HttpException('No file');
      }
    }
    final out = await part.open(mode: more ? FileMode.append : FileMode.write);
    try {
      await for (final bytes in response.timeout(const Duration(seconds: 30))) {
        await out.writeFrom(bytes);
        loaded.value += bytes.length;
      }
    } finally {
      await out.close();
    }
  }

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  Future<void> install() async {
    _set(Stage.installing);
    await _install(ask: true);
  }

  Future<void> _install({required bool ask}) async {
    try {
      await _phone.invokeMethod<void>('install', {'file': _file('apk').path, 'ask': ask});
    } on PlatformException {
      _look('Android could not open the file. Free some space and try again.');
    }
  }

  void _answer(int status, String? why) {
    // The numbers are Android's PackageInstaller.STATUS_*.
    switch (status) {
      case -1:
        _hold('ask');
        _look();
      case 0 || 3:
        _look();
      case 5:
        _hold('refused');
        _look('Android refused this version: it was not signed with the key of the app you have. Your app stays as it is.');
      case 6:
        _look('There is not enough room on this phone. Free some space and try again.');
      default:
        _hold('refused');
        _look('Android refused this version. Your app stays as it is. (${why ?? status})');
    }
  }

  void _leave() {
    _away?.cancel();
    bool may() => auto && stage == Stage.ready && _held == null;
    if (!may()) return;
    // Asked now: since Android 15 an app in the background soon has no network.
    final free = _free();
    // Not installed at once: someone who only copies a code from a message is back in a moment.
    _away = Timer(const Duration(seconds: 10), () async {
      if (await free && may()) await _install(ask: false);
    });
  }

  void _back() {
    _away?.cancel();
    // Android's question was left without an answer.
    if (stage == Stage.installing) _look();
    _auto().ignore();
  }

  void choose({required bool nightly}) {
    _session.set('nightly', nightly);
    check();
  }

  void setAuto(bool on) {
    _session.set('autoUpdate', on);
    _auto().ignore();
  }
}

/// The bar on Home that tells of a newer version, or once of the one just installed. [open] leads to the updates in the settings.
class NewVersion extends StatelessWidget {
  const NewVersion(this.open, {super.key});
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([Updates.news, Updates.brought]),
    builder: (context, _) => switch ((Updates.news.value, Updates.brought.value)) {
      (final release?, _) => _bar(context, 'Version ${release.name} is out', Updates.upTo(release), Updates.close, update: true),
      (_, [final now, ...]) => _bar(context, 'Updated to ${now.name}', Updates.brought.value, Updates.seen),
      _ => const SizedBox.shrink(),
    },
  );

  Widget _bar(BuildContext context, String title, List<Release> what, VoidCallback close, {bool update = false}) =>
      MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: DecoratedBox(
              decoration: card,
              child: Material(
                type: MaterialType.transparency,
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          openSheet<void>(context, Sheet("What's new", [WhatsNew(what)]));
                          if (!update) close();
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 6, 0, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: bold.copyWith(color: Shade.cream),
                              ),
                              Text("What's new", style: bold.copyWith(color: Shade.gold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (update)
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: Shade.gold, minimumSize: const Size(48, 48)),
                        onPressed: open,
                        child: const Text('Update'),
                      ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: close,
                      icon: const Icon(Icons.close_rounded, color: Shade.cream),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class UpdatesPanel extends StatelessWidget {
  const UpdatesPanel({super.key});

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Updates._one!, builder: (context, _) => _panel(context, Updates._one!));

  Widget _panel(BuildContext context, Updates u) => SandPart('Updates', aside: Text('${u.name} (${u.code})'), [
    const SizedBox(height: 6),
    Segments(
      const ['Stable', 'Nightly'],
      {u.nightly ? 1 : 0},
      (i) => u.busy ? say(context, 'Wait until this is done, or cancel it.') : u.choose(nightly: i == 1),
    ),
    const SizedBox(height: 8),
    Text(u.nightly ? 'The newest changes, often every day. More can go wrong.' : 'Finished versions only.', style: sandText),
    SandSwitch(
      'Update automatically',
      u.auto,
      u.setAuto,
      about: 'On Wi-Fi, while you are not in the app. Android asks you the first time.',
      last: true,
    ),
    const SizedBox(height: 8),
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: _state(context, u)),
    const SizedBox(height: 6),
  ]);

  List<Widget> _state(BuildContext context, Updates u) {
    final r = u.release;
    // With a key each, or a new button could take over that another one is still waiting.
    Widget go(String label, Future<void> Function()? action, {bool primary = true}) =>
        Go(label, action, key: ValueKey(label), primary: primary);
    final again = go('Check for updates', u.check, primary: u.stage == Stage.idle);
    return [
      if (u.error != null) Notice(u.error!, warn: true),
      ...switch (u.stage) {
        Stage.idle => [if (u.error == null && u.checked != null) Text(_idle(context, u), style: sandText), again],
        Stage.checking => [go('Checking', null)],
        Stage.found => [_About(r!), go('Download', u.download), again],
        Stage.loading => [
          _About(r!),
          ValueListenableBuilder(
            valueListenable: u.loaded,
            builder: (_, loaded, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                LinearProgressIndicator(value: loaded / r.size, semanticsLabel: 'Downloading'),
                Text('${_mb(loaded)} of ${_mb(r.size)} MB', style: sandText),
              ],
            ),
          ),
          go('Cancel', () async => u.cancel(), primary: false),
        ],
        Stage.ready => [
          _About(r!),
          const Text('Installing closes the app. Open it again afterwards.', style: sandText),
          go('Install', u.install),
          again,
        ],
        Stage.installing => [_About(r!), go('Installing', null)],
      },
    ];
  }

  String _idle(BuildContext context, Updates u) {
    final r = u.release;
    final found = r == null
        ? 'There is no ${u.nightly ? '' : 'stable '}version to download yet.'
        : r.code > u.code
        ? 'Version ${r.name} could not be installed on this phone.'
        : r.code < u.code && !u.nightly
        ? 'Your nightly version is newer than the stable one, ${r.name}. Android does not go back, so you keep it until the next stable version.'
        : 'You have the newest version.';
    return '$found Checked ${whenMid(context, u.checked!)}.';
  }
}

String _mb(int bytes) => (bytes / 1e6).toStringAsFixed(1);

class _About extends StatelessWidget {
  const _About(this.release);
  final Release release;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [
      Text('Version ${release.name}, ${_mb(release.size)} MB', style: bold),
      WhatsNew(Updates.upTo(release), style: sandText),
    ],
  );
}

class WhatsNew extends StatelessWidget {
  const WhatsNew(this.releases, {super.key, this.style});
  final List<Release> releases;
  final TextStyle? style;

  static final _dash = RegExp('^ *- ', multiLine: true);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [
      for (final r in releases)
        if (r.notes != '') ...[
          if (releases.length > 1) Text(r.name, style: bold.merge(style?.copyWith(fontWeight: FontWeight.w600))),
          Text(r.notes.replaceAll(_dash, '• '), style: style),
        ],
    ],
  );
}
