/// The last steps in the app, for a bug report: pages, taps, refused requests and errors. They stay in memory and leave it only
/// with a report, which shows them first. Never what somebody typed, the chat, or a code.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';

final trail = Trail();

class Trail {
  static const _most = 30, _longest = 200;
  final _steps = <({String at, String what, int times})>[];

  /// The report itself is no step on the way to the fault.
  bool reporting = false;

  static String _short(String text, int most) {
    final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return line.length > most ? '${line.substring(0, most - 1)}…' : line;
  }

  /// An address without its question mark and without codes: only words and numbers are left.
  static String plain(String path) => path
      .replaceFirst(RegExp(r'[?#].*$'), '')
      .replaceFirst(RegExp(r'/watch/.+'), '/watch/…')
      .split('/')
      .map((part) => part == '…' || RegExp(r'^([a-z]+\d*(-[a-z]+)*|\d+)?$').hasMatch(part) ? part : '…')
      .join('/');

  void note(String what) {
    if (reporting) return;
    final step = _short(what, _longest), last = _steps.lastOrNull;
    if (last?.what == step) {
      _steps.last = (at: last!.at, what: step, times: last.times + 1);
    } else {
      _steps.add((at: DateTime.now().toUtc().toIso8601String().substring(11, 19), what: step, times: 1));
    }
    if (_steps.length > _most) _steps.removeAt(0);
  }

  void clear() => _steps.clear();

  @override
  String toString() =>
      _steps.isEmpty ? 'No steps' : [for (final s in _steps) '${s.at} ${s.what}${s.times > 1 ? ' (${s.times} times)' : ''}'].join('\n');

  void follow() {
    final shown = FlutterError.onError, thrown = PlatformDispatcher.instance.onError;
    FlutterError.onError = (details) {
      _failed(details.exception, details.stack);
      shown?.call(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      _failed(error, stack);
      return thrown?.call(error, stack) ?? false;
    };
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
  }

  void _failed(Object error, StackTrace? stack) => note(
    'ERROR ${error.runtimeType}: ${_short('$error', 120)} ${'$stack'.split('\n').where((l) => l.contains('package:cricket')).firstOrNull ?? ''}',
  );

  final _down = <int, Offset>{};

  void _touched(PointerEvent event) {
    if (event is PointerDownEvent) _down[event.pointer] = event.position;
    if (event is PointerCancelEvent) _down.remove(event.pointer);
    if (event is! PointerUpEvent) return;
    final from = _down.remove(event.pointer);
    if (from == null || (event.position - from).distance > kTouchSlop) return;
    final hit = HitTestResult();
    GestureBinding.instance.hitTestInView(hit, from, event.viewId);
    note('tapped ${_what(hit.path.map((e) => e.target))}at ${from.dx.round()}, ${from.dy.round()}');
  }

  /// The words on the button under the finger. Words on anything else may be anybody's, so they are left out.
  static String _what(Iterable<HitTestTarget> under) {
    var wordless = false;
    for (final target in under) {
      if (target is RenderEditable) return 'a text field ';
      // The name of a button with only an icon lies around it.
      if (wordless && target is RenderSemanticsAnnotations) {
        final told = target.properties.label ?? target.properties.tooltip;
        if (told != null && told.isNotEmpty) return '"${_short(told, 60)}" ';
      }
      final button = switch (target) {
        RenderSemanticsGestureHandler(:final onTap) => onTap != null,
        RenderSemanticsAnnotations(:final properties) => properties.onTap != null || (properties.button ?? false),
        _ => false,
      };
      if (!button || wordless) continue;
      final words = _words(target as RenderObject);
      if (words != null) return '"${_short(words, 60)}" ';
      wordless = true;
    }
    return wordless ? 'a button ' : '';
  }

  static String? _words(RenderObject at) {
    if (at is RenderSemanticsAnnotations) {
      final told = at.properties.label ?? at.properties.tooltip;
      if (told != null && told.isNotEmpty) return told;
    }
    if (at is RenderParagraph) {
      // Icons are letters of a private alphabet.
      final text = at.text.toPlainText(includeSemanticsLabels: false, includePlaceholders: false);
      final read = text.replaceAll(RegExp('[\uE000-\uF8FF]|[\u{F0000}-\u{10FFFF}]', unicode: true), '').trim();
      if (read.isNotEmpty) return read;
    }
    String? found;
    at.visitChildren((child) => found ??= _words(child));
    return found;
  }
}
