import 'dart:io';

import 'package:cricket/game.dart';
import 'package:cricket/voice_commentary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('live commentary has recorded clips for the match panel', () async {
    final panel = await CommentaryPanel.load(41);
    final again = await CommentaryPanel.load(41);
    for (final cue in ['toss', 'fourAlt', 'six', 'caught', 'bowled', 'hundred', 'interval', 'timeout', 'win', 'noResult']) {
      final file = panel.file(cue);
      expect(file, again.file(cue));
      expect(File('assets/sounds/$file.wav').existsSync(), isTrue);
    }
  });

  test('the event determines the reaction once it has settled', () {
    final caught = Event({
      'ball': {
        'dismissal': {'how': 'caught'},
      },
    });
    expect(spokenCue(caught), 'caught');
    expect(spokenCue(const Event({'innings': 0, 'inningsEnd': <String, dynamic>{}})), 'interval');
    expect(spokenCue(const Event({'innings': 1, 'inningsEnd': <String, dynamic>{}})), isNull);
    expect(
      spokenCue(
        const Event({
          'result': {'kind': 'tied'},
        }),
      ),
      'tie',
    );
  });
}
