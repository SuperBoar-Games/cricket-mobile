import 'package:cricket/commentary_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026);
  CommentaryBroadcast story(int priority, List<String> words) => CommentaryBroadcast(
    priority,
    now.add(const Duration(seconds: 20)),
    true,
    words.map((word) => CommentaryTurn('aditya', 'Aditya Menon', word, 2000, null)).toList(),
  );
  test('a major event replaces stale analysis at the next thought', () {
    final q = CommentaryQueue();
    expect(q.push(story(3, ['analysis', 'old follow-up']), now)?.text, 'analysis');
    expect(q.push(story(1, ['wicket']), now), isNull);
    q.push(story(4, ['a later single']), now);
    expect(q.take(now)?.text, 'wicket');
    expect(q.take(now), isNull);
  });
  test('expiry and skip discard all pending turns', () {
    final q = CommentaryQueue();
    expect(q.push(story(2, ['old']), now.add(const Duration(seconds: 21))), isNull);
    q.push(story(2, ['first', 'second']), now);
    q.clear();
    expect(q.take(now), isNull);
  });
}
