# GullySquare for phones

The app of [GullySquare](https://cricket.superboar.com), in Flutter. Buy a squad at a live auction, play the league, and watch the matches in 3D.

**Android:** download the newest version from [Releases](https://github.com/SuperBoar-Games/cricket-mobile/releases/latest). It updates itself after that.

## Develop

```sh
git config core.hooksPath .githooks
flutter pub get
flutter analyze && flutter test
flutter run --dart-define=API=http://10.0.2.2:18080 --dart-define=ACCOUNTS=http://10.0.2.2:18090
```

`API` is the game server and `ACCOUNTS` the sign-in service. With an `https` address the build is GullySquare, with any other it is GullySquare Dev, a second app whose icon is a blueprint of the mark.

The app only shows what the server sends: no rules and no numbers are worked out here. The 3D view (`libmatch3d.so`, `assets/match3d`) is built in another repository, and `match3d.pin` names its commit.

## Releases

- **Stable:** a tag such as `v0.0.3` on a commit that `dev` has. What stands under Next in `CHANGELOG.md` becomes the notes in the app, and gets the number of the version on `dev` afterwards. `main` moves to the tag in the same push:

  ```sh
  git tag -a v0.0.4 -m v0.0.4 origin/dev && RELEASE=v0.0.4 git push --atomic origin v0.0.4 'v0.0.4^{commit}:refs/heads/main'
  ```

- **Nightly:** the same app with a night sky as its icon, built every night from `dev` when something changed. Its tag is on `main`, and its notes name the commit of `dev`.

GitHub builds, signs and publishes both (`.github/workflows/app.yml`). To build one yourself, use `tool/release.sh`; it needs the signing key in `~/.cricket/key.properties`.

## Licence

The code may be read but is not open source: [LICENSE](LICENSE). Other people's parts: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
