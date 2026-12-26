/// The tokens of the sign-in service: kept before they are used, renewed one at a time, and given to the server.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cricket/api.dart';
import 'package:cricket/first.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

const _store = FlutterSecureStorage();
Future<Json> _kept() async => jsonDecode((await _store.read(key: 'accounts'))!);

/// Signed in with [access], which has already ended.
void _signedIn({String access = 'old', Json? game}) => FlutterSecureStorage.setMockInitialValues({
  'accounts': jsonEncode({'device': 'device', 'refresh': 'refresh', 'access': access, 'until': 0}),
  if (game != null) 'cricket': jsonEncode({'settings': <String, bool>{}, ...game}),
});

final _ended = (400, {'error': 'invalid_grant', 'error_description': 'Sign in again.'});

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('signing in sends the mark of this phone and keeps the newest, also after signing out', () async {
    final accounts = FakeAccounts();
    await accounts.signIn('nila', 'long enough');
    final (path, form) = accounts.asked.first;
    expect((path, form['client_id'], form['device_token']), ('/oauth/authorize-challenge', 'cricket-app', null));
    expect(accounts.asked.last.$2['code_verifier'], hasLength(43));
    await accounts.signOut();
    expect((accounts.asked.last.$1, accounts.asked.last.$2['token']), ('/oauth/revoke', 'refresh 2'));
    expect(await _kept(), {'device': 'device 1'});
    expect(accounts.signedIn, isFalse);

    final later = FakeAccounts();
    await later.restore();
    await later.signIn('nila', 'long enough');
    expect(later.asked.first.$2['device_token'], 'device 1');
  });

  test('many requests at once renew the token once, and it is kept before anyone has it', () async {
    _signedIn();
    final gate = Completer<(int, dynamic)?>(), accounts = FakeAccounts((_, _) => gate.future);
    await accounts.restore();
    final all = Future.wait([for (var i = 0; i < 5; i++) accounts.token().then((t) async => (t, (await _kept())['access']))]);
    await pumpEventQueue();
    gate.complete(null);
    expect(await all, [for (var i = 0; i < 5; i++) ('access 1', 'access 1')]);
    expect(accounts.asked, hasLength(1));
    expect(await _kept(), containsPair('device', 'device'));
  });

  test('without an answer the token is kept and asked with again; only invalid_grant ends the sign-in', () async {
    _signedIn();
    FutureOr<(int, dynamic)?> Function() answer = () => throw const SocketException('lost');
    var ended = 0;
    final accounts = FakeAccounts((_, _) => answer())..onEnded = () => ended++;
    await accounts.restore();
    expect(await accounts.token(), 'old');
    expect(await accounts.token(), 'old');
    expect(accounts.asked, hasLength(1), reason: 'the next request does not wait for the same silence');
    for (final again in [
      (503, null),
      (500, {'error': 'server_error'}),
      (429, {'error': 'slow_down'}),
    ]) {
      answer = () => again;
      await expectLater(accounts.token('old'), throwsA(isA<NoAnswer>()));
    }
    expect((accounts.signedIn, ended), (true, 0));
    expect(accounts.asked.map((a) => a.$2['refresh_token']).toSet(), {'refresh'});
    answer = () => _ended;
    expect(await accounts.token('old'), isNull);
    expect((accounts.signedIn, ended), (false, 1));
    expect(await _kept(), {'device': 'device'});
  });

  test('a token that comes after signing out is not kept', () async {
    _signedIn();
    final gate = Completer<(int, dynamic)?>();
    final accounts = FakeAccounts((path, _) => path == '/oauth/token' ? gate.future : null);
    await accounts.restore();
    final late = accounts.token();
    await pumpEventQueue();
    await accounts.signOut();
    gate.complete(null);
    expect(await late, isNull);
    expect(await _kept(), {'device': 'device'});
  });

  test('a refused token is renewed and the request repeated, once', () async {
    // The widget tests of this file have closed the network.
    HttpOverrides.global = null;
    _signedIn();
    final heard = <String?>[];
    var good = 'Bearer access 2';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      heard.add(request.headers.value('authorization'));
      final known = heard.last == good;
      request.response
        ..statusCode = known ? 200 : 401
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode(
            known
                ? {'ok': true}
                : {
                    'error': {'code': 'not_signed_in', 'message': 'Sign in.'},
                  },
          ),
        )
        ..close().ignore();
    });
    addTearDown(() => server.close(force: true));
    final accounts = FakeAccounts();
    await accounts.restore();
    var ended = 0;
    final api = Api(Uri.parse('http://127.0.0.1:${server.port}'))
      ..token = accounts.token
      ..onEnded = () => ended++;
    expect(await api.call('GET', '/v1/inbox'), {'ok': true});
    expect(heard, ['Bearer access 1', 'Bearer access 2']);
    expect(ended, 0);
    good = '';
    await expectLater(api.call('GET', '/v1/inbox'), throwsA(isA<Refused>()));
    expect((heard.length, ended), (4, 1));
  });

  group('a start of the app', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('cricket/phone'),
        (_) async => null,
      );
    });

    Future<void> show(WidgetTester tester, Session s) => tester.pumpWidget(
      SessionScope(
        session: s,
        child: const MaterialApp(home: Entry()),
      ),
    );

    testWidgets('after the sign-in of an older version asks for it once more, with the settings as they were', (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'cricket': jsonEncode({
          'token': 'of the old kind',
          'user': {'id': 9, 'name': 'nila'},
          'settings': {'sound': false},
        }),
      });
      final s = session(FakeApi())..user = null;
      await s.restore();
      expect((s.user, s.settings['sound']), (null, false));
      await show(tester, s);
      await tester.pumpAndSettle();
      expect(find.textContaining('Signing in is new'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
    });

    testWidgets('goes on waiting for approval, without the password', (tester) async {
      _signedIn(game: {'waiting': 'nila'});
      final api = FakeApi({
        'POST /v1/sign-in/app': (_) => throw const Refused(403, 'account_pending', 'Your account is waiting for approval.'),
      });
      final s = session(api)..user = null;
      await s.restore();
      await show(tester, s);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(find.text('Waiting for approval'), findsOneWidget);
      expect(api.asked.map((a) => a.$1), ['POST /v1/sign-in/app']);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
