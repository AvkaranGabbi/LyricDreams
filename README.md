# LyricDreams

Live Apple Music and Spotify lyrics on your Mac, in five animated styles, with the word
being sung highlighted in real time.

Built for macOS 14 or newer, Apple silicon. Tested with macOS 27 and Xcode 27.

## Install

You need Xcode or the Xcode command line tools (`xcode-select --install`).

```bash
git clone https://github.com/AvkaranGabbi/LyricDreams.git
cd LyricDreams
./Scripts/build.sh
./Scripts/install.sh
```

`install.sh` copies the app to `/Applications` and the screen saver to
`~/Library/Screen Savers`. Then open the app and pick LyricDreams in
System Settings › Screen Saver.

## Build

```bash
./Scripts/build.sh
```

This makes two bundles in `./build`:

- `LyricDreams.app` — the menu bar app with the lyric overlay.
- `LyricDreams.saver` — the same lyrics as a screen saver (lock screen).

## Run

```bash
open build/LyricDreams.app
```

The app has no Dock icon. Use the waveform item in the menu bar.

The first time the app reads Apple Music, macOS asks for permission to control
Music or Spotify. Allow it. If you say no, lyrics never load: open System Settings ›
Privacy & Security › Automation and turn on Music for LyricDreams.

With no song playing, the app shows demo lyrics so you can try every effect.

## Lock screen

A normal app cannot draw above the lock screen. The supported route is a screen
saver, so the saver shows the same lyrics on the lock screen. The app writes the
current song, timing and your style settings to
`~/Library/Application Support/LyricDreams/session.json`, and the saver reads it.

```bash
cp -R build/LyricDreams.saver ~/Library/Screen\ Savers/
```

Then open System Settings › Screen Saver and choose LyricDreams. Set "Start after"
and "Require password after" to reach the lock screen quickly.

## Effects

| Effect | Motion |
| --- | --- |
| Fish Eye | Lines run top to bottom. The sung line swells in a sphere in the middle. |
| Fly Through | Lines fly at you from far away, tilt and vibrate. Dust drifts past. |
| Constellations | One word at a time appears anywhere on screen. A line joins it to the last word and fades after a few words. Only 4–5 words stay. |
| Lines | Stacked lines scroll, or one line scrolls left to right. |
| Waves | Words ride a travelling sine wave with rotation. |

Every effect highlights the word being sung: sung words take the highlight
colour, the current word glows and fills from left to right.

## Settings

Menu bar › Settings. All of it saves automatically:

- Effect, and its own sliders (sphere strength, tilt, dust, wave height, and so on)
- Font family, weight, size, letter spacing
- Space between lines and between words
- Base colour, highlight colour, fade of upcoming words, glow
- Background: none, dim, gradient, or the blurred album art
- Speed, vibration, frame rate, vertical focus
- Placement: on the desktop (under the icons), or a normal window
- Edge light: full border or corners only, with thickness, brightness, colour and
  an optional pulse on the beat (needs Screen & System Audio Recording permission)

## Where the data comes from

- **Now playing** — AppleScript to Apple Music and the Spotify desktop app. Direct MediaRemote reads stopped
  working for third party apps in macOS 15.4, and AppleScript is the supported
  route for Music.
- **Lyrics** — [LRCLIB](https://lrclib.net), free and keyless, with time synced
  LRC. Results are cached in `~/Library/Application Support/LyricDreams/Lyrics`.
  If LRCLIB has only plain lyrics, lines are spread evenly over the song.

## Command line helpers

```bash
# print the parsed lyrics for a song
./build/LyricDreams.app/Contents/MacOS/LyricDreams --lyrics "Yellow" "Coldplay"

# render one effect frame to a png (for checking the look)
./build/LyricDreams.app/Contents/MacOS/LyricDreams --render fisheye 9.2 /tmp/frame.png
```
