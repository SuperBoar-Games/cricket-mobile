/// The licences of what the app is made of: one list of names, and each opens below its own row.
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'controls.dart';
import 'scene.dart';
import 'widgets.dart';

typedef _Work = ({String name, List<LicenseEntry> texts});

class LicencesPage extends StatefulWidget {
  const LicencesPage({super.key});

  @override
  State<LicencesPage> createState() => _LicencesPageState();
}

class _LicencesPageState extends State<LicencesPage> {
  List<_Work>? _works;
  final _open = <String>{};

  /// Written for this page, line by line.
  static const _own = ['Jerseys and emblems', 'Sounds'];
  static const _font = ' (font)';

  @override
  void initState() {
    super.initState();
    _load().ignore();
  }

  Future<void> _load() async {
    final by = <String, List<LicenseEntry>>{};
    await for (final entry in LicenseRegistry.licenses) {
      for (final name in entry.packages) {
        by.putIfAbsent(name, () => []).add(entry);
      }
    }
    if (!mounted) return;
    final rest = [...by.keys.where((name) => !_own.contains(name))]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final names = [
      ..._own.where(by.containsKey),
      ...rest.where((name) => name.endsWith(_font)),
      ...rest.where((name) => !name.endsWith(_font)),
    ];
    setState(() => _works = [for (final name in names) (name: name.replaceFirst(_font, ', font'), texts: by[name]!)]);
  }

  /// Built as they come into view: some works have more than a hundred texts.
  List<Widget Function()> _rows(List<_Work> works) => [
    for (final w in works) ...[
      () => _Name(w.name, _open.contains(w.name), last: w == works.last && !_open.contains(w.name), () {
        setState(() => _open.remove(w.name) || _open.add(w.name));
      }),
      if (_open.contains(w.name))
        for (final text in w.texts) () => _Text(text, own: _own.contains(w.name)),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final works = _works, rows = _rows(works ?? const []);
    return ScenePage(
      title: 'Licences',
      actions: const [],
      body: Beach(
        child: works == null
            ? const Loading('Loading the licences', [Pale.list])
            : CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
                    sliver: DecoratedSliver(
                      decoration: SandCard.ground,
                      sliver: SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        sliver: SliverList.builder(itemCount: rows.length, itemBuilder: (_, i) => rows[i]()),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Name extends StatelessWidget {
  const _Name(this.name, this.open, this.turn, {required this.last});
  final String name;
  final bool open, last;
  final VoidCallback turn;

  @override
  Widget build(BuildContext context) => Semantics(
    expanded: open,
    child: SandRow(name, onTap: turn, arrow: false, end: Arrow(open), last: last),
  );
}

class _Text extends StatelessWidget {
  const _Text(this.entry, {required this.own});
  final LicenseEntry entry;
  final bool own;

  /// Lines made of signs run into the words around them once a paragraph is set anew.
  static final _drawnLine = RegExp(r'[-=*_/#]{8,}');

  @override
  Widget build(BuildContext context) {
    final entry = this.entry;
    return CustomPaint(
      foregroundPainter: const SandRule(),
      child: Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 14),
        child: own && entry is LicenseEntryWithLineBreaks
            ? Text(entry.text.trim(), style: sandText)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  for (final p in entry.paragraphs)
                    if (p.text.replaceAll(_drawnLine, '').trim() case final text when text.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(left: p.indent > 0 ? 12.0 * p.indent : 0),
                        child: Text(text, style: sandText),
                      ),
                ],
              ),
      ),
    );
  }
}
