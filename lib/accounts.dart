/// The sign-in service that all our games share: the app's own forms go there, and it gives the tokens the app acts with.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api.dart';
import 'models.dart';

class Accounts {
  Accounts(this.base, {this.store = const FlutterSecureStorage()});
  final Uri base;
  final FlutterSecureStorage store;
  static const _key = 'accounts';

  /// Called when the sign-in has ended there.
  void Function()? onEnded;

  /// `device` marks this phone as one the person has used, so that strangers who guess at the password cannot shut them out.
  /// It gives no access and stays after signing out. The others are there while somebody is signed in.
  Json _kept = {};

  bool get signedIn => _kept['refresh'] != null;

  /// Fails with a PlatformException on a phone restored from a backup, which cannot read the old phone's secrets.
  Future<void> restore() async {
    if (await store.read(key: _key) case final saved?) _kept = jsonDecode(saved);
  }

  Future<void> _store(Json kept) => store.write(key: _key, value: jsonEncode(kept));

  // ---------- The forms ----------

  Future<void> signIn(String name, String password) async {
    final verifier = _secret();
    final Json answer = await _post('/oauth/authorize-challenge', {
      'response_type': 'code',
      'scope': 'openid profile email offline_access',
      'code_challenge': _plain(sha256.convert(ascii.encode(verifier)).bytes),
      'code_challenge_method': 'S256',
      'username': name,
      'password': password,
      'device_token': ?_kept['device'],
    });
    await _store(_kept = {..._kept, 'device': ?answer['device_token']});
    final tokens = _read(
      await _post('/oauth/token', {'grant_type': 'authorization_code', 'code': answer['authorization_code'], 'code_verifier': verifier}),
    );
    await _store(tokens);
    _kept = tokens;
    _pause = null;
  }

  /// Sends a mail with a link to choose the password.
  Future<void> create(String name, String email) => _post('/app/create-account', {'username': name, 'email': email});

  Future<void> forgotten(String name) => _post('/app/forgotten-password', {'username': name});

  /// Forgets the tokens at once, and has them taken back when the service can be reached.
  Future<void> signOut() async {
    final String? old = _kept['refresh'];
    await _store(_kept = {'device': ?_kept['device']});
    if (old == null) return;
    try {
      await _post('/oauth/revoke', {'token': old});
    } on Exception {
      // Nobody has the token any more.
    }
  }

  // ---------- The tokens ----------

  Future<void>? _renewing;

  /// Until then a renewal that failed is not tried again, or every request would wait for it.
  DateTime? _pause;

  /// The token for the next request, renewed when it is about to end or when the server has refused it as [stale]. Null when
  /// nobody is signed in.
  Future<String?> token([String? stale]) async {
    if (!signedIn) return null;
    final String? now = _kept['access'];
    final ends = _pause ?? DateTime.fromMillisecondsSinceEpoch(_kept['until'] ?? 0);
    if (now != null && now != stale && DateTime.now().isBefore(ends)) return now;
    // Two at once would look like a stolen token, and end the sign-in.
    await (_renewing ??= _renew().whenComplete(() => _renewing = null));
    if (!signedIn) return null;
    final String? newer = _kept['access'];
    return newer == null || newer == stale ? throw const NoAnswer() : newer;
  }

  Future<void> _renew() async {
    final String old = _kept['refresh'];
    try {
      final tokens = _read(await _post('/oauth/token', {'grant_type': 'refresh_token', 'refresh_token': old}));
      if (_kept['refresh'] != old) return;
      // Kept before it is used: the old one stays good until then, so that nothing is lost when the app dies in between.
      await _store(tokens);
      if (_kept['refresh'] == old) _kept = tokens;
      _pause = null;
    } on Refused catch (e) {
      if (_kept['refresh'] != old) return;
      if (e.code != 'invalid_grant') return _later();
      await _store(_kept = {'device': ?_kept['device']});
      onEnded?.call();
    } on Exception {
      _later();
    }
  }

  void _later() => _pause = DateTime.now().add(const Duration(seconds: 30));

  Json _read(dynamic answer) => {
    'device': ?_kept['device'],
    'refresh': answer['refresh_token'],
    'access': answer['access_token'],
    'until': DateTime.now().add(Duration(seconds: (answer['expires_in'] as int) - 30)).millisecondsSinceEpoch,
  };

  // ---------- The requests ----------

  static String _plain(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');
  static String _secret() {
    final random = Random.secure();
    return _plain([for (var i = 0; i < 32; i++) random.nextInt(256)]);
  }

  Future<dynamic> _post(String path, Map<String, String> form) async {
    final int status;
    final dynamic answer;
    try {
      (status, answer) = await send(path, {'client_id': 'cricket-app', ...form});
    } on Exception {
      throw const NoAnswer();
    }
    if (status < 400) return answer;
    final error = answer is Json ? answer['error'] : null;
    if (error is! String) throw const NoAnswer();
    throw Refused(status, error, answer['error_description'] ?? 'That did not work. Try again.');
  }

  /// The status and the JSON of an answer. The tests answer here.
  Future<(int, dynamic)> send(String path, Map<String, String> form) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    Future<(int, dynamic)> ask() async {
      final request = await client.postUrl(base.resolve(path));
      request.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
      request.write(Uri(queryParameters: form).query);
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      return (response.statusCode, text.isNotEmpty && response.headers.contentType?.subType == 'json' ? jsonDecode(text) : null);
    }

    try {
      return await ask().timeout(const Duration(seconds: 10));
    } finally {
      client.close(force: true);
    }
  }
}
