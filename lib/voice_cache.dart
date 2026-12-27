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
  // Download only the exact clip needed. Merely opening the app downloads no audio bank.
  Future<void> fill(bool Function() enabled) async {}
  int _generation = 0;

  Future<void> _ensure(String clip, String url, {bool hashed = true}) async {
    final path = await _phone.invokeMethod<String>('voiceDirectory');
    if (path == null) return;
    final file = File('$path/$clip');
    if (await file.exists()) return;
    final client = HttpClient()..connectionTimeout = _wait;
    try {
      final audio = await _read(client, url);
      if (hashed && !clip.endsWith('-${sha256.convert(audio).toString().substring(0, 16)}.m4a')) {
        throw const FormatException('Unexpected recording content');
      }
      await file.writeAsBytes(audio, flush: true);
    } finally {
      client.close(force: true);
    }
  }

  Future<List<Map<String, dynamic>>> auditions() async {
    final client = HttpClient()..connectionTimeout = _wait;
    try {
      final data = jsonDecode(utf8.decode(await _read(client, '/v1/commentary')));
      return (data['auditions'] as List<dynamic>).cast<Map<String, dynamic>>();
    } finally {
      client.close(force: true);
    }
  }

  Future<int?> audition(String file) async {
    if (!RegExp(r'^Gullyverse_[A-Za-z0-9_]+\.mp3$').hasMatch(file)) return null;
    final generation = ++_generation;
    try {
      await _ensure(file, '/v1/commentary/auditions/$file', hashed: false);
      if (generation != _generation) return null;
      return await _phone.invokeMethod<int>('playCommentary', file);
    } on Exception {
      return null;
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
    if (!VoiceLine.filename.hasMatch(clip)) return null;
    final generation = ++_generation;
    try {
      final cached = await _phone.invokeMethod<int>('playCommentary', clip);
      if (cached != null) return cached;
      await _ensure(clip, '/v1/voices/$clip');
      if (generation != _generation) return null;
      return await _phone.invokeMethod<int>('playCommentary', clip);
    } on Exception {
      return null;
    }
  }

  void stop() {
    _generation++;
    _phone.invokeMethod<void>('stopCommentary').ignore();
  }
}
