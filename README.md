# HBO Min

A native macOS client for HBO Max: browse the library and watch in a SwiftUI app instead of a browser tab. You need your own HBO Max subscription.

[See what it does](https://hbo-min.ninggiangboy.com/), or [download the latest version](https://github.com/ninggiangboy/HBO-Min-for-Mac/releases/latest).

![Home screen with a featured film and a shelf of picks](docs/images/home.jpg)

| Series and episodes | Search |
|---|---|
| ![Series page with a season picker and episodes](docs/images/series.jpg) | ![Search results for "dragon"](docs/images/search.jpg) |

There is no screenshot of the player, because DRM makes captured video come out black.

## Features

- **Native playback** through AVPlayer and FairPlay, falling back to the web player when a stream cannot be played.
- **Episode list in the player**: switch to another episode or season without leaving the film, or go straight to the page of the film or series.
- **Small player**: leaving the film shrinks it into a floating bar that keeps playing while you browse. Click its picture to open it again, or ✕ to stop.
- **Skip buttons** for intros and recaps, and a countdown to the next episode.
- **Audio and subtitles** remember your last choice; subtitle size and playback speed are adjustable.
- **Your own subtitles** from an `.srt` or `.vtt` file, for titles that lack your language, with a delay control to line them up.
- **Two subtitles at once**: those from your file above the title's own, for learning a language.
- **Carries on where you stopped**, kept on your Mac and on your account.
- **Picture in Picture**, media keys and Control Center.
- **Browsing** by section, search, seasons and episodes, and editing My List.
- **Every genre**, in the sidebar and on the Categories page. Show only films or only series, and sort by title, newest release or recently added. Movies, Series and HBO can be narrowed to one genre.
- **Full keyboard control**, in the library and in the player.
- **TV mode** for a Mac connected to a TV: a full-screen interface to use from the sofa, with the arrow keys or a game controller.
- **Settings** (⌘,) for language, light or dark look, playing the next episode, skipping intros and recaps by themselves, how far a skip goes, speed and subtitles.
- **English and Vietnamese** interface, chosen in Settings → General.

## Install

Requires macOS 27 or later on Apple silicon.

1. Download the `.dmg` from the [latest release](https://github.com/ninggiangboy/HBO-Min-for-Mac/releases/latest) and open it.
2. Drag **HBO Min** onto the **Applications** folder.
3. Open HBO Min from Applications. The app is not notarized by Apple, so macOS blocks it the first time: close the message, go to **System Settings → Privacy & Security**, and choose **Open Anyway** next to HBO Min. This is needed only once per download.
4. Choose **Sign In**, and sign in on the HBO Max page.

<img src="docs/images/install.png" width="500" alt="The disk image window, with HBO Min on the left and the Applications folder on the right">

If you prefer the terminal, this does the same as step 3:

```sh
xattr -dr com.apple.quarantine "/Applications/HBO Min.app"
```

Where you stopped is saved to your account, so other devices and the Continue Watching row know about it. To keep it on this Mac only, turn off Settings → Playback → Save Watch Progress to Account.

### Update

The app does not update itself. Quit HBO Min, install the new `.dmg` the same way, and choose **Replace** when asked. You stay signed in and keep your settings.

### Uninstall

Quit HBO Min and move it from Applications to the Trash. To also remove your sign-in, settings and logs:

```sh
cd ~/Library && rm -rf "Application Support/HBO Min" {WebKit,Caches,HTTPStorages}/local.hbomin.client \
  HTTPStorages/local.hbomin.client.binarycookies
defaults delete local.hbomin.client
```

## Add subtitles from a file

While a title plays, open **Audio and Subtitles** in the control bar and choose **Import Subtitles…**. If the lines appear too early or too late, change **Delay** in the same list.

To see them together with the title's own subtitles, turn on **Show with Title's Subtitles** and choose a language in the same list.

The app remembers the file and the delay for each film or episode; importing another file replaces it. Imported subtitles are not shown in Picture in Picture or in the web player.

## Keyboard

| In the player | |
|---|---|
| Space | Play or pause |
| ← / → | Back or forward 10 seconds, or as set in Settings |
| ↑ / ↓ | Volume |
| M | Mute |
| C | Turn subtitles off, or back on |
| N | Next episode |
| Return | Skip the intro or recap, or play the next episode, when offered |
| E | Show or hide the episodes: ↑ / ↓ choose one, ← / → change season, Return plays it |
| I | Details of the film or series |
| F | Full screen |
| Esc | Close an open list, then leave full screen, then shrink the film into the small player |

| Anywhere | |
|---|---|
| ⌘, | Settings |
| ⌘F | Search |
| ⇧⌘H / ⇧⌘L | Home / My List |
| ⌘[ | Back, or shrink the film |
| ⇧⌘M | Shrink or open the player |
| ⌘. | Stop |
| ⌘R | Reload |
| ⌘↩ | Play or pause |
| ⇧⌘N | Next episode |
| ⌥⌘← / ⌥⌘→ | Back or forward 10 seconds, or as set in Settings |
| ⌥⌘↑ / ⌥⌘↓ | Volume |
| ⌥⌘P | Picture in Picture |
| ⌥⌘T | Keep on top |

In the library, use the arrow keys to move, Return to open and Esc to go back. On a season, filter or sort menu, ← / → change the choice.

## TV mode

Choose **View → TV Mode** (⇧⌘T). It fills the screen, and the app opens in it again until you leave it, with the last entry of its menu or the same shortcut. Everything in it can be reached with four arrows and two buttons:

| | Keyboard | Game controller |
|---|---|---|
| Move | Arrow keys | Direction pad or left stick |
| Choose | Return | A |
| Back | Esc | B |
| Open the menu | ← at the start of a row | The same, or Menu |
| Play or pause | Space | X |
| In a film: back or forward | ← / → | ← / →, or L1 / R1 |
| In a film: controls, audio, subtitles, episodes, speed | ↑ or ↓ | ↑ or ↓ |
| In a film: skip the intro, or play the next episode, when offered | Return | A |
| Volume | The Mac's volume keys | L2 / R2 |

The buttons are named as on an Xbox controller. Others that macOS supports should work too, and the hints on the screen show their own signs. To search, choose letters on the screen or type on the keyboard. **Settings → Interface Size** in its menu makes everything larger.

Signing in, switching profile and importing subtitles are done outside TV mode.

TV mode has not been tried with a real controller or on a TV yet. If the film stays black on the TV, the connection may not support protected video.

## Build

Requires Xcode with Swift 6.4 or later.

```sh
swift test                              # no network needed
scripts/build-app.sh --run              # build and open
scripts/build-app.sh --install          # build and copy to /Applications
scripts/build-app.sh --dmg <folder>     # build and pack a disk image for a release
```

See [docs/architecture.md](docs/architecture.md) for how the code is organised and where to make a change.

## Privacy

API calls that need your account run inside the signed-in web page, so your session token never leaves it. Logs stay on your Mac in `~/Library/Application Support/HBO Min` and leave out paths, queries and tokens. The same folder holds `history.json`, which lists where you stopped by the service's IDs, without titles.

## Disclaimer

This is a personal project, not affiliated with or endorsed by HBO or Warner Bros. Discovery. HBO Max names, logos and artwork belong to their owners.
