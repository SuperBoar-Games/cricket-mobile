/// What a manager or a fan says, in a bubble that comes from their shirt.
library;

import 'package:material_ui/material_ui.dart';

import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

class Speech extends StatelessWidget {
  const Speech(
    this.words, {
    super.key,
    required this.name,
    this.about,
    this.asked,
    this.shirt,
    this.own = false,
    this.dark = false,
    this.buttons = const [],
  });
  final String words, name;

  /// The question that the [words] answer.
  final String? about, asked;

  /// Null for somebody who is of no team any more.
  final (String jersey, String? emblem)? shirt;

  /// Your own comes from the other side and is dark.
  final bool own;

  /// It stands on a sheet and not on the sand.
  final bool dark;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final night = own || dark, ink = night ? Shade.cream : Shade.dark, soft = night ? Shade.onSea : Shade.onSand;
    final from = shirt == null ? const Disc(Icon(Icons.groups)) : Shirt(shirt!.$1, shirt!.$2, size: 48);
    final bubble = CustomPaint(
      painter: _Bubble(
        dark
            ? Shade.dark2
            : own
            ? Shade.dark
            : Shade.cream,
        own,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(own ? 14 : 22, 10, own ? 22 : 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (asked != null) Text(asked!, style: sandText.copyWith(color: soft)),
            Text(words, style: TextStyle(fontSize: 16, height: 1.35, color: ink)),
            const SizedBox(height: 6),
            Text(name, style: bold.copyWith(fontSize: 14, height: 1.3, color: ink)),
            if (about != null) Text(about!, style: sandText.copyWith(fontSize: 13, color: soft)),
            if (buttons.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
              ),
          ],
        ),
      ),
    );
    final side = SizedBox(width: 44, child: Center(child: from));
    return Semantics(
      container: true,
      explicitChildNodes: buttons.isNotEmpty,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: own ? [const SizedBox(width: 20), Expanded(child: bubble), side] : [side, Expanded(child: bubble)],
      ),
    );
  }
}

class _Bubble extends CustomPainter {
  const _Bubble(this.color, this.right);
  final Color color;

  /// The shirt is on this side.
  final bool right;

  static const _tail = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (right) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    canvas.drawPath(
      Path()
        ..addRRect(RRect.fromLTRBR(_tail, 0, size.width, size.height, const Radius.circular(14)))
        ..moveTo(_tail, 14)
        ..lineTo(0, 24)
        ..lineTo(_tail, 32)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_Bubble old) => old.color != color || old.right != right;
}
