/// Requests to the server over HTTP, and the two ways they fail.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'answers.dart';
import 'models.dart';
import 'trail.dart';

/// The server said no; [message] is its sentence for the player.
class Refused implements Exception {
  const Refused(this.status, this.code, this.message, [this.current, this.at]);
  final int status;
  final String code;
  final String message;
  final Json? current;

  /// The moment that [message] names in UTC.
  final DateTime? at;

  /// Whether it is not there, or not for this person: asking again cannot help.
  bool get gone => const {HttpStatus.forbidden, HttpStatus.notFound, HttpStatus.gone}.contains(status);
  @override
  String toString() => message;
}

/// Nobody can tell whether the server did it.
class NoAnswer implements Exception {
  const NoAnswer();
  @override
  String toString() => 'No answer from the server. Check your connection.';
}

/// An answer kept in the phone's cache: the server's tag on the first line, then the JSON.
class Kept {
  Kept(String name) : _file = File('${Directory.systemTemp.path}/$name.json');
  final File _file;
  String? tag;

  Future<dynamic> read() async {
    try {
      final text = await _file.readAsString(), end = text.indexOf('\n');
      final json = jsonDecode(text.substring(end + 1));
      tag = text.substring(0, end);
      return json;
    } on Object {
      return null;
    }
  }

  Future<void> write(String newer, String text) async {
    try {
      await _file.writeAsString('$newer\n$text');
      tag = newer;
    } on IOException {
      // A full phone only means a longer start next time.
    }
  }
}

String newId() => [for (var i = 0; i < 4; i++) Random.secure().nextInt(1 << 32).toRadixString(16).padLeft(8, '0')].join();

class Api {
  Api(this.base);
  final Uri base;

  /// The token of whoever is signed in; a newer one than `stale`, which the server has refused.
  Future<String?> Function([String? stale])? token;

  /// Called when the server no longer knows the session.
  void Function()? onEnded;

  HttpClient? _client;

  static Map<String, String> headers(String? token) => {if (token != null) 'authorization': 'Bearer $token'};

  /// With [kept], null when the server has nothing newer than that file.
  Future<dynamic> call(String method, String path, {Json? body, Duration within = const Duration(seconds: 10), Kept? kept}) =>
      _call(method, path, body, within, kept);

  Future<void> sendPicture(String path, Uint8List png) => _call('PUT', path, png, const Duration(minutes: 1), null);

  final held = Answers();

  /// What a page shows: held as long as it is recent, unless it has to be asked for [again].
  Future<dynamic> get(String path, {bool again = false}) async {
    try {
      return await held.ask(path, () => call('GET', path), again: again);
    } on Refused catch (e) {
      if (e.gone) held.forget(path);
      rethrow;
    }
  }

  Future<dynamic> _call(String method, String path, Object? body, Duration within, Kept? kept) async {
    try {
      return await _answer(method, path, body, within, kept);
    } on Refused catch (e) {
      trail.note('refused with ${e.status} ${e.code}: $method ${Trail.plain(path)}');
      rethrow;
    } on NoAnswer {
      trail.note('no answer: $method ${Trail.plain(path)}');
      rethrow;
    } finally {
      // Also without an answer: the server may have done it.
      if (method != 'GET') held.forgetAfter(path);
    }
  }

  Future<dynamic> _answer(String method, String path, Object? body, Duration within, Kept? kept) async {
    final own = await token?.call();
    var (status, answer) = await _ask(method, path, body, within, kept, own);
    if (status == 401 && own != null) {
      final newer = await token!(own);
      if (newer != null) (status, answer) = await _ask(method, path, body, within, kept, newer);
      if (status == 401) onEnded?.call();
    }
    if (status == HttpStatus.notModified) return null;
    if (status < 400) return answer;
    final error = answer is Json ? answer['error'] as Json? : null;
    if (error == null) throw const NoAnswer();
    throw Refused(status, error['code'], error['message'], answer['current'], DateTime.tryParse(error['at'] ?? '')?.toLocal());
  }

  Future<(int, dynamic)> _ask(String method, String path, Object? body, Duration within, Kept? kept, String? token) async {
    final client = _client ??= HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      return await _send(client, method, path, body, kept, token).timeout(within);
    } on Exception {
      // The network may have changed: a kept connection would swallow the next request too.
      if (identical(client, _client)) _client = null;
      client.close(force: true);
      throw const NoAnswer();
    }
  }

  /// Sends [body], which has an id, again until there is an answer, as long as it [still] makes sense.
  Future<dynamic> surely(String path, Json body, bool Function() still) async {
    final tried = Stopwatch()..start();
    while (true) {
      try {
        return await call('POST', path, body: body, within: const Duration(seconds: 4));
      } on NoAnswer {
        if (!still() || tried.elapsed > const Duration(seconds: 15)) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }
  }

  Future<(int, dynamic)> _send(HttpClient client, String method, String path, Object? body, Kept? kept, String? token) async {
    final request = await client.openUrl(method, base.resolve(path));
    headers(token).forEach(request.headers.set);
    if (kept?.tag != null) request.headers.set(HttpHeaders.ifNoneMatchHeader, kept!.tag!);
    if (body is Uint8List) {
      request.headers.contentType = ContentType('image', 'png');
      request.contentLength = body.length;
      request.add(body);
    } else if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    final tag = response.headers.value(HttpHeaders.etagHeader);
    if (response.statusCode == HttpStatus.ok && tag != null) await kept?.write(tag, text);
    return (response.statusCode, response.headers.contentType?.subType == 'json' ? jsonDecode(text) : null);
  }
}
