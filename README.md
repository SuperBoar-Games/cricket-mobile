# Cricket, the phone app

Flutter, Android and iPhone from one code. It shows pages only: every rule, price, clock and permission is the server's.

    flutter run --dart-define=API=http://10.0.2.2:18080 --dart-define=ACCOUNTS=http://10.0.2.2:18090
    flutter test
    flutter build apk --release --dart-define=API=https://... --dart-define=ACCOUNTS=https://...

After a clone, turn on the checks before each commit (`.githooks/pre-commit`: formatting, secrets, analysis): `git config core.hooksPath .githooks`.

`API` defaults to a server on port 18080 of the machine that runs the emulator, `ACCOUNTS` to the sign-in service on port 18090.

| File | Holds |
| --- | --- |
| `link.dart` | the one WebSocket, the server's clock, coming back after a break |
| `room.dart` | one cup and its chat as last described by the server, and the player's actions |
| `api.dart`, `accounts.dart`, `session.dart`, `models.dart` | HTTP, the sign-in service and its tokens, who is signed in, names for the JSON |
| `cups.dart`, `cup.dart`, `team_form.dart` | list of cups, one cup and its tabs, the team |
| `auction.dart`, `nominate.dart`, `bid_bar.dart`, `countdown.dart`, `feel.dart` | the auction, choosing unsold players, its buttons, the clock, sound and vibration |
| `frame.dart`, `menu.dart` | the pages over the menu: a new one is a value of `Place`; the menu itself, where it needs a tile |
| `ways.dart` | how Glory, Immortal and Friendly stand, in the words the home page and the menu share |
| `first.dart`, `first_parts.dart` | the first open over the home page's map: the opening, the account, waiting for approval |
| `front.dart`, `world.dart`, `map.dart` | the home page with what is most urgent; its map as a widget; the mountain and the islands it is made of |
| `sea.dart`, `breakers.dart`, `shaders/` | the water of the map and what floats on it, the waves that break there; the shaders of the water |
| `spotlight.dart` | looking at one way to play on the map: the camera, the dark around it, and what comes alive |
| `mine.dart`, `my_matches.dart` | your franchise, cups and matches, shared by the home page and Matches; one match in a list |
| `gullyverse.dart`, `franchise.dart`, `legacy.dart`, `verse_guide.dart` | Glory and Immortal, creating a franchise, its history, how both are played |
| `cup_card.dart`, `grades.dart` | a cup in a list, how good its squads are |
| `pages.dart`, `guide.dart` | matches and results, season, player pool; how to play and reporting a bug |
| `statistics.dart`, `career.dart`, `compare.dart` | the boards and records, one player's matches in the game, search, sorting and marks of the player pool |
| `players.dart`, `chat.dart`, `settings.dart` | the other pages |
| `update.dart`, `Updates.kt` | new versions from GitHub releases, see Releases |
| `theme.dart`, `widgets.dart` | colours and type, shared parts |
| `sheet.dart`, `sections.dart` | sheets and the parts of a page, both follow the finger |
| `motion.dart`, `stumps.dart` | the springs and everything that moves with them, pulling to refresh; the stumps, bails and ball it draws |

The 3D view is built by `scene/app/build.sh` of cricket-match3d, which puts `libmatch3d.so` and its files under `android/app/src/main`. They are kept in this repository, so that a release needs nothing else, and `match3d.pin` names the commit they are from.

A new section of a cup (schedule, trades, match) is a value of `Part` in `cup.dart` and a page that takes the `Room`.

`tool/art.ts` and `tool/assets.py` make `assets/`, the launcher icon and `lib/kit.dart` from the folder of the web pages. `tool/map.py` makes `assets/map/`, the islands from the same art and the crowns from `tool/crown.png` and `tool/crown_open.png`.
`tool/frames.dart` is the app with frame times in the log.

The code can be read but is not open source, see [LICENSE](LICENSE). What is not ours is in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Changing the name, the id or the holder

| What | Where |
| --- | --- |
| the id on Android | `applicationId` in `android/app/build.gradle.kts`, `com.superboar.cricket`. Not to be changed after the first release. The Kotlin package and `namespace` can stay |
| the id on iPhone | Bundle Identifier of the target Runner, in Xcode |
| the name shown | `appName` in `lib/theme.dart`, `label` in `android/app/build.gradle.kts`, `CFBundleDisplayName` in `ios/Runner/Info.plist`, and `LICENSE` |
| the holder of the rights | `LICENSE` |

## Cricket Dynasty and Cricket Dev

The address in a build decides which app it is, so both can be on one Android phone, each with its own sign-in and settings:

| `API` | App | Id | Key |
| --- | --- | --- | --- |
| `https://...`, the live server | Cricket Dynasty | `com.superboar.cricket` | that of the releases |
| `http://...` or none, a server for development | Cricket Dev, with a blue icon | `com.superboar.cricket.dev` | the computer's debug key |

People get Cricket Dynasty alone, and choose stable or nightly versions in Settings. On an iPhone there is one app for both.

## Releases

A build with `--dart-define=RELEASES=owner/name` updates itself from the releases of that public GitHub repository, which is this one (Settings, Updates). The app carries no token. Without it the group, the code and the permission to install are left out: build for Google Play that way, because Play forbids apps that update themselves.

`tool/release.sh` builds the file, `.github/workflows/app.yml` publishes it:

- Stable: push a tag `v0.0.1`, then `v0.0.2` and so on until the game is open to everyone, which is `v1.0.0`. The text of an annotated tag (`git tag -a`) becomes the notes in the app.
- Nightly: every night when something changed on `main`, with the commit titles as notes. The newest 14 are kept.

The file's name, `cricket-NAME-CODE-arm64.apk`, tells the app the version. `CODE` is Android's version code, the minutes since 1970, so a later build is always the newer one. The app only takes files for which GitHub gives a SHA-256.

### On an iPhone

Each release also gets an unsigned `.ipa`, a little later than the Android file. A tester signs it with their own Apple account:

1. Install [AltStore Classic](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows) or [SideStore](https://docs.sidestore.io/docs/faq). Both need a computer for that.
2. Add the source `https://github.com/OWNER/NAME/releases/latest/download/altstore.json` and install the app from it. It follows the stable versions. For a nightly one, open its `.ipa` from the release page.

With a free Apple account:

- The app stops opening after 7 days unless AltStore or SideStore has refreshed it ([Apple](https://developer.apple.com/support/compare-memberships/), [AltStore](https://faq.altstore.io/altstore-classic/your-altstore)).
- At most 3 such apps on a phone, AltStore or SideStore included ([Apple](https://developer.apple.com/support/compare-memberships/), [SideStore](https://docs.sidestore.io/docs/faq)).
- No push notifications: they need the paid programme ([Apple](https://developer.apple.com/help/account/reference/supported-capabilities-ios/)).

The app does not update itself on an iPhone, and has no Updates group there.

### Once, before the first release

1. Make the key. Give the password when asked:

       mkdir -p ~/.cricket
       keytool -genkeypair -keystore ~/.cricket/release.keystore -storetype PKCS12 -alias cricket -keyalg RSA -keysize 4096 -validity 10000

2. Keep a copy of the file and the password in two safe places. **Without them nobody can update any more**: everyone would have to remove the app and install it afresh. Never put them into a repository.
3. To sign on your own computer, write `~/.cricket/key.properties` (or set the same names in the environment):

       CRICKET_KEY=/home/you/.cricket/release.keystore
       CRICKET_KEY_PASSWORD=...

   Without a key a release build is signed with the debug key, with a warning, and `tool/release.sh` refuses it.
4. In the settings of the repository, under Environments, make `release`. Under "Deployment branches and tags" allow only the branch `main` and the tags `v*`, and add two secrets there, not to the repository as a whole:

   | Secret | Value |
   | --- | --- |
   | `CRICKET_KEY_BASE64` | what `base64 -w0 ~/.cricket/release.keystore` prints |
   | `CRICKET_KEY_PASSWORD` | the password |

   A reviewer for the environment would also have to approve every nightly version.
5. Under Rules, let only the people who may release push to `main` and make tags `v*`: whoever can do that can sign a version.
6. Under Secrets and variables, Actions, add the variables `API`, the address of the server (`https://...`), and `ACCOUNTS`, that of the sign-in service. Without `API` the workflow does nothing.
7. Install the first released file by hand on each phone. An app signed with the debug key has to be removed first.
