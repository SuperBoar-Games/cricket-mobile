/// Downloads the shared recordings once, into the app's private storage.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

class VoiceLine {
  const VoiceLine(this.clip, this.speaker, this.text);
  final String clip, speaker, text;

  static final filename = RegExp(r'^[a-z]+-[a-zA-Z]+-[a-f0-9]{16}\.m4a$');

  static VoiceLine? read(Object? data) => switch (data) {
    {'clip': final String clip, 'speaker': final String speaker, 'text': final String text}
        when filename.hasMatch(clip) && speaker.isNotEmpty && text.isNotEmpty =>
      VoiceLine(clip, speaker, text),
    _ => null,
  };
}

class VoiceCache {
  VoiceCache(this.base);
  final Uri base;
  static const _phone = MethodChannel('cricket/phone');
  static const _wait = Duration(seconds: 8);
  Future<void>? _loading;
  bool _ready = false;

  Future<void> fill(bool Function() enabled) {
    if (!enabled() || _ready) return Future.value();
    return _loading ??= _download(enabled).whenComplete(() => _loading = null);
  }

  Future<void> _download(bool Function() enabled) async {
    final client = HttpClient()..connectionTimeout = _wait;
    try {
      final path = await _phone.invokeMethod<String>('voiceDirectory');
      if (path == null) return;
      final bytes = await _read(client, '/v1/voices');
      final response = jsonDecode(utf8.decode(bytes));
      if (response case {'clips': final List<dynamic> manifest}) {
        final clips = manifest.map(VoiceLine.read).nonNulls.map((line) => line.clip).toSet().iterator;
        var complete = true;
        await Future.wait(
          List.generate(4, (_) async {
            while (enabled() && complete && clips.moveNext()) {
              final clip = clips.current, file = File('$path/$clip');
              try {
                if (await file.exists()) continue;
                final audio = await _read(client, '/v1/voices/$clip');
                final hash = sha256.convert(audio).toString().substring(0, 16);
                if (!clip.endsWith('-$hash.m4a')) {
                  throw const FormatException('Unexpected recording content');
                }
                final pending = File('${file.path}.part');
                await pending.writeAsBytes(audio, flush: true);
                await pending.rename(file.path);
              } on Exception {
                complete = false;
              }
            }
          }),
        );
        _ready = enabled() && complete;
      }
    } on Exception {
      // A later visit or a new connection can finish the download.
    } finally {
      client.close(force: true);
    }
  }

  Future<List<int>> _read(HttpClient client, String path) async {
    final request = await client.getUrl(base.resolve(path)).timeout(_wait);
    final response = await request.close().timeout(_wait);
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>().timeout(_wait);
      throw const HttpException('Commentary is unavailable');
    }
    return response.timeout(_wait).expand((chunk) => chunk).toList();
  }

  Future<int?> play(String clip) async {
    try {
      return await _phone.invokeMethod<int>('playCommentary', clip);
    } on Exception {
      return null;
    }
  }

  void stop() => _phone.invokeMethod<void>('stopCommentary').ignore();
}
