/// Comparing players: the server's ratings side by side in a list, and finding and sorting by them.
library;

import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'players.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

typedef Measure = num? Function(Player);

final measures = <String, Measure>{
  'Overall': (p) => p.j['overall'],
  'Experience': (p) => p.career?['matches'],
  'Age': (p) => -p.age,
  'Form': (p) => p.details['form'],
  'Price': (p) => p.basePrice,
  'Timing': (p) => p.bat['timing'],
  'Power': (p) => p.bat['power'],
  'v pace': (p) => p.bat['pace'],
  'v spin': (p) => p.bat['spin'],
  'Rotation': (p) => p.bat['rotation'],
  'Defence': (p) => p.bat['defence'],
  'Threat': (p) => p.bowl?['wicketThreat'],
  'Control': (p) => p.bowl?['control'],
  'Variety': (p) => p.bowl?['variations'],
  'Pace': (p) => p.spins ? null : p.bowl?['pace'],
  'Swing': (p) => p.spins ? null : p.bowl?['swing'],
  'Seam': (p) => p.spins ? null : p.bowl?['seam'],
  'Turn': (p) => !p.spins ? null : p.bowl?['turn'],
  'Flight': (p) => !p.spins ? null : p.bowl?['flight'],
  'Drift': (p) => !p.spins ? null : p.bowl?['drift'],
  'Keeping': (p) => p.role == 'Keeper' ? p.details['fielding']['keeping'] : null,
  'Catching': (p) => p.details['fielding']['catching'],
  'Ground': (p) => p.details['fielding']['ground'],
  'Composure': (p) => p.details['composure'],
  'Leadership': (p) => p.details['leadership'],
};

String measured(String name, Player p) => switch (measures[name]!(p)) {
  null => '',
  final n when name == 'Form' => n.toStringAsFixed(1),
  final n when name == 'Price' => shortMoney(n as int),
  final n when name == 'Age' => '${-n}',
  final n => '${n.round()}',
};

/// The figures of a list of players of these [kinds]: what counts for them, with what the list is sorted by first, and the
/// price. They are the same in every row.
List<String> figuresFor(Iterable<int> kinds, String by) {
  final own = switch (kinds.toSet()) {
    final k when k.isNotEmpty && k.every(const {0, 1}.contains) => const ['Timing', 'Power', 'Form'],
    final k when k.isNotEmpty && k.every(const {3, 4}.contains) => const ['Threat', 'Control', 'Form'],
    _ => const ['Timing', 'Threat', 'Form'],
  };
  return [
    ...{if (by != 'Price') by, ...own}.take(3),
    'Price',
  ];
}

Columns columnsOf(List<String> names) => [for (final n in names) (n, n == 'Price' || n.length > 6 ? 58 : 46)];

/// A player with [names], of which [by] counts most.
PlayerRow compared(Player p, List<String> names, String by, {Widget? more, List<Widget> after = const []}) => PlayerRow(
  p,
  columns: columnsOf(names),
  cells: [for (final n in names) measured(n, p)],
  main: names.indexOf(by),
  more: more,
  after: after,
);

/// What a list of players is narrowed to, and its order.
class Finder {
  Finder(this.by, {this.also = const [], this.only});
  String find = '', by;

  /// More to sort by than what every list has. The youngest are the first by age.
  final List<String> also;
  static const _always = ['Form', 'Price', 'Timing', 'Power', 'v pace', 'v spin', 'Threat', 'Control', 'Keeping', 'Catching'];

  /// All there is to sort by, in place of what every list has.
  final List<String>? only;
  List<String> get names => only ?? [...also, ..._always];
  int? kind;

  /// Whether the lines to search and to sort are there.
  bool open = false;

  bool fits(Player p) {
    final words = find.trim().toLowerCase();
    return (kind == null || p.kind == kind) && (p.name.toLowerCase().contains(words) || p.nation.toLowerCase().startsWith(words));
  }

  /// The best first, and the players it says nothing about last. At the start all prices are alike, so then form decides.
  int order(Player a, Player b) {
    for (final name in {by, 'Form'}) {
      final x = measures[name]!(a) ?? -1000, y = measures[name]!(b) ?? -1000;
      if (x != y) return y.compareTo(x);
    }
    return a.name.compareTo(b.name);
  }
}

class FinderBar extends StatelessWidget {
  const FinderBar(this.finder, this.changed, {super.key});
  final Finder finder;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Row(
              children: [
                _button(context, 'All', finder.kind == null, () => finder.kind = null),
                for (final (kind, name) in Player.kinds.indexed)
                  _button(context, name, finder.kind == kind, () => finder.kind = kind, art: RoleDisc.icons[kind]),
                _button(context, 'Search and sort', finder.open, () {
                  finder
                    ..open = !finder.open
                    ..find = '';
                }, icon: Icons.search),
              ],
            ),
          ),
        ),
        if (finder.open)
          // The most that a [Pick] takes, so that both are of one height.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.5,
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  flex: largeText(context) ? 4 : 5,
                  child: TextField(
                    onChanged: (t) {
                      finder.find = t;
                      changed();
                    },
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(hintText: largeText(context) ? 'Search' : 'Name or country'),
                  ),
                ),
                Expanded(
                  // Room for "Catching" at 360 wide.
                  flex: largeText(context) ? 5 : 4,
                  child: Semantics(
                    label: 'Sorted by',
                    child: Pick<String>(finder.by, {for (final m in finder.names) m: m}, (m) {
                      finder.by = m;
                      changed();
                    }),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _button(BuildContext context, String name, bool on, VoidCallback act, {String? art, IconData? icon}) {
    final theme = Theme.of(context), colours = theme.colorScheme, field = theme.inputDecorationTheme;
    final ink = on ? colours.onPrimary : colours.onSurface;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: name,
        excludeSemantics: true,
        onTap: () => _act(act),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _act(act),
          child: SizedBox(
            height: 48,
            child: Center(
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: on ? colours.primary : field.fillColor,
                  border: Border.fromBorderSide(field.enabledBorder!.borderSide.copyWith(color: on ? colours.primary : null)),
                  borderRadius: BorderRadius.circular(art == null && icon == null ? 14 : 22),
                ),
                child: art != null
                    ? Art(art, size: 26, color: ink)
                    : icon != null
                    ? Icon(icon, color: ink)
                    : FittedBox(
                        child: Text(name, style: bold.copyWith(color: ink)),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _act(VoidCallback act) {
    act();
    changed();
  }
}
