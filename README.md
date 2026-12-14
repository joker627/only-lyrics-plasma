<div align="center">
  <img src="contents/icons/only-lyrics.svg" alt="Only Lyrics Logo" width="110" height="110" />
  <h1>Only Lyrics — KDE Plasma 6</h1>
  <p><strong>A minimalist, lightweight, real-time synced lyrics widget for KDE Plasma 6.</strong></p>
  <p>Built 100% in native QML and JavaScript—no external background daemons and near-zero CPU usage.</p>
</div>

---

## Features
- **Spotify-Style Vertical Scroll & Karaoke Highlight:** Smooth centered scrolling with real-time word-by-word progress.
- **Smart Section & Instrumental Detection:** Automatically identifies `[Chorus]`, `[Bridge]`, and long instrumental breaks.
- **Instant Local Cache (`~/.cache/only-lyrics/`):** Stores fetched lyrics and custom timing offsets in JSON for `0 ms` loading on repeated tracks.
- **Floating Hover HUD:** Hover over the widget to switch MPRIS players, adjust timing offset (`-0.5s` / `+0.5s`), or force-refresh lyrics (`↻`).
- **Desktop & Panel Modes:** Adapts seamlessly between a full desktop layout and a compact single-line panel view.
- **Adaptive Power Saving:** Drops polling rate to `1 Hz` when paused (`~0%` idle CPU usage).
- **Dual Lyric Sources:** Primary synced `.lrc` lookup via **LRCLIB** with automatic fallback to **Lyrics.ovh**.

## Player Compatibility

| Feature | Native Players (`mpv`, Spotify, Elisa, VLC) | Web Browsers (`Brave`, `Firefox`, `Chrome`) |
| :--- | :---: | :---: |
| **Track detection & Karaoke lyrics** | Yes | Yes (via MPRIS) |
| **Local cache + Persistent offset** | Yes | Yes |
| **Click-to-Seek (jump to verse)** | Yes | Depends on browser MPRIS seek support |
| **Local `.lrc` file alongside audio** | Yes (`track.lrc`) | Not applicable (web streaming) |

## Quick Installation
    git clone https://github.com/joker627/only-lyrics-plasma.git
    cd only-lyrics-plasma && chmod +x install.sh && ./install.sh

## Uninstall
    kpackagetool6 -t Plasma/Applet -r org.manueldev.onlylyrics
    rm -rf ~/.cache/only-lyrics

## License
GNU General Public License v3.0 (GPL-3.0)
