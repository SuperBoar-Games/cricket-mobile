import 'package:cricket/as_it_was.dart';
import 'package:cricket/game.dart';
import 'package:cricket/highlights.dart';
import 'package:flutter_test/flutter_test.dart';

Event delivery(int number, {int boundary = 0, bool wicket = false, bool fifty = false}) => Event({
  'number': number,
  'takes': 6500,
  'ball': {
    'batter': 'x1',
    'bat': boundary,
    'boundary': boundary,
    if (wicket) 'dismissal': {'batter': 'x1', 'how': 'bowled'},
  },
  if (fifty)
    'bat': [
      {'player': 'x1', 'runs': 51, 'balls': 30},
    ],
});

void main() {
  test('keeps only the requested moments and shows a boundary milestone once', () {
    final clips = highlightClips([
      delivery(1),
      delivery(2, boundary: 6),
      delivery(3, boundary: 4, fifty: true),
      const Event({
        'number': 4,
        'inningsEnd': {'target': 159},
      }),
      delivery(5, wicket: true),
      const Event({
        'number': 6,
        'inningsEnd': {'runs': 159},
      }),
    ]);
    expect(clips.map((clip) => clip.title), ['Six', 'Half-century · Four', 'Innings break', 'Wicket']);
    expect(clips.singleWhere((clip) => clip.title == 'Innings break').duration, 5000);
  });

  test('a ball from the old game has no picture', () {
    expect(
      wasFilmed(
        const Ball({
          'tracking': {'speed': 0, 'carry': 94},
        }),
      ),
      isFalse,
    );
    expect(
      wasFilmed(
        const Ball({
          'tracking': {'speed': 36, 'carry': 94},
        }),
      ),
      isTrue,
    );
  });

  test('keeps wickets before routine fours when the reel is full', () {
    final clips = highlightClips([for (var n = 1; n <= 60; n++) delivery(n, boundary: 4), delivery(61, wicket: true)]);
    expect(clips.fold(0, (total, clip) => total + clip.duration), lessThanOrEqualTo(300000));
    expect(clips.last.title, 'Wicket');
  });
}
