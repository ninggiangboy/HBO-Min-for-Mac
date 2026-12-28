# HBO Min

A native macOS client for HBO Max: browse the library and watch in a SwiftUI app instead of a browser tab. You need your own HBO Max subscription.

![Home screen with a featured film and a shelf of picks](docs/images/home.jpg)

| Series and episodes | Search |
|---|---|
| ![Series page with a season picker and episodes](docs/images/series.jpg) | ![Search results for "dragon"](docs/images/search.jpg) |

There is no screenshot of the player, because DRM makes captured video come out black.

## Features

- **Native playback** through AVPlayer and FairPlay, falling back to the web player when a stream cannot be played.
- **Skip buttons** for intros and recaps, and a countdown to the next episode.
- **Audio and subtitles** remember your last choice; subtitle size and playback speed are adjustable.
- **Picture in Picture**, media keys and Control Center.
- **Browsing** by section and genre, search, seasons and episodes, and editing My List.
- **Full keyboard control**, in the library and in the player.
- **English and Vietnamese** interface, chosen in the HBO Min menu → Language.

## Install

Requires macOS 27 or later on Apple silicon.

1. Download the zip from the [latest release](https://github.com/ninggiangboy/hbo-min/releases/latest), or use the GitHub CLI:

   ```sh
   gh release download -R ninggiangboy/hbo-min -p '*.zip'
   ```

2. Unzip it and move `HBO Min.app` to `/Applications`.
3. The app is not notarized by Apple, so macOS blocks a downloaded copy the first time. Clear the download flag once:

   ```sh
   xattr -dr com.apple.quarantine "/Applications/HBO Min.app"
   ```

4. Open the app, choose **Sign In**, and sign in on the HBO Max page.

Watch progress is **not** saved to your account by default. Turn it on with Playback → Save Watch Progress to Account.

## Keyboard

| In the player | |
|---|---|
| Space | Play or pause |
| ← / → | Back or forward 10 seconds |
| Return | Skip the intro or recap, or play the next episode, when offered |
| F | Full screen |
| Esc | Leave full screen, then the player |

| Anywhere | |
|---|---|
| ⌘F | Search |
| ⇧⌘H / ⇧⌘L | Home / My List |
| ⌘[ | Back |
| ⌘R | Reload |
| ⌘↩ | Play or pause |
| ⌥⌘← / ⌥⌘→ | Back or forward 10 seconds |
| ⌥⌘P | Picture in Picture |
| ⌥⌘T | Keep on top |

In the library, use the arrow keys to move, Return to open and Esc to go back.

## Build

Requires Xcode with Swift 6.4 or later.

```sh
swift test                              # no network needed
scripts/build-app.sh --run              # build and open
scripts/build-app.sh --install          # build and copy to /Applications
scripts/build-app.sh --zip <folder>     # build and pack a zip for a release
```

See [docs/architecture.md](docs/architecture.md) for how the code is organised and where to make a change.

## Privacy

API calls that need your account run inside the signed-in web page, so your session token never leaves it. Logs stay on your Mac in `~/Library/Application Support/HBO Min` and leave out paths, queries and tokens.

## Disclaimer

This is a personal project, not affiliated with or endorsed by HBO or Warner Bros. Discovery. HBO Max names, logos and artwork belong to their owners.
