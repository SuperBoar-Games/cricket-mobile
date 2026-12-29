/// The grid from which a team takes its two jerseys and its emblem.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'kit.dart';
import 'scene.dart' show largeText;
import 'sections.dart';
import 'theme.dart';
import 'widgets.dart';

typedef Kit = ({String jersey, String? backup, String emblem});

/// Any emblem to begin with, one that is not [worn] while there is such.
String someEmblem([Set<String> worn = const {}]) {
  final free = [...emblems.keys.where((e) => !worn.contains(e))], from = free.isEmpty ? [...emblems.keys] : free;
  return from[Random().nextInt(from.length)];
}

enum _Part { jersey, backup, emblem }

/// A sliver, for the end of a form.
class KitPicker extends StatefulWidget {
  const KitPicker(
    this.kit,
    this.change, {
    super.key,
    this.worn = const {},
    this.wornEmblems = const {},
    this.both = false,
    this.single = false,
  });
  final Kit kit;
  final void Function(Kit) change;

  /// Jerseys of other teams.
  final Set<String> worn;

  /// Emblems of other teams, which nobody else can choose.
  final Set<String> wornEmblems;

  /// The backup is not left out.
  final bool both;

  /// Only one jersey is worn, so there is no backup to choose.
  final bool single;

  @override
  State<KitPicker> createState() => _KitPickerState();
}

class _KitPickerState extends State<KitPicker> {
  var _part = _Part.jersey;
  late final _parts = <_Part>[.jersey, if (!widget.single) .backup, .emblem];

  void _pick(String id) {
    final k = widget.kit;
    widget.change(switch (_part) {
      _Part.jersey => (
        jersey: id,
        backup: k.backup != id
            ? k.backup
            : widget.both
            ? k.jersey
            : null,
        emblem: k.emblem,
      ),
      _Part.backup => (jersey: k.jersey, backup: k.backup == id && !widget.both ? null : id, emblem: k.emblem),
      _Part.emblem => (jersey: k.jersey, backup: k.backup, emblem: id),
    });
  }

  @override
  Widget build(BuildContext context) {
    final kit = widget.kit, emblem = _part == _Part.emblem;
    final names = (emblem ? emblems : jerseys).keys.toList(), colours = Theme.of(context).colorScheme;
    final picked = switch (_part) {
      _Part.jersey => kit.jersey,
      _Part.backup => kit.backup,
      _Part.emblem => kit.emblem,
    };
    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverList.list(
            children: [
              Segments(
                [
                  for (final p in _parts) const ['Jersey', 'Away', 'Emblem'][p.index],
                ],
                {_parts.indexOf(_part)},
                (i) => setState(() => _part = _parts[i]),
              ),
              if (_part == _Part.backup)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    widget.both
                        ? 'Worn when the other team looks like yours.'
                        : 'With an away jersey you can share your jersey with another team that has one. Tap it again to go without.',
                    style: small.copyWith(color: colours.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverGrid.builder(
            // 24 jerseys: whole rows of six, or of four where large words stand in them.
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: largeText(context) ? 4 : 6,
              mainAxisExtent: 66 + MediaQuery.textScalerOf(context).scale(largeText(context) ? 12 : 0),
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
            ),
            itemCount: names.length,
            itemBuilder: (_, i) {
              final id = names[i], on = id == picked, main = _part == _Part.backup && id == kit.jersey;
              final gone = emblem && widget.wornEmblems.contains(id);
              final note = emblem
                  ? (gone ? 'Taken' : id)
                  : widget.worn.contains(id)
                  ? 'Taken'
                  : main
                  ? 'Main'
                  : '';
              return Semantics(
                button: true,
                selected: on,
                enabled: !main && !gone,
                label: emblem ? (gone ? id : null) : jerseys[id]!.name,
                child: Material(
                  color: Around.of(context).menu,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: on ? BorderSide(color: colours.primary, width: 3) : BorderSide.none,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: main || gone ? null : () => _pick(id),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (emblem) Emblem(id, size: note.isEmpty ? 44 : 34) else Shirt(id, null, size: note.isEmpty ? 54 : 44),
                            if (note.isNotEmpty)
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(note, style: tiny.copyWith(color: colours.onSurface)),
                              ),
                          ],
                        ),
                        if (on)
                          Align(
                            alignment: Alignment.topRight,
                            child: ColoredBox(
                              color: colours.primary,
                              child: Icon(Icons.check, size: 16, color: colours.onPrimary),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
