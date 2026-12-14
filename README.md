# Only Lyrics — KDE Plasma 6 Widget

Minimalist, lightweight, real-time synced lyrics widget for **KDE Plasma 6** (Wayland & X11). Built purely in QML/JavaScript with zero external background daemons.

## Features
- [Spotify-Style Vertical Scroll & Karaoke Highlight]: Smooth centered scrolling with word-by-word progress highlighting.
- [Real-time MPRIS Sync]: Automatically detects active playback from Brave, Firefox, `mpv`, Spotify, Elisa, and any MPRIS2-compatible player.
- **Smart Section & Instrumental Detection:** Recognizes `[Chorus]`, `[Coro]`.
- **Click-to-Seek:** Click any lyric line to jump straight to that timestamp.
- **Hover Sync Controls:** Fine-tune timing offset (`-0.5s` / `+0.5s`) or force-refresh lyrics on hover.
- **Local JSON Cache (`~/.cache/only-lyrics/`):** Instant `0 ms` loading on repeated tracks with offline resilience.
- **Adkptive Power Saving:** Drops polling rate to `1 Hz` when paused (`~0%` CPU idle).
- **Dual Lyric Sources:** Primary synced `.lrc` lookup via **LRCLIB** with automatic fallback to **Lyrics.ovh**.

## Installation

```bash
git clone https://github.com/joker627/only-lyrics-plasma.git
cd only-lyrics-plasma
chmod +x install.sh
./install.sh
```

Then right-click your desktop or panel → **Enter Edit Mode** → **Add Widgets...** → search for **Only Lyrics**.

## Uninstall

```bash
kpackagetool6 -t Plasma/Applet -r org.manueldev.onlylyrics
rm -rf ~/.cache/only-lyrics
```

## License
GNU General Public License v3.0 (GPL-3.0)
