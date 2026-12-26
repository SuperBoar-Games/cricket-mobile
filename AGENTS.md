# Cricket app

For coding agents and people new to this repository.

The phone app of Cricket Dynasty in Flutter, for Android and iPhone. It shows pages only. The first line of each file in `lib/` says what it holds.

**Set up first:** [DEVELOPMENT.md](https://github.com/SuperBoar-Games/cricket-backend/blob/dev/docs/DEVELOPMENT.md) in `cricket-backend` (`../backend/docs/DEVELOPMENT.md` when the repositories lie side by side) leads from a bare computer to a running game: tools, databases, sign-in, server, website, app. Its table of common faults comes before guessing.

## Checks

```sh
flutter pub get --enforce-lockfile
flutter analyze && flutter test
flutter build apk --debug --target-platform android-arm64 --dart-define=API=http://127.0.0.1:18080 --dart-define=ACCOUNTS=http://127.0.0.1:18090
```

Say in the pull request which of them ran and what was not checked.

## Rules for this repository

- The two addresses are built in: another server means another build. Step 7 of the guide has the values for cable, Wi-Fi and emulator.
- `libmatch3d.so`, `assets/match3d` and `match3d.pin` come from `cricket-match3d` together: never change one alone.
- Never install on, or uninstall from, somebody's phone unasked. Say what was seen on a phone and what in widget tests alone.
- Release keys never enter the repository.

## Rules for all six

The six are `cricket-engine`, `cricket-backend`, `cricket-web`, `cricket-mobile`, `cricket-match3d` and `superboar-accounts`.

- Work on a branch named for the change and open a pull request to `dev`. Never push to `dev` or `main`, never force a push, never skip the hooks (`git config core.hooksPath .githooks` turns them on).
- No secrets in a commit, a log, a pull request or a chat: no passwords, keys, tokens, `.env` files, database dumps or `backend/dev/local`.
- No real players' names in tests, examples or screenshots. Invent them.
- Website and app change together: what one shows, the other shows, in the same words. Name both pull requests in each other.
- The engine owns the rules of cricket, the server everything else that is decided or counted. Website and app show what the server sends and work nothing out again.
- Tests run only against the throwaway database at `127.0.0.1:55497`. Never point anything at a database with people's data, and never delete a container, volume or backup unasked.
- Other people's code, fonts, pictures and data need a licence that allows it, and a line in `THIRD_PARTY_NOTICES.md` where the repository has one.
- Do what was asked. Report other faults you find instead of mending them along the way.
