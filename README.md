**🌐 Sprache / Language:** [English](README.md) · [Deutsch](README.de.md)

<p align="center">
  <img src="src/AppIcon.png" width="128" alt="Vicious SID Player Icon">
</p>

<h1 align="center">Vicious SID Player</h1>

<p align="center">
  <strong>Commodore 64 SID chiptune player: a single-file HTML5 version, native SwiftUI apps for macOS and iPhone, and desktop and command-line players for Linux and Windows.</strong>
</p>

<p align="center">
  <img src="src/Screenshot-dark-en.png" width="760" alt="Vicious SID Player for macOS in dark mode, showing the music library and three SID waveforms in the oscilloscope">
  <br><br>
  <img src="src/Screenshot-light-en.png" width="760" alt="Vicious SID Player for macOS in light mode, showing the music library and three SID waveforms in the oscilloscope">
</p>

Open your own Commodore 64 SID collection on any of these platforms.

1. **HTML5 (`vicious-sid-player.html`)** — a single HTML file that runs straight from the file system via double click, no web server required.
2. **Native macOS app (`Vicious SID Player.app`)** — SwiftUI desktop application with `AVAudioEngine` and a real-time oscilloscope.
3. **Native iOS app (`ios/`)** — SwiftUI iPhone app with background playback, lock-screen controls, and folder import. Build it from source with your own developer team. See [iOS app](#ios-app-iphone).
4. **Linux desktop app (`linux/`)** — Qt Widgets interface with the same Swift core, ALSA audio and MPRIS media controls; see [Linux](#linux-desktop-app-and-cli).
5. **Windows desktop app (`windows/`)** — Qt Widgets, the Swift core, WASAPI and Windows media controls. See [Windows](#windows-11-x64).

None of the variants ship any SID files. Tunes are loaded via drag & drop, file dialog, (macOS app) by double-clicking a `.sid` file in Finder, or (iOS app) by importing a folder.

The player uses German when German is the first preferred system language and English otherwise. Restart the app after changing languages. The HTML5 player uses the browser’s first preferred language when you reload the page.

---

[Release notes](RELEASE_NOTES.md)

## Download

- **Windows 11 x64** · [Setup 1.9.68](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.68/ViciousSIDPlayer-1.9.68-windows-x64.exe) · [SHA-256](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.68/ViciousSIDPlayer-1.9.68-windows-x64.exe.sha256)
- **macOS (Apple Silicon)** · [DMG 1.9.64](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.64/Vicious.SID.Player.dmg)
- **Linux desktop x86_64** · [tar.gz 1.9.68](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.68/vicious-sid-player-1.9.68-linux-x86_64.tar.gz)
- **Linux command line x86_64** · [.deb 1.9.69](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/cli-v1.9.69/vicious-sid_1.9.69_amd64.deb) · [SHA-256](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/cli-v1.9.69/vicious-sid_1.9.69_amd64.deb.sha256)
- **HTML5** · [Player 1.9.64](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.64/vicious-sid-player.html)

Windows Setup installs the player for your user account. Its certificate is self-signed, so Windows may warn about an unknown publisher. [Installation and updates](#windows-11-x64)

On macOS, open the notarized DMG and drag the app into Applications. The HTML file runs directly in a browser. You can also build it from source with `python3 build.py`.

SID files, the listening history and imported HVSC databases are read locally.
Desktop update checks contact GitHub. See [Windows updates](windows/README.md#signaturen-und-selbstupdate), [Linux updates](linux/README.md#github-updates), or [macOS update configuration](docs/sparkle-release.md).

---

## Features

- **Drag & drop**: Drop single `.sid` files or entire folders onto the player. Playback starts immediately.
- **Real-time oscilloscope**: Shows three voices of the selected SID chip (triangle, sawtooth, pulse, noise), with frequencies, gate status, ADSR envelopes and the chip model.
- **SID model selection (macOS and iPhone)**: Picker with `Auto`, `6581`, and `8580`. `Auto` follows the preference stored in the SID file; a fixed choice forces the respective chip model and applies live to the running song (many tunes only sound right on the chip they were originally written for).
- **PAL/NTSC clock selection**: Automatically follows the SID header, with explicit PAL and NTSC overrides in the native and HTML5 players. Unknown or dual-standard files use PAL in Auto mode. The selected clock also applies to seeking and WAV export; calculated song lengths are cached separately for each clock mode.
- **Quick Look preview (macOS app)**: Select a `.sid` file in Finder and press Space — the tune plays instantly, with title, composer, and copyright plus subtune switching for multi-song files. Setup: see [Quick Look preview](#quick-look-preview-for-sid-files-macos).
- **Playback options (macOS and iPhone)**: Repeat the current subtune, whole file or active listening sequence; add a fade out of up to 30 seconds; set a custom end time; or stop after a timer or the current subtune. Custom end times take priority over HVSC and calculated lengths and also apply to search, the position slider, Now Playing and WAV export. The sleep timer continues during pause and takes priority over repeat. Its active deadline is not restored on launch.
- **Real song lengths (macOS and iPhone)**: Reads the HVSC `Songlengths.md5` database (imported in iPhone settings; chosen or found automatically next to the collection on Mac) so the position slider and auto-advance use the actual tune length. Tunes without a database entry are analyzed in the background on first play (if they end in silence) and the result is cached.
- **Tune notes (macOS and iPhone)**: Reads the HVSC `STIL.txt` (imported in iPhone settings; chosen or found automatically next to the collection on Mac) and shows what does not fit into the SID file header — which original a tune covers, who wrote the melody, notes on individual subtunes. The database belongs to the HVSC project and is not bundled.
- **Listening lists and queue (macOS, iPhone, HTML5)**: The tabs **Music**, **Lists**, **Queue**, and **History** share the library area. Use **Selection** to play the entire library, current search results, favorites, or a folder as a deliberate sequence. Later search/filter changes do not alter that sequence. Save named lists, add individual subtunes (including several from the same file), mark favorite subtunes, queue **Play next**, and reorder entries. Named lists and selections stop at the end; the whole library continues in cycles. Shuffle visits each entry once per cycle and avoids an immediate repeat at the cycle boundary. Lists belong to their collection; switching the autoplay folder retains them for later use.
- **Folder view**: The sidebar shows your collection either as a flat track list or as an expandable folder tree. Toggle it in the playlist header. Search and the favorites filter show a flat list of matches.
- **Mini player**: ⌘⌥M shrinks the window to a slim bar with title, elapsed time and transport controls, for keeping it around while you work. The same shortcut brings the full window back at its previous size.
- **Remote control via URL scheme**: Drive the running app from scripts and shortcuts, with no network service:

```bash
open "vicioussid://playpause"
open "vicioussid://next"
open "vicioussid://seek?seconds=90"
open "vicioussid://subtune?index=1"
open "vicioussid://track?path=Hubbard_Rob/Commando.sid"
```

Track paths are relative to the autoplay folder. Absolute paths, `..` and anything that is not a `.sid` file are rejected — any web page can trigger a URL scheme, so playback control is all this offers.
- **2SID / 3SID stereo**: Native apps play supported multi-SID tunes in stereo. PSID v3/v4 retain per-chip 6581/8580 preferences; v5 uses one common model and supports all seven address layouts with up to three chips. HTML5 retains its existing mono output.
- **SID format compatibility**: PSID v1–v5 and limited machine-code RSID v2–v5 use Windows-1252 text. V5 supports longer metadata and embedded per-subtune lengths; native duration priority is personal end time → HVSC → SID file → computed cache → fallback. HTML5 uses an embedded positive length before its six-minute fallback. MUS, BASIC-start RSID, OPL and more than three chips receive specific errors. See [supported formats and limits](docs/sid-compatibility.md).
- **Session restore**: With shuffle off, the app resumes the last tune, subtune, and position on launch. On macOS and iPhone this also restores the listening sequence and pending **Als Nächstes** entries. The iPhone prepares the restored title without playing. With shuffle on, a fresh shuffled sequence starts and pending requests are retained. Selecting a library tune during iPhone playback starts the new tune immediately; selection while paused or stopped prepares it.
- **History, bookmarks and personal notes (macOS, iPhone and HTML5)**: A History tab beside Music, Lists and Queue records actual listening, with subtune and last position. Save named position bookmarks and notes for a whole file or one subtune. Visible history keeps up to 2,000 plays from 180 days; the separate heard status powers “Never heard” and survives automatic retention. Clearing history also clears heard status and keeps bookmarks and notes. Native search supports `heard:never`, `heard:yes` and `heard:unknown`. Position jumps support up to 20 minutes; later saved marks are retained with an explicit limit. Browser data stays in local browser storage; select music files again after reopening.
- **Collection transfer (macOS, iPhone and HTML5)**: Exchange favorites, ordered lists, favorite subtunes, bookmarks and notes as local JSON. History and heard status are optional and off by default. List conflicts show all paths and subtunes in order. Preview content matches and concrete conflicts before merging; confirm skipped favorite/list entries. Music, the active queue and playback position are preserved. On Mac, choose “Sammlungsdaten …”; on iPhone, “Persönliche Sammlungsdaten …”; in HTML5, “Import / export personal collection”. Native apps also exchange custom end times; HTML5 explicitly excludes them. Older browser FNV data stays local until selected music supplies verified MD5 identities. Safe browser writes require Web Locks support. See [format and merge rules](docs/personal-collection.md).
- **Collection audit (macOS, iPhone and HTML5)**: In personal collection data, choose **Prüfen / Check** to find damaged or unsupported files, identical contents and missing or moved references. Native apps also check loaded STIL and song-length data. Filter the report, browse 20 findings per page and save all findings as JSON. Only explicitly selected, unique MD5 matches can update favorites, lists, bookmarks, notes and history; ambiguous matches stay unresolved. Music and the active queue are preserved. Native checks retain a local inventory for later moves; references without a known checksum cannot be recovered safely. HTML5 checks only files selected in the current browser session and cannot prove that an unselected file was deleted. Files larger than 32 MiB receive an explicit size-limit finding. See [validation and limits](docs/validation-1.9.42.md).
- **Metadata search (macOS and iPhone)**: The library appears from its file index immediately; SID titles, authors, release information and chip models are added in the background. Search words include file names, folders and header metadata. Combine fields such as `author:"Rob Hubbard" chips:3 model:8580` or `min:1:00 max:3:00`; duration refers to subtune 1 and uses custom end times before known HVSC/SID-file/cache values. `duration:unknown`, `model:unknown` and `metadata:unknown` keep missing information explicit. Save, recall, rename and delete search views, including the favorites filter. Later filter changes leave the listening sequence unchanged.
- **Favorites**: A persistent star per track with a favorites-only filter.
- **Solo, voice/chip muting and filter bypass**: Control all nine voices in a 3SID tune separately on Mac, iPhone and HTML5. Multiple solos play together; voice and chip mutes take priority. Clearing solos keeps your mutes. Analysis choices last for the session, and emulation continues while muted.
- **Piano, registers and A/B loops**: Select Piano / Hz or Registers beside the scope, per SID chip. Register pitch is approximate; noise, combined waveforms and digi samples have explicit limits. Set A and B at least 0.25 seconds apart and enable the session loop. A seek outside the interval turns it off; changing the file or subtune clears the markers. The native sleep timer takes priority. On iPhone, start, end and repeat controls are under “Tools and details”. Tap a waveform to mute or unmute its voice; the subtle solo button overlays its right edge.
- **Audio export (macOS and iPhone)**: Preview selected tunes and subtunes from the current file, listening sequence or visible library; macOS also offers the selected saved list. Use resolved end times, a manual duration or the current A/B interval. Choose the full mix, current mute/solo mix or one SID voice, with an explicit filter setting. Each voice is rendered with the shared chip filter running; separate files are not guaranteed to add up bit for bit because of rounding and clipping. Choose uncompressed WAV, lossless FLAC (both 44.1 kHz / 16-bit), or AAC in M4A at 128, 192, or 256 kbit/s. M4A and FLAC include the SID title, author, information, and subtune number; FLAC needs at least 192 samples (about 4.36 ms). System codecs provide these formats without an external encoder. Batch export preserves existing files and keeps completed files when cancelled. macOS uses ⌘E and native save/folder panels; iPhone shares the finished files. Headless WAV rendering remains available from the command line (see [Headless / CLI](#headless--cli-for-scripts-and-ai-agents)).
- **Dark / light mode**: Follows the system setting automatically (default); a fixed light or dark appearance can be chosen in the settings (⌘,) or toggled with ⌘T.
- **Local browser listening data**: Named lists, favorite subtunes, queue order and position are saved in browser storage. After reloading, select the same SID files or folder again to restore access; music is never stored in the page. A moved file can be reconnected after explicitly approving a unique content match in the collection audit. Restoration prepares playback without starting it. Unreadable data stays untouched; unavailable or full storage is reported.
- **Playlist with duplicate detection**: Already loaded tunes are not added twice. The playlist can be cleared at any time.
- **Shuffle**: The setting persists across restarts. macOS starts a fresh shuffled sequence on launch; iPhone and HTML5 prepare playback without starting it.
- With the standard sidebar, the full player can be narrowed to 800 points; control groups wrap onto additional rows. To include buttons and menus in the Tab order, enable **Keyboard navigation** in macOS Keyboard settings. VoiceOver names the controls and their current states.

In HTML5, the collection tabs use Left/Right, Home and End; Tab enters the selected panel. Dialogs keep keyboard focus and return it when closed. Load buttons and sliders have accessible names; focus the metadata panel to read long text in full. On iPhone, transport and subtune buttons have at least 44-point targets; large accessibility text uses vertical control groups. VoiceOver and external-keyboard acceptance on iPhone require the [device checklist](ios/GERAETETEST.md).

The Apple apps use a 30 Hz scope animation schedule. Hidden or minimized Mac windows pause visualization; on iPhone it pauses outside the Playback tab or active scene. Playback time uses the slower refresh rate there as well. Playback and song completion continue independently. See the [matched CPU measurements](docs/validation-1.9.46.md); battery life still requires a real-device test.

**Media keys**: Play/pause, stop, and track skipping via F7/F8/F9, the Touch Bar, and AirPods — the app registers as the system's *Now Playing* app.
- **macOS updates**: Sparkle checks for signed updates in the background; “Nach Updates suchen…” in the app menu checks immediately. Installing an update requires your approval. The first Sparkle-enabled release needs a manual installation.
- **Local interface assets**: The HTML5 interface, icons and scripts are included in the generated file. Native visualizers use SwiftUI Canvas; the macOS updater and its license are bundled with the app.

---

## Controls & shortcuts (macOS app)

Every control in the app has a tooltip: rest the pointer on it for a moment and a short explanation appears. macOS only shows tooltips after a delay, so they are easy to miss — here is the full reference.

**Control bar**

| Control | Function |
|---|---|
| Tune menu | Pick a track from the playlist. |
| Open… | Open one or more `.sid` files. |
| Auto Next | At the end, advance within the listening sequence. A whole-file entry plays its remaining subtunes; an exact-subtune entry plays only that subtune. |
| SID: Auto / 6581 / 8580 | Chip model. `Auto` follows the file's preference; a fixed choice forces that model and applies live to the running song. |
| Auto: PAL / PAL / NTSC | C64 clock. Auto follows the file and uses PAL for unknown or dual-standard files. Changing the clock rebuilds the current position in the background. |
| ‹ n / m › | Subtune navigation. A `.sid` file can hold several songs ("subtunes"); `2 / 5` means subtune 2 of 5. |
| Shuffle | Shuffle the remaining sequence, visiting each entry once. The setting persists across restarts; while on, a fresh shuffled sequence starts on launch. |
| ↺ 15 | Skip 15 seconds back. |
| Play / Pause | Start playback, or pause (pausing keeps the current position and freezes the oscilloscope). |
| 30 ↻ | Skip 30 seconds forward. |
| Stop | Stop and return to the beginning. |
| Position slider | Seek — works even while paused or stopped; pressing Play then starts from that point. |
| Volume slider | Playback volume. |
| Speaker icons (oscilloscope, right edge) | Mute or unmute each SID voice individually — the emulation keeps running, only the audio contribution is removed. |
| SID chip selector / Mix… | Choose the displayed chip or open grouped mute and solo controls. A fixed model override applies to all chips. |
| FILTER: ON / OFF (oscilloscope, bottom left) | Bypass the SID filter; filtered voices then play unfiltered. |
| Music / Lists / Queue / History | Switch between the library, saved listening lists, active queue, and listening history. |
| Selection (library) | Start or save a deliberate selection; searching alone leaves playback unchanged. |
| Trash (playlist header) | Clear the current library list and queue; saved listening lists remain. |

Title, composer, and info in the sidebar, as well as long track names, also show their full text as a tooltip when truncated.

**Keyboard shortcuts**

| Key | Action |
|---|---|
| Space | Play / pause |
| ⌘P | Play / pause |
| ⌘F | Focus library search; restore the full window if needed |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Music / Lists / Queue / History |
| ⌘⌥M | Switch between full and mini player in the same window |
| ⌘→ | Next listening entry |
| ⌘← | Previous listening entry |
| ⌘E | Open audio export configuration |
| ⌘T | Toggle dark / light theme (switches to a fixed appearance; back to *Auto* via settings) |
| ⌘, | Settings (appearance, autoplay folder) |

**Media keys**

The app registers as the system's *Now Playing* app, so the media keys (F7 / F8 / F9), the Touch Bar, and AirPods controls work: play/pause, stop, and previous/next track. Title and playback position also appear in Control Center.

---

## Quick Look preview for .sid files (macOS)

The app bundle includes the Quick Look extension.

1. Drag `Vicious SID Player.app` into the Applications folder (the DMG contains a shortcut).
2. Launch the app once — this registers the extension and the `.sid` file type with macOS.
3. Select a `.sid` file in Finder and press Space. The preview starts playback and shows the title, composer and copyright. Subtune buttons work when macOS passes clicks to the preview.

If no preview appears:

- Make sure the extension is enabled: open System Settings, search for “Extensions”, and enable **Vicious SID Quick Look** under Quick Look.
- Reset the Quick Look cache in Terminal: `qlmanage -r`, then press Space on the file again.
- Test the preview directly from Terminal: `qlmanage -p /path/to/tune.sid`.

Requires macOS 13 or later.

---

## iOS app (iPhone)

A native SwiftUI iPhone app lives in `ios/`. It shares the entire emulation core
with the macOS app — same parser, same 6502/SID emulation, same song-length
resolution.

There is no App Store build. You build and sideload it yourself with your own
Apple Developer team; the project deliberately avoids private APIs and ships a
privacy manifest, so the App Store route stays open.

**What it does**

- **Background playback**: music keeps running when the screen is locked, with
  play/pause, previous/next and position control from the lock screen, the
  Control Center and AirPods.
- **Track selection**: tapping another library track during playback starts it immediately. When paused or stopped, selection prepares the track; press Play to start. Missing SID titles use the filename.
- **Folder import**: pick a folder (iCloud Drive, Nextcloud, “On My iPhone”) and
  the app walks it recursively, keeping the directory structure, skipping
  duplicates, with progress and a cancel button.
- **Finder file sharing**: connect the iPhone by cable, open Finder → Files, and
  drag whole folders straight into the app. The library also shows up in the iOS
  Files app under “On My iPhone”. Files added or deleted from outside are picked
  up automatically.
- **Reset library**: throw everything away and refill it — favorites optionally
  kept.
- Oscilloscope, subtunes, voice muting, filter bypass, SID model selection,
  song lengths, search, favorites, shuffle, session restore, theme and audio
  export, as on the desktop.

The oscilloscope draws only while the Playback tab and app are active. In the
background, time updates slow to once per second; audio, Auto-Next and lock-screen
updates continue independently. The library uses compact rows and keeps Music,
Lists, Queue and History above search. Tap a waveform to mute its voice; use the
subtle solo button at its right edge. Loop controls are under “Tools and details”.

A sporadic stop after returning to the app or advancing tracks remains under
investigation. Simulator transition tests passed, but do not establish that this
real-device issue is resolved. See [current checks and limits](docs/validation-1.9.49.md).

**Build**

Requires Xcode 16 or later (the project uses `objectVersion 77` with file-system
synchronized groups, so new Swift files are picked up without editing the
project file) and iOS 17 or later on the device.

```bash
# Simulator — no signing, no developer account needed
bash ios/scripts/build-simulator.sh
bash ios/scripts/run-tests.sh

# Real device — needs your Apple Developer team ID
cp ios/env.example ios/.env      # then fill in DEVELOPMENT_TEAM
bash ios/scripts/apply-env.sh
bash ios/scripts/build-device.sh
```

`ios/.env` and the generated `ios/Config/Local.xcconfig` are both git-ignored,
but they are not the only source: the project file carries a committed
`DEVELOPMENT_TEAM` and bundle ID so that a device build also works straight from
the Xcode GUI. `build-device.sh` passes the values from `ios/.env` to
`xcodebuild`, which overrides the project file; in the Xcode GUI you have to
change them in the project file itself. Details are in
`ios/Config/Signing.xcconfig`.

Background playback and lock-screen control **cannot be verified in the
simulator** — it has no real lock screen, no AirPods and no incoming calls. The
manual checklist for a real device is in `ios/GERAETETEST.md` (German).

---

## Command-line analysis with sidcheck

Use `sidcheck` to analyze SID playback in a shell script. With `--dump` or
`--wav`, exit `0` means the output was written and `1` means an error occurred.
Usage errors return `2`. The default crash sweep also returns `0` for handled
file-reading and parsing errors.

```bash
swift build -c release          # builds .build/release/sidcheck

# Render a tune to WAV faster than real time (16-bit PCM, 44.1 kHz; stereo for multi-SID)
.build/release/sidcheck tune.sid --wav out.wav 180 0     # 180 seconds, subtune 0

# Dump the SID register state (frequency, gate, waveform, envelope per voice)
# as JSON, one frame every 20 ms — e.g. for note or sound-parameter analysis
.build/release/sidcheck tune.sid --dump analysis.json 15

# Crash sweep: briefly play up to 32 subtunes to look for emulator crashes
.build/release/sidcheck tune.sid
```

---

## Windows 11 (x64)

The x64 build also ran under Windows 11 ARM64 emulation in a virtual machine. Native ARM64 builds and Windows 10 are untested.

Run `ViciousSIDPlayer-<version>-windows-x64.exe` to install the player and its runtimes for the current user. Select it for SID files using **Open with**. The **Preview in Vicious SID Player** command in the Explorer context menu opens a separate window for up to 30 seconds. Previewing a tune leaves your listening history and player session unchanged.

Use **Ctrl+O** to open files or **Ctrl+Shift+O** to open a folder. **Ctrl+F** searches, **Ctrl+1** through **Ctrl+4** switch sidebar pages and **Ctrl+M** toggles the mini-player. **Ctrl+E** opens the export dialog for WAV, FLAC or AAC in M4A. Playback uses WASAPI and pauses when the default output changes. The installed version's `bin` directory contains `vicious-sid.exe` and `sidcheck.exe`.

The Authenticode certificate is self-signed. Windows may warn about an unknown publisher on first launch. **Help → Check for Updates** checks the Windows channel. You can turn off daily checks. Before installing an update with your approval, the player checks its Ed25519 signature with the same public key used on macOS and Linux, the package size, SHA-256 and the Windows publisher. The launcher switches versions on the next start. If the new version fails before confirming its first launch, the previous version remains available for rollback.

[Windows build instructions and test limits (German)](windows/README.md)

## Linux (desktop app and CLI)

[Verification 1.9.52](docs/validation-1.9.52.md).

The Linux desktop app uses Qt and the same Swift core as the Apple apps.
It follows the Mac layout and colors: library, search, favorites, listening
lists, history, mini-player, oscilloscope, piano/Hz, registers, 3SID mixing,
playback options, A/B loops and WAV export.
In Settings, the Linux oscilloscope offers smooth animation (about 60 FPS, the
default), an economical 15 FPS mode, and Off. Piano and register views remain
available. Hidden or minimized windows and the mini-player suspend scope animation.
Desktop media keys control Play/Pause, Stop and Next/Previous through MPRIS,
including while the window is minimized. See [media controls](linux/README.md#media-keys).

```bash
./build.sh
./install.sh --from-build "$PWD/build/vicious-sid-player-linux"
vicious-sid-player
```

The app appears in the application menu and the file manager's Open With menu.
Installation is per user; no Swift toolchain is needed on the target machine.
Window decorations and file dialogs follow the Linux desktop. The app bundles
Geist and Geist Mono and uses its own vector icons. Linux exports WAV.
**Help → Check for Updates** checks the signed GitHub feed. Settings controls
automatic checks. Versions
1.9.52 and earlier need one manual upgrade to gain the Linux updater.
[Build requirements and platform differences](linux/README.md).

### CLI player

The command-line player `vicious-sid` is available alongside the desktop app. Both use the same platform-neutral emulation core.

**Requirements:** Swift 6.0 plus `libasound2-dev` and `libdbus-1-dev` to build; `libasound2` and `libdbus-1-3` are needed at runtime. The binary uses ALSA for audio and D-Bus for MPRIS2 media controls.

```bash
sudo apt install libasound2-dev libdbus-1-dev

swift build -c release --product vicious-sid
export PATH="$PWD/.build/release:$PATH"
swift test
```

Usage:

```bash
vicious-sid tune.sid                    # real-time playback via ALSA
vicious-sid tune.sid --subtune 2        # pick a subtune (0-based)
vicious-sid tune.sid --seconds 30       # stop after 30 seconds
vicious-sid tune.sid --wav out.wav      # render faster than real time

# Raw PCM into a pipe (s16le, interleaved)
vicious-sid tune.sid --stdout | aplay -f S16_LE -r 44100 -c 2
```

While a tune is playing at a terminal, single keys control it: **space** pauses and resumes, **n** and **p** step through subtunes, **q** or **Ctrl-C** quits. When stdin is not a terminal — in a script or a CI job — the keyboard handling is skipped and the player simply plays.

The player also registers with **MPRIS2** on the session bus, so media keys and the desktop's sound applet can control it like any other player. If there is no session bus — over SSH, or in a container — playback simply continues without it.

Playback goes through ALSA and therefore works with PipeWire and PulseAudio too. Everything human-readable — title, author, errors — goes to stderr, so stdout stays a clean audio stream. Exit codes: `0` = success, `1` = argument or parser error, `2` = I/O error.

### Packaging

Install the downloaded package with `sudo apt install ./vicious-sid_1.9.69_amd64.deb`. Then run `vicious-sid --help`.

`build_deb.sh` creates a Debian package for the CLI with a desktop entry for
`audio/prs.sid` and an application icon. The project and Swift runtime licenses
are installed in `/usr/share/doc/vicious-sid/`.

```bash
./build_deb.sh && sudo apt install "./vicious-sid_$(cat VERSION)_$(dpkg --print-architecture).deb"
```

Because the Swift runtime is linked in statically, the package only depends on `libasound2` and `libdbus-1-3` — no Swift toolchain is needed on the target machine.

The WAV output is byte-identical between the macOS (arm64) and Linux (x86_64) builds — the emulation computes the same samples on both, and a test pins this down. Verified on Linux Mint 22.2 (Ubuntu 24.04 base), x86_64, Swift 6.0.3.

---

## Technical background

### SID emulation

The emulator for the MOS 6581/8580 SID chip and the 6502 CPU core is based on **jsSID 0.9.1** by Hermit (Mihály Horváth, 2016, WTFPL license).

The following fixes were applied on top of the original:

- **6502 opcode mask**: `IR & 0xF0` instead of `IR & 0xC0` for implied opcodes. The faulty mask kept instructions such as `INX`, `TAY`, `PHP`, and `PLP` from executing — many songs stayed silent or froze.
- **AudioWorklet architecture**: The engine is implemented as a standalone class instead of a subclass of `AudioWorkletProcessor`, which removes the constructor error in the browser.
- **Noise waveform and ENV3 readback**: Aligned with the correct jsSID reference.
- **Swift port**: Correct 24-bit XOR shifts for combined waveforms and array guards against out-of-bounds access.
- **6581 sample rates**: Preserve the approved 44.1 kHz filter curve exactly and adapt its integrator coefficients to other output rates. This removes a large low-cutoff level drop at 48 kHz in native and HTML5 playback.

### Architecture

| Layer | HTML5 | macOS (Swift) |
|---|---|---|
| Parser | `sid-format.js` (shared by UI and worklet) | `SidParser.swift` |
| DSP / emulator | `sid-player-worklet.js` (AudioWorklet) | `ViciousProcessor.swift` (`AVAudioSourceNode`) |
| UI | Vanilla JS + CSS custom properties | SwiftUI + Canvas |

---

## Build

### HTML5

```bash
python3 build.py                  # → vicious-sid-player.html
python3 build.py --no-min         # keep HTML and CSS whitespace
```

### macOS app

The app targets macOS 13 or later. Building it requires the Swift 6 toolchain.

```bash
bash build_app.sh                 # → "Vicious SID Player.app"
```

On startup the app builds its playlist from an autoplay folder, searched recursively (subfolders included). Pick any folder in the app settings (app menu → "Settings…", Cmd+,); without a custom choice the default is `~/Music/Vicious SID Player/`. Drop your `.sid` files there; they load automatically on launch. Changing the folder in the settings reloads the playlist immediately. The folder lives outside the repository and is never published.

For release builds, `build_app.sh` automatically signs with the Developer ID
`Developer ID Application: Daniel Mueller (9QSWKSR4NQ)` if it is available in
the keychain. For a local ad-hoc-signed build, use
`SIGN_APP=0 bash build_app.sh`.

The macOS build keeps private debug symbols in `release-symbols/<version>/<UUID>/`.
Each build verifies the archive checksums and matches the Mach-O UUIDs.

The Quick Look extension is built as part of the app bundle
(`Contents/PlugIns/ViciousSIDQuickLook.appex`) and is therefore included in
every app build and DMG automatically.

### Install and release

Three entry points, deliberately separated:

```bash
./build.sh                        # build only, stays in the project directory (wrapper for build_app.sh)
./install.sh                      # build, notarize, install into /Applications
./release.sh                      # build, notarize, package the DMG — never installs
```

`install.sh` and `release.sh` both notarize the **app itself** and staple its
ticket. `release.sh` then notarizes and staples the disk image as well.

The DMG contains a Retina-compatible background image (1x/2x TIFF via
`tiffutil`). For finer control, `build_dmg.sh` can still be called directly:

```bash
bash build_dmg.sh                 # → build/Vicious SID Player.dmg
bash build_dmg.sh --notarize      # sign, notarize, and staple the DMG
```

Create a keychain profile once on each Mac you use for notarization.
Replace `YOUR_APPLE_ID` and `YOUR_TEAM_ID` with your details. The tool prompts
you for the password. The build reads the profile name from `NOTARY_PROFILE`
or the local Git configuration.

```bash
xcrun notarytool store-credentials vicious-notary --apple-id YOUR_APPLE_ID --team-id YOUR_TEAM_ID
git config --local viciousSidPlayer.notaryProfile vicious-notary
```

### Tests

```bash
# Platform-neutral core: parser, 6502/SID emulation, song lengths, library logic
swift test

# iOS glue layer in the simulator: app model, Info.plist contract, privacy manifest
bash ios/scripts/run-tests.sh
```

---

## Publishing to GitHub

```bash
bash publish_github.sh --dry-run --release
bash publish_github.sh --release
```

The publishing script targets
`https://github.com/DanielMuellerIR/vicious-sidplayer.git`, blocks accidentally
tracked audio and release artifacts, and with `--release` creates the matching
GitHub release entry with the DMG asset.

Upload the packages and checksums for the platforms in this release before publishing the draft.
`.github/workflows/publish-appcast.yml` signs the macOS, Linux and Windows update feeds.
Platforms without a new package keep their existing signed feed.
Before the first release, configure GitHub Pages and the project-specific signing
secret as described in [the Sparkle release guide](docs/sparkle-release.md).

## Origin

The SID and CPU emulation was ported from the JavaScript project **jsSID** by Hermit and extended with the bugfixes listed above. The native macOS app is a complete reimplementation in Swift.

## License

**WTFPL** — see [LICENSE](LICENSE).

The macOS app includes [Sparkle](https://sparkle-project.org/) under its MIT license;
the full license is included as `Contents/Resources/Sparkle-LICENSE.txt`.
See also the third-party notices for [Linux](linux/THIRD_PARTY.md) and
[Windows](windows/THIRD_PARTY.md).
