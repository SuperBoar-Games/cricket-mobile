/// Which release the app offers, from what GitHub answers.
library;

import 'package:cricket/models.dart';
import 'package:cricket/update.dart';
import 'package:flutter_test/flutter_test.dart';

Json file(String name, {String? digest = 'sha256:abc'}) => {
  'name': name,
  'size': 100,
  'digest': digest,
  'browser_download_url': 'https://test/$name',
};

Json release(int code, {bool pre = false, bool draft = false, List<Json>? assets}) => {
  'draft': draft,
  'prerelease': pre,
  'body': ' - Faster \n',
  'assets': assets ?? [file('notes.txt'), file('gullysquare-0.$code.0-$code-arm64.apk')],
};

void main() {
  int? stable(List<Json> all) => newest(all, nightly: false)?.code;
  int? nightly(List<Json> all) => newest(all, nightly: true)?.code;

  test('stable leaves out nightly versions, nightly takes whichever is newer', () {
    expect(stable([release(9, pre: true), release(5), release(7)]), 7);
    expect(nightly([release(9, pre: true), release(5), release(7)]), 9);
    expect(nightly([release(9, pre: true), release(12)]), 12);
  });

  test('version codes are compared as numbers, in any order', () {
    expect(stable([release(99), release(100), release(9)]), 100);
  });

  test('an update brings the notes of every version that was skipped, the newest first', () {
    final all = [release(9, pre: true), release(5), release(8), release(7), release(10, draft: true)];
    expect([for (final r in since(5, all, nightly: false)) r.code], [8, 7]);
    expect([for (final r in since(5, all, nightly: true)) r.code], [9, 8, 7]);
    expect(since(8, all, nightly: false), isEmpty);
  });

  test('a release that cannot be installed or checked is passed over', () {
    final broken = [
      release(9, draft: true),
      release(9, assets: []),
      release(9, assets: [file('gullysquare-0.9.0-9-x64.apk')]),
      release(9, assets: [file('gullysquare-0.9.0-9-arm64.apk', digest: null)]),
    ];
    expect(stable([...broken, release(4)]), 4);
    expect(stable(broken), isNull);
    expect(nightly([]), isNull);
  });

  test('an update waits for an own auction or match, not for those of others', () {
    Json cup(String status, {bool yours = true}) => {'status': status, 'organising': false, 'team': yours ? <String, dynamic>{} : null};
    expect(playing([cup('auction')], []), isTrue);
    expect(playing([cup('auction', yours: false), cup('trading')], []), isFalse);
    for (final s in ['toss', 'teams', 'playing']) {
      expect(
        playing([], [
          {'status': 'finished'},
          {'status': s},
        ]),
        isTrue,
        reason: s,
      );
    }
    expect(
      playing([], [
        {'status': 'invited'},
        {'status': 'finished'},
      ]),
      isFalse,
    );
  });

  test('a name with dashes, notes and the digest are read', () {
    final r = Release.of(release(1, assets: [file('cricket-nightly-2026-12-24-29712345-arm64.apk')]))!;
    expect((r.name, r.code, r.notes, r.sha256), ('nightly-2026-12-24', 29712345, '- Faster', 'abc'));
  });
}
