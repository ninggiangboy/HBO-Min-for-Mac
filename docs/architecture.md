# Architecture

The macOS app is two targets in one Swift package:

- **`HBOMinCore`**: pure logic, with no import of WebKit, AVKit or SwiftUI. Every rule that a test can check lives here.
- **`HBOMin`**: the part that touches the system: web view, player, interface.

## Parts

| Folder | Responsibility |
|---|---|
| `HBOMinCore/API` | Everything that talks to the service. `ServiceTransport` is the boundary; `PageScripts+Bridge` is the part that runs inside the page |
| `HBOMinCore/API/Catalog` | `CatalogClient` (reads the catalog, edits My List), addresses (`CatalogPath`), turning JSON into models |
| `HBOMinCore/API/Playback` | `PlaybackClient` requests a stream, `LicenceClient` fetches the FairPlay key, `ProgressClient` sends watch progress, `WatchHistory` keeps it on this Mac |
| `HBOMinCore/Site` | Controls the website: scripts for the web player |
| `HBOMinCore/Subtitles` | Subtitles from a file: reading .srt and .vtt (`SubtitleFile`), what to show when, and keeping them per title (`SubtitleStore`) |
| `HBOMinCore/Interface` | Layout rules that do not depend on the UI: featured titles, prompts during playback, keyboard movement, what a game controller asks for, sorting, subtitle position, which audio or subtitle track to choose (`TrackChoice`) |
| `HBOMin/App` | Entry point, menus, the Settings window, and `AppModel`, which connects the parts |
| `HBOMin/Site` | The signed-in web view and `PageTransport`, the real implementation of `ServiceTransport` |
| `HBOMin/Playback` | `PlaybackController` decides what to play; `NativePlayer` plays one stream, `EpisodeBrowser` holds the episodes to switch to, `SystemControls` handles media keys and Control Center, `PictureInPicture` handles the floating window |
| `HBOMin/Player`, `HBOMin/Library` | The watching interface and the browsing interface |
| `HBOMin/TV` | The interface of TV mode, with models of its own over the same `AppModel` |
| `HBOMin/Support` | Setting keys and their defaults (`Preference`), logs, accent color, light or dark look (`Appearance`), interface language (`AppLanguage`) |
| `Resources/AppIcon.icon` | Icon Composer icon, compiled by `actool` during packaging |
| `Resources/*.lproj` | Interface translations, copied into the app by `scripts/build-app.sh` |
| `site` | The landing page: plain HTML, CSS and JavaScript with no build step. `cf deploy site` publishes it to Cloudflare at hbo-min.ninggiangboy.com, with the settings in `cloudflare.config.ts`. Pushing does not |
| `scripts` | `build-app.sh` builds and signs the app, `make-dmg.sh` packs it into a disk image, `draw-dmg-background.swift` draws the picture behind the icons in its window |

## Rules

1. **Every API call that needs a sign-in goes through `ServiceTransport`.** The call runs inside the signed-in page, so the token never leaves the page. The exceptions are the FairPlay certificate and key (`LicenceClient`), video streams and images: they do not use the signed-in session, so they are loaded directly from the addresses the service returns.
2. **`Site` and `Playback` do not know about each other.** Anything that needs both (going back, reloading, switching to the web player) lives in `AppModel`.
3. **Views in `Library` take `AppModel` from the environment. Views in `Player` receive a `PlaybackController` and closures for what reaches beyond it (`close`, `expand`, `showDetails`)**, so they do not depend on the library.
4. **The bridge can only write to the addresses in `writes` and `listed`** in `PageScripts+Bridge.swift`. The My List server comes from the routing table that the page itself loads on opening; without that table, nothing is sent.
5. **Log only through `AppLog`**, and never log paths, queries or tokens.
6. **Do not change the strings in `Preference`**: changing them loses saved settings.
7. **Interface text is written in English in the code; translations live in `Resources/vi.lproj/Localizable.strings`.** Outside views, use `String(localized:)`. Untranslated strings appear in English. Numbers that should not have grouping separators (season, episode, error code) are converted to `String` before interpolation.

## The small player

Leaving the film does not end it: `PlaybackController.isMinimized` moves it from `PlayerScreen` to `MiniPlayer`, over the library.
There is one `FilmView`, owned by `PictureInPicture`, and the two take turns holding it, so neither the stream nor Picture in Picture restarts.
`LibraryView` draws `MiniPlayer` outside its navigation, because opening a page takes the previous one out of the window.
Choosing another title opens it over the window; the next episode stays where the last one was. There is no countdown in the bar, so the next episode starts at the very end.
Opening the site goes through `AppModel.openSite`, which stops the film first: the site may play too, or change the profile.

## TV mode

`AppModel.tv` holds a `TVModel` while TV mode is on, and `RootView` then shows `TVRootView` and `TVPlayerView` in place of `LibraryView` and `PlayerScreen`. The section, the opened pages and the film stay in `AppModel` and `PlaybackController`, so switching keeps them.
There is no small player there: leaving the film ends it (`AppModel.minimizePlayer`).

- **Input.** `TVInput` turns keys and controllers into a `RemoteCommand`, and `TVModel.handle` passes it to the film, the menu, the settings or the page, whichever is in front. Views never take keys, and SwiftUI's own focus is not used. A controller only reports changes, so `PadReader` repeats what is held.
- **What is chosen.** `FocusPlace` keeps it by the name of the line, so a row that loads or empties elsewhere does not move the viewer. Each line remembers its place; the lines of a grid share one.
- **Pages.** `TVPage` lists the lines of a page and does what choosing one means. `TVModel.page` keeps a `TVPage` for each opened page, so going back finds the same place.
- **Movement.** Rows and cards have fixed sizes (`TVSize`), and the views place them by calculation, drawing only those near the screen. `ScrollViewReader` ignores a scroll asked for while the last one is still moving, which happens whenever a button is held down.
- **Size.** Everything is measured on a screen of 1920 by 1080 and multiplied by `tvUnit`.

`RailFeed` reads the cards of a row for both interfaces. Something new to browse needs a view in each.

## When a stream breaks

`PlaybackController` requests a new stream and resumes from the same position, up to three times (`PlaybackRecovery`), before switching to the web player.
A stream that never managed to play switches to the web player immediately. The FairPlay key lasts about 6 hours (measured on 2026-12-28); the app requests a renewal 5 minutes before it expires.

## Where a title carries on

`ProgressSync` always saves the place on this Mac (`WatchHistory`, in `history.json`), and also sends it to the account unless `Preference.syncProgress` is off (it is on by default, set in `Preference.registerDefaults`).
The service does not say when its place was saved, so `WatchHistory` remembers what the account has said or accepted for each title. An unknown place means the title was watched on another device since, and wins. Otherwise the one on this Mac does.
Places are kept by profile and edit. `applied(to:)` puts them on an item for showing or playing; hand `record` the item as the service described it. A series page still starts the episode the account names.

## Long rows

One answer holds only the start of a long row. `RailFeed` asks for the next (`CatalogClient.items`) when a card near the end comes into view, and reads the same number again after the library changes. Seasons are read whole.

## Lists of everything

Genre pages, Movies, Series and HBO are made of tabs, each with a list of all its titles. `Catalog` marks those lists (`Rail.isAlphabetical`) and notes the tab of each row; `PageContent` then keeps the rows of one tab. Pages without such a list, like My List or the page of a title, are shown whole.
The service sorts these lists by title only and ignores any other order (tried on 2026-12-29). For the others, `CatalogClient.everything` reads the whole list, 30 titles per answer at most, and `ShelfOrder` sorts it. Titles still to come are listed too, and go last.

## Subtitles from a file

`SubtitleOverlay` draws them over the picture, because AVPlayer only draws subtitles that are part of the stream. Picture in Picture shows the player's layer alone, so they do not appear there.
Their times count from the start of the programme, not of the stream, which may open with bumpers. They are saved by edit (`editID`), since each cut of a title has its own timing.
While they are shown, the stream's own track is off, and `TrackMemory` ignores that change so it does not carry over to other titles.
With `Preference.dualSubtitles` on, that track stays on instead. `SubtitleLift.pair` gives the line where the two meet: the player's text hangs down from it, and the file's stands on it.

## Where to make a change

| Change | Where |
|---|---|
| Add a way to sort lists | `Interface/ShelfOrder.swift`, and its name in `Library/RailFeed.swift` |
| Add or edit a sidebar item | `Library/LibrarySection.swift`, and add it to the list in `LibraryView` if it is not a genre |
| The service changes catalog addresses | `API/Catalog/CatalogPath.swift` |
| The service changes the catalog JSON format | `API/Catalog/ResourceGraph.swift` (single items), `API/Catalog/Catalog.swift` (whole pages) |
| The service rejects playback requests | `API/Playback/PlaybackRequest.swift` (version, device declaration) |
| Add a kind of API call | A client in `API/`; if it writes data, add the address to `writes` in `PageScripts+Bridge.swift` |
| Add a new skip button | `PlaybackMarker` in `PlaybackOffer.swift`, `PlayerPrompt.swift`, then `PlayerScreen.skip` |
| Add a button to the control bar | `Player/PlayerBar.swift` |
| Add a key in the player | `PlayerKey` in `Player/PlayerSurface.swift`, then `PlayerScreen.handle` |
| Add a key or button in TV mode | `Interface/RemoteCommand.swift` or `Interface/PadReader.swift`, then `TVModel.handle` |
| Add an entry to the menu of TV mode | `TVModel.MenuEntry` in `TV/TVModel.swift` |
| Add a control over the film in TV mode | `TVPlayer.Button` in `TV/TVPlayer.swift`, then its name in `TVPlayerView` |
| Add a setting to TV mode | `TVSettings.lines` |
| Change the list of episodes in the player | `Player/EpisodePanel.swift`; what it shows comes from `CatalogClient.episodes` |
| Add a menu command or keyboard shortcut | `App/AppMenus.swift` |
| Add or edit interface text | The English string where it is used, then its translation in `Resources/vi.lproj` |
| Add a language | A `Resources/<code>.lproj` folder, then add it to `AppLanguage` |
| Add a setting | A key in `Preference`, and its default in `registerDefaults` unless it starts off; then `@AppStorage` or `UserDefaults`, and a control in `App/SettingsView.swift` |

## Testing

`swift test` needs no network: clients use a fake transport, and page scripts run in a real web view with a fake `fetch`.
`scripts/build-app.sh --run` packages and opens the app; `--install` packages it and copies it to `/Applications` (quit the app first); `--dmg <folder>` packages it as a disk image (see below). During playback, screenshots come out black because of DRM, so this part has to be checked by eye;
the playback state is in `playback.log` (`~/Library/Application Support/HBO Min`).

## Releasing

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `scripts/build-app.sh`, then commit and push.
2. Run `scripts/build-app.sh --dmg <folder>`. Finder lays out the window, so this needs a logged-in Mac; the first run asks for permission to control Finder. Eject any open HBO Min disk first.
3. Open the disk image and check the window.
4. Publish it: `gh release create v<version> <folder>/HBO-Min-<version>-macos-arm64.dmg`, with the install steps from the README in the notes.

The app is signed ad hoc and not notarized, which is why the first launch needs **Open Anyway**. Removing that step takes a Developer ID certificate from the paid Apple Developer Program.
