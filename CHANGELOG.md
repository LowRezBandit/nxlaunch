# Changelog

All notable changes to **nxLaunch** live here.

Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.9.0] - 2027-01-01

### Added

- **Console Welcome Screen:** Rebuilt the Profile `Welcome` screen so it looks less sloppy and more like a console.
- **Japanese eShop Metadata Support:** Added Japanese region metadata scraping. Descriptions, genres, and publishers come back entirely in Japanese, so grab a dictionary, a used Minna no Nihongo I & II, or equivalent and enjoy.
- **Cross-Region Age Rating Bucketing:** Mapped CERO, PEGI, USK, and numeric regional ratings into the existing ESRB `ProfileAgeLimit` buckets (`0`, `10`, `13`, `17`, `18`). Parental limits now work on non-US games while keeping the local rating label on screen. No Hentai games for the little ones anymore.

### Changed

- **Updated Soundscape:** Swapped navigation and profile UI cues for human-made sounds, via an AI-made synth app.
- **Welcome-to-Home Transition & Scanning:** Sped up background scanning and the jump from the welcome screen into **Home** so it stops lagging.
- **Fireworks Screensaver Polish:** Added puffs of smoke to the **Fireworks** renderer. Near indistinguishable from reality now.
- **Metadata Parser Consolidation:** Merged US/GB Next.js and JP eShop HTML parsing into `NintendoStoreParser.swift`, trimming `GameMetadata.swift` down to the data model and TitleDB mapping.

### Fixed

- **All Games Trackpad Page Dots:** Vertical page indicator dots now follow mouse and trackpad scrolling instead of sitting there doing nothing.

## [1.8.7] - 2026-12-24

### Fixed

- **Quick-Return & Game Close Reliability:** Stopped `GameLauncher` from bouncing focus back into two-stage games (`nxnative` wrapper + `dmhost`) or timing out with _"Could not close …"_ on exit. Pause/unpause now targets `dmhost`, and quitting closes all matching game processes.
- **Game Options Modal Width:** Locked the **Game Options** card to its scaled `820pt` width (clamped on narrow windows) and synced the footer note's `preferredMaxLayoutWidth` so long helper text wraps instead of stretching the modal.

## [1.8.6] - 2026-12-24

### Added

- **Dedicated Save Data Settings Tab:** Reorganised **Settings** into **Library**, **Save Data**, **Display & Audio**, **Appearance**, and **Controls**. Back up and restore across profiles and games, open backup folders in Finder, and get toast feedback without leaving the tab.
- **Game Options Reset All:** Added **Reset All** in **Game Options**, plus live save status checks for the active profile.

### Changed

- **Merged Toast Notification & Player Profile:** Combined the player profile pill with controller, library scan, and error toasts into one top-left queue. Multiple alerts no longer pile on top of each other or vanish. It's sweet.
- **Direct Game Launching & Refocusing:** Updated `GameLauncher` to launch game bundles directly and prefer `dmhost` when refocusing an active game.
- **Fireworks Screensaver Polish:** Tightened shell timing and spark animations in **Fireworks**.
- **Local Signing Target:** Parameterised `CODESIGN_IDENTITY` in the `Makefile` (with `install-local`) and pinned CI/CD workflows to ad-hoc signing (`-`).

### Fixed

- **Save Backup Progress Bar Scaling:** Fixed the save backup progress bar ignoring 4K scaling.
- **Nested Modal Scrims:** Suspended parent modals when opening **Save Data** from **Settings**, **Game Options**, or **Profiles** so dark scrims stop stacking.
- **Game Options Scrolling:** Matched overlay scroller setup in **Game Options** so scrollbars stay hidden.

## [1.8.5] - 2026-12-23

### Added

- **Per-Player & Global Game Backups & Restore:** Back up and restore saves to a local folder or network volume. Run it per player, per game from **Game Options**, or globally from **Settings > Library > Saves**. Keeps 5 rolling backups per save per player using `nxnative`'s naming structure, so manual Finder restores stay painless. Lays the groundwork for `nxnative` Cloud Save later.
- **Native 4K UI Scaling:** Added a shared `UIScale` system (`1.0×` at 1080p, `1.33×` at 1440p, `2.0×` at native 4K `3840×2160`) across the Home shelf, All Games grid, Hero Details, status bar, footer, scroll dots, player avatar ring, sort icons, empty state, screenshot lightbox, launch overlay, profile startup screen, screensaver HUD, spotlight icon, onboarding, and all modals.

### Changed

- **Home Shelf Scrolling Offloaded to GPU:** Moved Home scrolling to `CABasicAnimation`. No more CPU spikes when flicking across the shelf.
- **Cached Footer Hints:** Stopped rebuilding footer hints on every selection change when the hints have not changed.
- **Mouse Cursor Display Suppression:** Hardened `CursorActivity` suppression so the cursor stays hidden more reliably when you are on a controller.
- **Unified Shell & Overlay Components:** Built shared Modal components across all 9 modals and stripped the hand-rolled garbage out of the UI.
- **Smooth In-Place Transitions on Modals:** Inner modal transitions look not-shit now.
- **GPU Screensaver Animations:** Moved Pixel Dust, Starfield, Fireworks, Constellation, and Icon Bounce onto GPU `CAAnimationGroup`s to kill CPU stutters.
- **Consistent TV Modal Scrolling:** Hid macOS overlay scrollbars on Folder Picker, Save Data, Settings, and Description modals to match Game Options, Home, and All Games.

### Fixed

- **Consistent Pointing-Hand Hover Cursors:** Added pointing-hand cursors and hover feedback on game cards, All Games tiles and labels, modal rows, toggles, background swatches, stepper chevrons, shortcut chips, and Skip. Refreshed the cursor when waking from keyboard/controller suppression, and lifted `HeroDetailsView` above the scroll view so Play, Options, Read More, and screenshot tiles pick up mouse hover.
- **4K Screensaver & Card Polish:** Scaled Mosaic Wall tile density, 3D perspective (`m34` and z-offset), Fireworks bursts and physics, and `ProfileStartupView`/`SpotlightTransitionAnimator` perspectives. Fixed All Games scroll padding/mask so scrolled-off shadows clip cleanly, and matched its selection ring stroke width with Home game icons.
- **Screenshot Lightbox 4K Fill:** Let 16:9 screenshots scale up to fill the 4K lightbox inside scaled margins without resizing the window.
- **Pixel Dust Renderer Bug:** Fixed a bug in the Pixel Dust renderer.

## [1.8.1] - 2026-12-22

### Added

- **5-Step First-Launch Onboarding:** Rebuilt onboarding into five steps (**Welcome → Library → Profile → Experience → Complete**). Adds a roadmap intro, labelled game icon preview when games are found, a large-avatar **Profile** step with **Customize Profile**, an **Experience** step reusing Settings rows (Full-Screen Mode, Background Theme, Online Artwork & Details, Hero Backdrop, UI Sounds, Haptic Feedback), and a final **Complete & Summary** checklist.

### Changed

- **Faster Onboarding Scanning:** Cut redundant first-launch library scans, removed the fake completion delay, and dropped the _"No new games"_ toast when clicking **Start Playing**.
- **Onboarding & Settings Visual Parity:** Matched onboarding scrims, card shadows, row heights, typography, focus fills, and sound cues with **Settings** and **Profiles**.
- **Faster Home Shelf Scrolling:** Added rounded-rect `shadowPath` geometry to game cards, stopped re-parenting views on selection, cached resolved backdrop `CGImage` textures, limited `allowsGroupOpacity` to fade transitions, and lowered the trackpad scroll step threshold from `48pt` to `30pt`.

### Fixed

- **Folder Picker Shortcut Navigation:** Made the **Home**, **User Apps**, **Applications**, and **Drives** quick-jump pills reachable by controller and keyboard (**Up** from the top row, **Left/Right** to switch, **A/Return** to jump, **Down** to return).

## [1.8.0] - 2026-12-22

### Added

- **Player Profiles:** Added up to 4 local player profiles with avatars, curated names full of whimsy, accent colours, an optional _"Who's playing?"_ welcome screen, and `nxnative` save-slot syncing. **NOTE:** The packaged avatar `.png` files blow out the `.app` size, soz.
- **Profile Age Restrictions:** Added per-profile age rating limits that filter the library and screensavers and block restricted games from launching.
- **Per-Profile Appearance:** Added per-profile overrides for background theme, hero backdrop artwork, and screensaver style.
- **Fireworks Screensaver:** Added **Fireworks** as the tenth idle screensaver, with rhythmic pacing, game icon colour syncing, and the ability to hypnotise the whole family.

### Changed

- **Screensaver Polish Across All Styles:** Made almost all screensavers 5%–200% better. Faster, prettier, pick whatever superlative you like.
- **Avatar Toasts & Menu Tabs:** Scaled toast notifications with screen resolution because they were too small. Added player avatars to profile toasts and unified tab styling (`TabButtonView`) across **Settings** and **Profiles**, because they looked like arse.
- **Screensaver Renderer Architecture:** Split screensavers into separate renderer components (`Sources/Views/Screensaver/Renderers/`). Made `/Screensaver` less like a dump.

### Fixed

- **Menu Corner Borders & Profile Heading Clipping:** Switched focus and border strokes to circular corners to kill squircle edge `arse-ifacts`, and fixed slight bottom clipping on headings in **Profile** menus.
- **Fullscreen Hint Label:** Changed the **Fullscreen** confirm hint from **Cycle** to **Toggle**, because it didn't make sense.

## [1.7.1] - 2026-12-19

### Changed

- **Simpler Home <> All Games Switching:** Dropped the 5×4 grid in **All Games** so **Select** (`G`) jumps straight back to the Home shelf.
- **Quitting an Active Game:** After using Quick-Return to head back to Home, press **X** (`O`) to quit the active game with a confirmation. Other games' Options menus stay unlocked, so you can tweak settings or launch a new title and confirm quitting the current one.
- **Slot 0 Return for New Games:** Quitting or Quick-Returning from a previously unplayed game refreshes the Home shelf and puts you back on slot 0 with that new game front and centre.
- **Better Colour Extraction from Game Icons:** Now extracts primary, secondary, and tertiary colours alongside the accent colour, instead of one average blob and an accent. Applied to `Kaleidoscope` for easier viewing.

### Fixed

- **Active Game Audio Buffer Burst on Quit:** Quitting a game from the Home shelf could trigger a brief burst of audio when `SIGSTOP` fired. Temporarily mutes the main output device during teardown so your ears stay intact.
- **Duplicate Key Bug Dropping Games from Sorted All Games:** Slop code in `LauncherCardSync` occasionally duplicated game key IDs while sorting **All Games**, booting a title out of the grid and leaving an empty slot. Deslopped the code; fixed now.

## [1.7.0] - 2026-12-16

### Added

- **12-Item Home Shelf & All Games View:** Capped the Home shelf at your 12 most recently played games (active game first), plus a 13th **All Games** tile that opens the full library.

### Changed

- **Simpler Grid & Shelf Modes:** Dropped the 4-card Shelf layout in favour of the 6-card-wide Home shelf and **Grid M** (`4×3`) / **Grid S** (`5×4`) in **All Games**. Pressing **Select** (`G`) on Home opens **All Games**; pressing it inside **All Games** flips grid size.
- **Settings Labels:** Renamed Settings toggles to **Online Game Info**, **Rescan Library**, and **Backdrop Artwork**.

## [1.6.0] - 2026-12-16

### Added

- **In-Game Switcher & Quick-Return:** Jump back to **nxLaunch** mid-game with **`Start + Select`** or **`Home`**. Adds an active game bar (**Resume** / **Quit**), **PLAYING / PAUSED** card badges, and Hero **Resume** / **Quit** buttons.
- **Pause Game in Background:** Suspends the running game (`SIGSTOP` / `SIGCONT`) when you jump back to **nxLaunch**. Toggle it under **Controllers → In-Game Switcher** (turns off automatically when **Quick-Return Button** is **Off**).
- **Low-Latency Audio Engine:** Swapped per-play `NSSound` decoding for pre-loaded `AVAudioPlayer` instances so UI sounds fire immediately across launches and exits. Also hides CoreAudio aggregate devices from **Output Device**.

### Changed

- **Settings Relayout:** Added an **In-Game Switcher** section (**Quick-Return Button**, **Pause Game in Background**) to the **Controllers** tab.
- **TV-Scaled Overlays & Pulsing Status Dot:** Scaled toasts, the active game bar, and **PLAYING / PAUSED** pills across 720p, 1080p, 1440p, and 4K, with a pulsing green dot while a game is running.
- **Soundscape Polish:** Tuned modal, navigation, launch/exit, and mid-game return/resume cues, and stopped duplicate controller-connect sounds on startup.

### Fixed

- **Display Mode Transitions:** Faded the screen across resolution and refresh-rate switches and held the initial UI reveal until startup display settings apply. No more desktop flashes or mid-game layout jumps.
- **Top-Edge Clipping, Cmd+Q & Animations:** Stopped the active game bar clipping above the top edge on 1440p HiDPI, fixed **Cmd+Q** leaving a paused game running, fixed toast dismissal snap-back, and smoothed bar dismissal on quit.

## [1.5.2] - 2026-12-15

### Changed

- **Header & Footer Layout:** Moved the controller/keyboard status strip to the bottom-left, turned **Settings** into a controller-focusable gear icon next to the clock, and swapped footer **Sort** / **View** text hints for compact icon buttons with sort arrows.
- **Hero Scrollwheel Navigation:** Mouse wheel and trackpad scrolling over the Hero shelf now steps left and right, keeping the backdrop, game details, and screenshots in sync.
- **Hints & Haptics Consistency:** Aligned **Settings** and **Game Options** hints, and added hover and click feedback across clickable UI elements.
- **Description & Screenshot Gallery Controls:** Gave close and prev/next gallery buttons hover highlights, pointer cursors, and click feedback.

### Fixed

- **Screensaver Icon Transitions:** Fixed black and white flashes during transitions.
- **Hidden Cursor & Background Hovering:** Stopped the cursor triggering hover states or text selection behind open **Settings** or **Game Options** modals.
- **Combined Video & Sound Apply:** Fixed **Apply** in **Video & Sound** only applying the highlighted row when both display mode and audio output changed.

## [1.5.1] - 2026-12-14

### Fixed

- **Controller Detection on Launch:** Fixed a startup race where the initial library scan overwrote connected controller status with a pre-scan keyboard snapshot, leaving button glyphs and the status icon stuck on keyboard.
- **Launch Overlay Controller Gating:** Blocked secondary controller buttons (`Menu`, `Options`, `Rescan`, `Sort`, `View`, and `Page`) during the launch overlay. Only `Back` (`B`) / `Esc` cancel stays active.

## [1.5.0] - 2026-12-14

### Added

- **Video & Sound Settings Tab:** Split **Settings** into **General** and **Video & Sound** tabs. Switch with LB/RB (or LT/RT), Tab, `[` / `]`, or a click.
- **TV Display Settings:** Change resolution (e.g. `1920×1080 (HiDPI)`), refresh rate, and HDR from your controller. Left/Right picks a mode; (A) applies it.
- **Audio Output Switching:** Switch the active macOS audio output device straight from **Video & Sound** (`Output Device`).
- **Keep-or-Revert Countdown:** Every display, HDR, or audio change asks you to confirm and rolls back after 15 seconds. One bad pick will not leave you staring at a blank screen.
- **Desktop Display & Audio Restore:** Saves your original display and audio setup before the first change and restores it on quit (**Restore Desktop Settings on Quit**, on by default), on demand (**Revert to Desktop Settings**), or on next launch after a crash or force-quit.
- **Per-Display Settings Preserved:** Remembers settings per display and restores them on launch.
- **Kaleidoscope Screensaver:** Added **Kaleidoscope** as the ninth idle screensaver (included in **Random**).

## [1.4.0] - 2026-12-08

### Added

- **Idle Screensavers:** Added an automatic idle screensaver system with configurable timeouts.
- **Eight Screensaver Styles + Random:** Added **Constellation**, **Icon Bounce**, **Attract Mode** (eShop screenshots), **Pixel Dust**, **Starfield**, **Mosaic Wall**, **Color Aura**, **Waves**, and **Random**, sharing a **Clock / Title / Publisher · Year / Play** HUD.

### Changed

- **Hero Play Row:** Moved _Last Played_ and _Time Played_ chips inline with **Play** and adjusted the button width.

### Fixed

- **Notch-Safe Toast Positioning:** Moved top-centre toasts (controller, library scan, and error alerts) inside the top safe area so the MacBook notch stops eating them in fullscreen.
- **Hero Backdrop Render Order:** Fixed backdrop layering on launch.
- **Screensaver Launch Cancel:** Restored the selected card's zoomed/lifted state when cancelling a game launch started from a screensaver.

## [1.3.0] - 2026-12-07

### Added

- **Multi-Controller Status UI:** Shows all connected controllers in the header bar with player numbers, battery percentage, charging state, and low-battery warnings (`<= 20%`).
- **Controller Player LEDs:** Syncs player indices and sets LEDs and lightbars over USB and Bluetooth for Nintendo Switch / Switch 2 (Pro Controller, Joy-Con, and combined Joy-Con pairs), DualSense, and DualShock 4.
- **Cancellable Game Launch Overlay:** Added a 1.5-second cancel window (`Esc`, `B`, or click) with in-flight launch cancellation.

### Changed

- **Launch Animations & Hero Artwork:** Tuned launch overlay animations and added cached hero artwork when switching games.

### Fixed

- **UI Clock Sync:** Fixed the header clock freezing and failing to resync after quitting a game.
- **Launch Cancel Hint Alignment:** Fixed the cancel hint drifting left on later launches after aborting or quitting a game.
- **Game Options Scrolling:** Fixed **Game Options** failing to scroll the expanded **Advanced** section into view.

## [1.2.0] - 2026-12-03

### Added

- **Hero Layout & Backdrop:** Added the Hero layout with full-screen artwork backdrops, plus a toggle to turn them off.
- **Game Details & Screenshot Gallery:** Added automatic online lookup for descriptions, genres, release dates, publishers, and screenshots, with a details modal and gallery.
- **Play Time & Last Played:** Tracks total play time and last-played date for each game.

### Changed

- **Sound Effects & App Icon:** Switched to a quieter minimal UI sound set and refreshed the app icon.

## [1.1.0] - 2026-12-03

### Added

- **Per-Game Options:** Added controller-, keyboard-, and mouse-navigable `GameOptionsView` modal and `GameSettings` model for per-game launch config (`launcher.json` and `env.txt` overrides), plus unit tests in `Tests/GameSettingsTests.swift`.
- **GitHub Automation:** Added CI (`.github/workflows/ci.yml`) and tag-triggered release (`.github/workflows/release.yml`) workflows.
- **Code Hygiene:** Added shared `.swiftformat` and `.swiftlint.yml` configs.

### Changed

- **Repository Alignment:** Standardised layout onto `Sources/{App,Models,Services,Views}/`, `Tests/`, `Resources/`, and `docs/`, building `dist/nxLaunch.app` via `Makefile`.
- **Settings & Documentation:** Tidied the Settings menu layout and updated `README.md` and settings screenshots.
