# KikuEngine

The music player behind [Kiku](../../../Kiku), without any screens: for apps that play from your own Jellyfin server, on Android, iPhone, iPad and Mac.

## What it holds

| Part | Android | Apple |
|---|---|---|
| Player, queue, crossfade, downloads | `Playback`, `Fade`, `Store` | `Playback`, `Fade` |
| Sign-in, server and library | `Api`, `Pages`, `Lists`, `Kept`, `Credits`, `Mixes` | the same, plus `Covers` |
| Settings | `Store`, `Asian` (songs to leave out) | `Store` in `Api`, `Asian` |
| Playing across devices | `Connect` | `Connect` |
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

## Use it on iPhone, iPad and Mac

iOS 17 or macOS 14 and newer. Add this folder as a local Swift package and `import KikuEngine`. When the app starts, set `Engine.servers`, `Engine.changed`,
`Engine.missed` and `Engine.shows`, then call `Net.shared.start()` and `Connect.shared.start()`. Playing in the background needs the `audio` background mode.

## Keep these as they are

Installed apps find their sign-in, settings, queue and downloads by them:

- the Android package `com.personal.kiku` and the preferences file `kiku`
- the setting names, file names, and the Keychain item `kiku`
- the client name `Kiku` and the `kiku:` messages, by which devices recognise each other

An app can put a list of explicit song ids in `explicit.txt`, in its assets (Android) or its bundle (Apple). It isn't part of the engine.

## Test

```bash
cd android && ./gradlew testDebugUnitTest
```

```bash
sh ios/Tests/run.sh && swift build
```

<sub>A personal project, not connected to Jellyfin.</sub>
