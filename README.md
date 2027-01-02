# KikuEngine

The music player behind [Kiku](../../../Kiku), with ready-made music screens for phone, TV, iPad and Mac apps: for apps that play from your own Jellyfin server, on Android, iPhone, iPad and Mac.

## What it holds

| Part | Android | Apple |
|---|---|---|
| Player, queue, crossfade, downloads | `Playback`, `Fade`, `Store` | `Playback`, `Fade` |
| Sign-in, server and library | `Api`, `Pages`, `Lists`, `Kept`, `Credits`, `Mixes` | the same, plus `Covers` |
| Settings of the music | `Store`, `Asian` (songs to leave out) | `Store` in `Api`, `Asian` |
| Playing across devices | `Connect`, `Shared` | `Connect`, `Shared` |
| Menus, hearts and settings, the same in every app | `Acts` (`acts`, `Likes`, `options`) | `MusicUi` (`acts`, `options`), in `KikuMusic` |
| Music screens | for a TV and its remote, the `tv` module: `TvMusic`, `Kit` | for iPad and Mac, `KikuMusic`: `MusicTab`, `MusicPage`, `Kit` |
| A whole phone app, in Kiku's looks, with its own settings (look, first page, lyrics) | the `phone` module: `PhoneMusic`, `Prefs` | `KikuPhone`: `PhoneMusic`, `Prefs` |
| What the app gives it | `Host` | `Engine` |

`Deck` is what screens should use: it controls this device's music, or another device's when that is where it plays.

## Use it on Android

Android 8 or newer. In the app's `settings.gradle.kts`, with this folder next to the app's own:

```kotlin
includeBuild("../../KikuEngine/android")
```

Then add `implementation("com.personal.kiku:engine")`. In `Application.onCreate`, fill in `Host` first (version, icon, screen, servers), then call `init` on
`Store`, `Asian`, `Pages`, `Net`, `Downloads`, `Playback` and `Connect`, as Kiku's `MainActivity.kt` does. The app's manifest declares the service
`com.personal.kiku.PlaybackService` and its foreground-service permissions; copy them from Kiku.

Songs in formats Android can't open (WMA, APE, AIFF and the like) are converted by the server. If the app brings a decoder library for Media3, such as Jellyfin's FFmpeg build, it is used for what the device can't decode.

### A whole music section on a TV

Ask for `com.personal.kiku:tv` instead. The engine then draws the music tab, pages, player, menus and dialogs, so a feature added here reaches every TV app with its next build. The app only lends its look:

1. Write a `Kit`: your buttons, cards, colours, dialogs, and how to go to a page and back.
2. Make one `TvMusic(kit)`. Show `Section()` as the music tab and `Page(place)` for each `Place` that `Kit.go` is given, and call `Watch()` and `Windows()` once, on top of everything.
3. In your settings, draw one row for each of `options()`.
4. Count `Connect.screens` up in `onStart` and down in `onStop`, so other devices can find the TV.

JellyTV's `MusicKit.kt` is a complete example.

### A whole phone app

Ask for `com.personal.kiku:phone` instead. `PhoneMusic()` is everything Kiku shows, from signing in to settings, in its three looks; put it in `setContent`. The app keeps what is its own: its addresses, icon, widget and updates.
`updates` draws lines under the version in Settings, `started` is called once someone is signed in, and setting `openPlayer` to true opens the player. Kiku's `MainActivity.kt` is a complete example.

## Use it on iPhone, iPad and Mac

iOS 17 or macOS 14 and newer. Add this folder as a local Swift package and `import KikuEngine`. When the app starts, set `Engine.servers`, `Engine.changed`,
`Engine.missed` and `Engine.shows`, then call `Net.shared.start()` and `Connect.shared.start()`. Playing in the background needs the `audio` background mode.

### The music screens on iPad and Mac

Take the product `KikuMusic` instead; it brings the engine along. It draws the music tab, pages, bar, player, menus, questions and settings, so a feature added here reaches every app with its next build. The app only lends its look:

1. Write a `Kit`: your colours and fonts (`Style`), buttons, rows and pictures, and how to go to a page. Set `MusicUi.kit` at launch.
2. Show `MusicTab()` as the music tab and `MusicPage(start:)` for each item that `Kit.go` is given.
3. Put `.modifier(Listening(front:))` on every page, for the bar and the player, and `.modifier(MusicAsks())` once around them all.
4. Put `MusicSettings()` in your settings form. On a Mac, show `MiniPlayer` in a small window of its own.
5. Call `MusicUi.shared.enter()` when someone comes in and `leave()` when they go.

RedTV's `ios/RedTV/Kiku/Host.swift` is a complete example, for both iPad and Mac.

### A whole phone app

Take the product `KikuPhone` instead. Call `PhoneMusic.start()` at launch, after setting `Engine.servers` and `Engine.shows`, and show `PhoneMusic()`: everything Kiku shows, from signing in to settings, on iPhone and iPad. Kiku's `KikuApp.swift` is a complete example.

## Adding to the music screens

Menu lines, likes, the sleep timer and settings are made in one place on each system, `Acts.kt` on Android and `Ui.swift` on Apple, and every app draws them. A new menu line or setting then shows up in all of them by itself.
The phone screens put the ones they know in their own order and with their own icon (`ICONS` and `PLACED` on Android, `LINES` and `PLACED` on Apple), and new ones at the end. What menus need from an app around them is a `Shell`; `Kit` is one with a look added. An app that keeps its own music pages can use just these: RedHUD's `Music.kt` is a `Shell`, and its `Menus.kt` draws the menus.

## An app with several people

For an app that signs people in itself. Each person then has their own settings, queue, downloads and excluded-songs switch, and the engine saves no sign-in.

- **Android:** after the `init` calls, use `Store.enter` when someone comes in and `Store.leave` when they go. `Host.client` is the app's own name on the server, and has to stay `Kiku` for an app whose music other devices should control. `Host.library = false` skips the daily copy of the whole library, `Host.saves = false` leaves out downloads, and `Host.joins = false` makes the device play its own music until someone turns on Share stream. Without `Connect.init`, the app isn't one of the devices that share their settings. JellyTV's `Music.kt` is an example.
- **Apple:** set `Engine.folder` at launch, then use `Store.shared.enter` and `leave`. An app that has its own lock screen buttons, audio session, film player or volume slider sets `Engine.controls`, `publish`, `starting` and `volumed`; see `Engine.swift`.

With nothing set, everything is saved and named as Kiku has it.

## Volume and shared settings

A device tells those that control it how loud it is, and they can change it from 0 to 100.

- **Android:** the phone's own media volume, the one its buttons change, so the number is what you hear. It moves in the phone's own steps. Where it can't be changed, as on some TVs, no volume is offered.
- **iPhone, iPad and Mac:** the player's own volume, on top of the device's, because iOS lets no app set that one. It goes back to 100 when the app restarts. In `KikuMusic` a slider for it appears in the player once another device has turned it down, unless the app has its own (`Kit.volume`).

Wi-Fi quality, crossfade, gapless, normalise volume and autoplay are the same on all devices of one account. Mobile data quality and data saver stay on each device,
so a change elsewhere never costs you mobile data. Everything else, such as the look and downloads, stays local too.

- **The last change wins**, per setting. A device that was away catches up when it connects again, and a change the server couldn't take is sent again every 10 seconds until it arrives.
- Settings nobody has changed since this was added keep their own value, until you control another device: then this one takes over that device's.
- With remote control off ("Allow remote control", on Android "Let other devices play here"), a device takes over settings only from the device it controls, and its volume can't be changed from elsewhere.
- Values that make no sense are ignored, and so are messages an older version doesn't know. Volume and settings are hidden for a device that doesn't report them.

The messages are `kiku:` with `volume` (`to`) and `settings` (each a value and the time it changed, in milliseconds); `state` carries both.

## Versions, and updating the apps

The version is the one line in `ios/Sources/Version.swift`; Android reads it from there. Each app shows the engine version it was built with: Kiku, ReD TV and JellyTV in Settings > About, RedHUD in its device settings.

```bash
./rebuild.sh                      # engine tests, then a build of every app; stops at the first failure
./rebuild.sh --update --dry-run   # what an update would publish and install, and what is in the way
./rebuild.sh --update             # the same list, a question, then it does it
```

Add app names (`./rebuild.sh kiku-iphone`) for only those, for example after an update that stopped halfway. A new app is one line in `APPS` at the top of the script.

**To change the engine:** change it, raise the version, run `./rebuild.sh`, commit, merge into `main`, and `git tag -a v<version> -m "- What changed"`, in words for the people who use the apps. An update refuses an engine that isn't exactly the tagged version. An Android app is only offered as an update with a higher version, so `--update` raises it where needed: when this version is out already, has no section in `CHANGELOG.md`, or lines wait there under Unreleased. The tag's words and those lines become the new section, committed on `feature/engine` and merged once everything is built. The dry run shows it as `2.11.1 > 2.11.4`.

- **Last number:** a fix. **Middle number:** something new that apps may use.
- **First number:** a breaking change, so apps have to change their code. That is anything an app uses that is removed, renamed or starts to need something more (`Host`, `Engine`, `Deck`, `Store`, a new required call at start, a newer Android or iOS), and any change to the names under "Keep these as they are".

### One push for every app

Turned on, a push of a new engine version updates your own devices and the home server, without a question: that push is the go-ahead. Nothing else goes out in public: that waits for `--release`. It is **off** until you turn it on, on the Mac that has the signing keys:

```bash
git config core.hooksPath hooks            # on
git config --unset core.hooksPath          # off
```

```bash
./rebuild.sh --auto --dry-run              # what the next push would do
git push origin main v1.5.0                # the branch and its tag together
./rebuild.sh --release                     # publish what waits; asks first
```

It tests the engine, raises the version of each Android app with the tag's words in its changelog, builds everything, and only then publishes and installs. Then a notification says what was updated, and what waits for you.

- **Public projects wait.** If an app's GitHub project isn't private (JellyTV), or GitHub can't say, the app is built and kept, and nothing of it is pushed. `./rebuild.sh --release` shows all that waits, asks once, and publishes it. A newer version takes the place of one that waits. If the project got other commits meanwhile, it says so, and `./rebuild.sh --update <app>` builds and publishes it instead.
- **Nothing goes out** if a test or build fails, or if the tag has no words.
- **An app is left out** if it has uncommitted changes, or commits that weren't pushed yet, which would go out along with it. So is ReD TV while it is open on the Mac. A device that is asleep doesn't hold up the others.
- **What was left** comes with the next push, or with `./rebuild.sh --update <app>`.
- A push without a new version, such as of this text, only brings what was left.

The log is `~/Library/Logs/KikuEngine.log`, and `./hooks/test.sh` tries it all with made-up apps. JellyTV for Mac isn't in it: its download is made by hand.

**Why the folder next to the apps, and not a package:** it works offline, with one copy of the code and nothing to publish first, and the tag check gives what a package version would. An app can take a fixed version from GitHub instead: on Android replace `includeBuild` with a repository that has the engine and add the version to `com.personal.kiku:engine`; in Xcode replace the local package with the GitHub address and a version. The `v1.2.3` tags are what Swift packages expect.

## When the music stops by itself (Apple)

The engine writes why it started or stopped to `playback.log`, next to the queue: how long a song took to start, who paused it, calls and other interruptions, waiting for data, a song that failed, a piece of a stream that didn't load, the app opening, loading again after an interruption, and iOS restarting its media player. It has no song names and never leaves the device. From a Mac the iPhone is paired with:

```bash
xcrun devicectl device copy from --device <name> --domain-type appDataContainer --domain-identifier com.personal.kiku --source "Library/Application Support/playback.log" --destination playback.log
```

## Keep these as they are

Installed apps find their sign-in, settings, queue and downloads by them:

- the Android package `com.personal.kiku` and the preferences file `kiku`
- the setting names, file names, and the Keychain item `kiku`
- the client name `Kiku` (in Kiku and RedHUD) and the `kiku:` messages, by which devices recognise each other

An app can put a list of explicit song ids in `explicit.txt`, in its assets (Android) or its bundle (Apple). It isn't part of the engine, and must never be in it: this project is public. There is one list, in the private RedTV project (`ios/Brand`). The Android apps have a link to it, and `rebuild.sh` copies it into Kiku for iPhone before each build.

## Test

```bash
cd android && ./gradlew testDebugUnitTest
```

```bash
sh ios/Tests/run.sh && swift test
```

<sub>A personal project, not connected to Jellyfin.</sub>
