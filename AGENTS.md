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

**What runs where:** a commit formats and analyses. A push runs every test (`.githooks/pre-push`, 75 s) when the app or its tests changed. GitHub runs all but eleven tests (`LONG` and `auction_head_test` in `ci.yml`), which play whole innings, matches or auctions. Releases and nightly builds are `app.yml`.

Say in the pull request which of them ran and what was not checked.

## The cycle

The same in all six repositories.

1. Work on a branch named for the change and open a pull request to `dev`, never to `main`. GitHub checks each pushed state of it once; a newer push ends the older run.
2. What plays matches, auctions or cups runs before a push on your own machine (`.githooks/pre-push`), never on GitHub.
3. A merge into `dev` checks nothing again. When a lock file, a pin or a tool's version changed, it fills the caches for the next pull requests.
4. `main` is what is live. Only a release moves it, together with its tag, forward to a commit that `dev` has. Going back to an older release leaves it alone.
5. Nobody pushes to `dev` or `main`, forces a push, deletes one of the two, moves a tag or leaves out the hooks (`--no-verify`). The hooks refuse it, and GitHub reports what came to `main` around them.

## A release

The same in all six repositories. Only when the person asks for one: a merge into `dev` is not a release.

1. Release only what changed since its last tag. The app takes the longest, so leave it out when nothing in it is new.
2. The order is `superboar-accounts`, `cricket-backend`, `cricket-web`, `cricket-mobile`. Wait for each to succeed before the next.
3. Before it, look only at whether the pull requests meant for it are in `dev` with their checks passed. The workflows compare the rest.
4. Accounts, server and website: `gh workflow run release.yml`. It tags the release and moves `main`. App: the one command under Releases in the README of `cricket-mobile`, which pushes the tag and moves `main` together. The hook there needs Python: see that it runs before the first release from a computer.
5. When GitHub does not get a connection, run the failed jobs again (`gh run rerun ID --failed`), with the same tag. When a job hangs on it, cancel the run first. After any other failure stop and report the error.
6. The release of the app is done when Android is published. The iPhone build waits for a free Mac and finishes alone: report it as queued.
7. No syncing or building on your own computer as part of it, unless asked. Report the versions, what failed and what is still queued.

## Rules for this repository

- The two addresses are built in: another server means another build. Step 7 of the guide has the values for cable, Wi-Fi and emulator.
- `libmatch3d.so`, `assets/match3d` and `match3d.pin` come from `cricket-match3d` together: never change one alone.
- Never install on, or uninstall from, somebody's phone unasked. Say what was seen on a phone and what in widget tests alone.
- Release keys never enter the repository.

## Rules for all six

The six are `cricket-engine`, `cricket-backend`, `cricket-web`, `cricket-mobile`, `cricket-match3d` and `superboar-accounts`.

- Keep to the cycle above. `git config core.hooksPath .githooks` turns the hooks on, once in each clone.
- No secrets in a commit, a log, a pull request or a chat: no passwords, keys, tokens, `.env` files, database dumps or `backend/dev/local`.
- No real players' names in tests, examples or screenshots. Invent them.
- Website and app change together: what one shows, the other shows, in the same words. Name both pull requests in each other.
- The engine owns the rules of cricket, the server everything else that is decided or counted. Website and app show what the server sends and work nothing out again.
- Tests run only against the throwaway database at `127.0.0.1:55497`. Never point anything at a database with people's data, and never delete a container, volume or backup unasked.
- Other people's code, fonts, pictures and data need a licence that allows it, and a line in `THIRD_PARTY_NOTICES.md` where the repository has one.
- What a pull request changes gets a line under Next in `CHANGELOG.md`, in plain words. A release takes its notes from there, and stops when there are none.
- Do what was asked. Report other faults you find instead of mending them along the way.
- Mend the cause, not the symptom. When a check fails on GitHub, read its log before the next push.
- What two pages show alike is one part with settings, never a copy.
- Players still open old matches: website and app must show those too, also when a field is missing in them.
- When `dev` has moved on and clashes with a branch, merge `dev` into the branch.
- Merge a pull request only when the person asked for it and its checks have passed.
