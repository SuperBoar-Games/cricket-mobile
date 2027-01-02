/// The light look, the dark one, or the one this phone has. Who changes it builds every page again where it stands.
library;

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

enum Look {
  light('Light'),
  dark('Dark'),
  device('As device');

  const Look(this.label);
  final String label;

  static const usual = light;

  bool get _night => this == dark || this == device && WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;

  /// Before the first page is built there is nothing to build again.
  void show() {
    if (Shade.night == _night) return;
    _LookFadeState._shown?._hold();
    Shade.night = _night;
    // Many parts are constant, and painters compare only what they were given: neither notices by itself.
    void renew(Element e) {
      e.markNeedsBuild();
      if (e is RenderObjectElement) e.renderObject.markNeedsPaint();
      e.visitChildren(renew);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(renew);
  }
}

/// Around the whole app: it fades from one look into the other, over a picture of how it was.
class LookFade extends StatefulWidget {
  const LookFade({super.key, required this.child});
  final Widget child;

  @override
  State<LookFade> createState() => _LookFadeState();
}

class _LookFadeState extends State<LookFade> with SingleTickerProviderStateMixin {
  static _LookFadeState? _shown;

  final _page = GlobalKey();
  late final _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 450))
    ..addStatusListener((status) {
      if (status.isCompleted) setState(_drop);
    });
  late final _opacity = ReverseAnimation(CurvedAnimation(parent: _fade, curve: Curves.easeInOut));
  ui.Image? _was;

  @override
  void initState() {
    super.initState();
    _shown = this;
  }

  @override
  void dispose() {
    if (_shown == this) _shown = null;
    _fade.dispose();
    _was?.dispose();
    super.dispose();
  }

  void _drop() {
    _was?.dispose();
    _was = null;
  }

  void _hold() {
    final page = _page.currentContext?.findRenderObject();
    if (MediaQuery.disableAnimationsOf(context) || page is! RenderRepaintBoundary) return;
    final was = page.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    setState(() {
      _drop();
      _was = was;
    });
    _fade.forward(from: 0).ignore();
  }

  @override
  Widget build(BuildContext context) => Stack(
    textDirection: TextDirection.ltr,
    fit: StackFit.expand,
    children: [
      RepaintBoundary(key: _page, child: widget.child),
      if (_was case final was?)
        IgnorePointer(
          child: ExcludeSemantics(
            child: FadeTransition(
              opacity: _opacity,
              child: RawImage(image: was, fit: BoxFit.fill),
            ),
          ),
        ),
    ],
  );
}
