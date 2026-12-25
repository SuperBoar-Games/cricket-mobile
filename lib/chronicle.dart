/// The chronicle of a franchise: a way back through its days, with one stop for each match and all that happened in it, for
/// each end of a tournament, and for each beginning.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'gullyverse.dart';
import 'legacy.dart';
import 'match.dart';
import 'models.dart';
import 'motion.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Kind { match, end, other }

/// Events that are told together. Those of an end are in the order of its telling, the others the latest first.
typedef _Stop = ({_Kind kind, List<Json> events});

/// What was won comes first, then the end itself and what follows from it.
const _titles = ['immortalityWon', 'championsWon', 'crownWon', 'divisionWon'];
const _endings = [..._titles, 'cupCompleted', 'promoted', 'relegated', 'qualified', 'retired', 'chapter'];

const _marks = {
  'founded': Icons.flag,
  'auctionStarted': Icons.gavel,
  'campaignStarted': Icons.sailing,
  'championsDrawn': Icons.shuffle,
  'legendBeaten': Icons.star,
  'milestone': Icons.star,
  'injury': Icons.healing,
  'training': Icons.fitness_center,
  'retired': Icons.logout,
};

List<_Stop> _stopsOf(Iterable<Json> events) {
  final stops = <Object, _Stop>{};
  Object? last;
  for (final e in events) {
    final kind = e['fixture'] != null
        ? _Kind.match
        : e['cup'] != null && _endings.contains(e['kind'])
        ? _Kind.end
        : _Kind.other;
    final before = stops[last];
    final again =
        kind == _Kind.other && before?.kind == kind && before!.events.first['kind'] == e['kind'] && before.events.first['cup'] == e['cup'];
    final key = switch (kind) {
      _Kind.match => (kind, e['fixture']),
      _Kind.end => (kind, e['cup']),
      _Kind.other => again ? last! : (kind, e['id']),
    };
    (stops[key] ??= (kind: kind, events: [])).events.add(e);
    last = key;
  }
  for (final s in stops.values) {
    if (s.kind == _Kind.end) s.events.sort((a, b) => _endings.indexOf(a['kind']) - _endings.indexOf(b['kind']));
  }
  return [...stops.values];
}

String _bare(String text) => text.endsWith('.') ? text.substring(0, text.length - 1) : text;

/// The server divides "7 wins in 9 matches · Champion" with a dot.
String _said(String detail) => detail.replaceFirst(' — ', ': ').replaceAllMapped(RegExp(' · (.)'), (m) => ', ${m[1]!.toLowerCase()}');

/// "Lions · Lions won by 2 wickets" names the opponent, who is in the result already when they won.
String _happened(String detail) {
  final [who, ...rest] = detail.split(' · ');
  return rest.isEmpty ? detail : (rest.first.startsWith(who) ? rest.first : '$who: ${rest.first}');
}

String _together(List<String> names) =>
    names.length < 2 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

typedef _Moment = ({String kind, String text});

/// Everybody who trained, or was hurt, in one line. Every other event keeps its own.
List<_Moment> _momentsOf(List<Json> events) {
  Iterable<String> of(String kind) => [
    for (final e in events)
      if (e['kind'] == kind) _bare(e['detail']),
  ];
  _Moment? all(String kind, String end, String word) {
    final names = [for (final said in of(kind)) said.replaceFirst(end, '')];
    return names.isEmpty ? null : (kind: kind, text: '${_together(names)} $word');
  }

  return [
    for (final kind in ['legendBeaten', 'milestone'])
      for (final text in of(kind)) (kind: kind, text: text),
    ?all('injury', ' was injured', 'injured'),
    ?all('training', ' completed a training session', 'trained'),
  ];
}

class ChroniclePage extends StatelessWidget {
  const ChroniclePage({super.key, this.verse});

  /// Whose tournaments can be opened, and which place was reached in them.
  final Verse? verse;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Chronicle',
    body: Paged('/v1/gullyverse/chronicle', 'events', sand: true, loading: const Loading('Loading the chronicle', [Pale.list]), (
      context,
      pages,
    ) {
      final matches = {
        for (final page in pages)
          for (final m in (page['matches'] as List? ?? const []).cast<MyFixture>()) m.id: m,
      };
      final days = <String, List<_Stop>>{};
      for (final stop in _stopsOf(pages.expand((p) => (p['events'] as List).cast<Json>()))) {
        (days[dayText(context, _at(stop.events.first))] ??= []).add(stop);
      }
      return [
        if (days.isEmpty) const Nothing('Nothing has happened yet', 'Your matches and titles are written down here.'),
        for (final MapEntry(key: day, value: stops) in days.entries) ...[
          SandHead(day),
          for (final (i, stop) in stops.indexed)
            CustomPaint(
              painter: _Way(first: i == 0, last: i == stops.length - 1),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: _stop(context, stop, matches[stop.events.first['fixture']]),
              ),
            ),
        ],
      ];
    }),
  );

  static DateTime _at(Json e) => DateTime.parse(e['at']).toLocal();

  Widget _stop(BuildContext context, _Stop stop, MyFixture? match) => switch (stop.kind) {
    _Kind.match when match != null && match.over => _Played(match, stop.events),
    _Kind.end => _Ended(stop.events, verse),
    _ => _Other(stop.events),
  };
}

/// The dotted way runs behind the signs, from the first to the last of a day.
class _Way extends CustomPainter {
  const _Way({required this.first, required this.last});
  final bool first, last;

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = const Color(0xffa08a6c);
    for (var y = first ? size.height / 2 : 3.5; y < (last ? size.height / 2 : size.height); y += 7) {
      canvas.drawCircle(Offset(18, y), 1.8, dot);
    }
  }

  @override
  bool shouldRepaint(_Way old) => old.first != first || old.last != last;
}

/// A sign on the way and its card, which opens something.
class _Row extends StatelessWidget {
  const _Row(this.sign, this.card, {this.onTap, this.night = false});
  final Widget sign, card;
  final VoidCallback? onTap;
  final bool night;

  @override
  Widget build(BuildContext context) {
    final inside = night
        ? Night(padding: const EdgeInsets.all(12), child: card)
        : DecoratedBox(
            decoration: SandCard.ground,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: card),
          );
    return MergeSemantics(
      child: Row(
        spacing: 10,
        children: [
          sign,
          Expanded(
            child: onTap == null
                ? inside
                : Semantics(
                    button: true,
                    child: Give(GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: inside)),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The scores between both shirts, how it ended, and what else happened there.
class _Played extends StatelessWidget {
  const _Played(this.match, this.events);
  final MyFixture match;
  final List<Json> events;

  static const _letters = {'won': 'W', 'lost': 'L', 'tied': 'T'};

  @override
  Widget build(BuildContext context) {
    final m = match, score = m.totals, number = m.match;
    final rival = m.rival, soft = sandText.copyWith(height: 1.3);
    return _Row(
      ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: switch (m.outcome) {
              'won' => const Color(0xff14532d),
              'lost' => Tone.dangerFill,
              _ => Shade.dark2,
            },
            shape: BoxShape.circle,
          ),
          child: SizedBox.square(
            dimension: 36,
            child: Center(
              child: Text(
                _letters[m.outcome] ?? 'N',
                textScaler: TextScaler.noScaling,
                style: big(18, color: Shade.cream, height: 1),
              ),
            ),
          ),
        ),
      ),
      onTap: () => number != null && m.scorecard
          ? open<void>(context, MatchPage(number)).ignore()
          : open<void>(context, CupPage(CupLink(m.cup))).ignore(),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          // Both of one size, also when the words are large.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Row(
              children: [
                Shirt(m.jersey, m.emblem, size: 44),
                if (score == null)
                  const Expanded(
                    child: Text('No play', textAlign: TextAlign.center, style: sandText),
                  )
                else
                  for (final (i, s) in [score.you, score.them].indexed)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: i == 0 ? Alignment.centerLeft : Alignment.centerRight,
                          child: Text(
                            s,
                            semanticsLabel: '${i == 0 ? 'You' : 'They'} $s',
                            style: big(26, color: Shade.dark, height: 1),
                          ),
                        ),
                      ),
                    ),
                if (rival != null) Shirt(rival.$1, rival.$2, size: 44) else const SizedBox(width: 44),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_bare(m.text ?? ''), style: bold.copyWith(color: Shade.dark, height: 1.25)),
              Text('${m.home ? 'At home' : 'Away'} against ${m.against}', style: soft),
              Text('${m.cupName}, ${timeText(context, ChroniclePage._at(events.first))}', style: soft),
            ],
          ),
          if (_momentsOf(events) case final moments when moments.isNotEmpty)
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 5, children: [for (final m in moments) _Note(m)]),
        ],
      ),
    );
  }
}

/// Something that happened in a match, on gold when it is worth a mention of its own.
class _Note extends StatelessWidget {
  const _Note(this.moment);
  final _Moment moment;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const {'legendBeaten', 'milestone'}.contains(moment.kind) ? Shade.gold : const Color(0x142f2531),
      borderRadius: const BorderRadius.all(Radius.circular(12)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(7, 4, 10, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(_marks[moment.kind], size: 17, color: Shade.dark),
          Flexible(
            child: Text(moment.text, style: const TextStyle(fontSize: 14, height: 1.25, color: Shade.dark)),
          ),
        ],
      ),
    ),
  );
}

/// The end of a tournament: with what was won, or else the place that was reached.
class _Ended extends StatelessWidget {
  const _Ended(this.events, this.verse);
  final List<Json> events;
  final Verse? verse;

  @override
  Widget build(BuildContext context) {
    final [first, ...others] = events;
    final v = verse;
    final String kind = first['kind'];
    final title = _titles.contains(kind), crown = kind == 'crownWon' || kind == 'immortalityWon';
    final t = v?.career.tournaments.where((t) => t.cup == first['cup']).firstOrNull;
    final soft = title ? seaText : sandText;
    final prize = crown
        ? const ExcludeSemantics(child: Crown(true, size: 68))
        : title
        ? const SizedBox(
            width: 76,
            height: 50,
            child: FittedBox(
              child: CustomPaint(size: Size(160, 104), painter: Trophy.gold()),
            ),
          )
        : t?.rank == null
        ? null
        : Text(placeText(t!.rank!), style: big(30, color: Shade.dark, height: 1));
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(_bare(_said(first['detail'])), style: big(19, color: title ? Shade.cream : Shade.dark, height: 1.2)),
        for (final e in others) Text(_said(e['detail']), style: soft),
        Text(timeText(context, ChroniclePage._at(first)), style: soft),
      ],
    );
    return _Row(
      Disc(Icon(title ? Icons.emoji_events : Icons.flag), won: title),
      night: title,
      onTap: v == null || t == null ? null : () => v.open(t.cup),
      largeText(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [?prize, words])
          : Row(
              spacing: 14,
              children: [
                ?prize,
                Expanded(child: words),
              ],
            ),
    );
  }
}

class _Other extends StatelessWidget {
  const _Other(this.events);
  final List<Json> events;

  @override
  Widget build(BuildContext context) {
    final moments = _momentsOf(events), time = Text(timeText(context, ChroniclePage._at(events.first)), style: sandText);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final text in [
          for (final e in events)
            if (!moments.any((m) => m.kind == e['kind'])) e['kind'] == 'matchPlayed' ? _happened(e['detail']) : _said(e['detail']),
          for (final m in moments) m.text,
        ])
          Text(text, style: const TextStyle(fontSize: 15, height: 1.35, color: Shade.dark)),
      ],
    );
    return _Row(
      Disc(Icon(_marks[events.first['kind']] ?? Icons.sports_cricket)),
      largeText(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [words, time])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Expanded(child: words),
                time,
              ],
            ),
    );
  }
}
