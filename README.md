<div align="center">
  <img src="contents/icons/only-lyrics.svg" alt="Only Lyrics Logo" width="110" height="110" />
  <h1>Only Lyrics — KDE Plasma 6</h1>
  <p><strong>Widget minimalista, ligero y elegante de letras sincronizadas en tiempo real para KDE Plasma 6.</strong></p>
  <p>Construido 100% en QML y JavaScript nativo, sin demonios externos y con consumo casi nulo de CPU.</p>
</div>

---

## Características principales
- **Scroll vertical estilo Spotify & Karaoke:** Desplazamiento centrado fluido con resaltado palabra por palabra.
- **Detección inteligente de secciones:** Identifica `[Coro]`, `[Chorus]`, `[Puente]` y pausas instrumentales.
- **Caché local instantánea (`~/.cache/only-lyrics/`):** Carga en `0 ms` y recuerda tu ajuste de tiempo por canción.
- **Controles flotantes (*Hover HUD*):** Selector de reproductor MPRIS, ajuste `-0.5s` / `+0.5s` y recarga (`↻`).
- **Modo Escritorio y Modo Panel:** Se adapta automáticamente al escritorio o a la barra de tareas.
- **Ahorro de energía:** Reduce su frecuencia a `1 Hz` en pausa (`~0%` CPU en reposo).

## Compatibilidad por reproductor

| Función | Nativos (`mpv`, Spotify, Elisa, VLC) | Navegadores (`Brave`, `Firefox`) |
| :--- | :---: | :---: |
| **Detección y letras karaoke** | Sí | Sí (vía MPRIS) |
| **Caché local + Offset persistente** | Sí | Sí |
| **Click-to-Seek (saltar al verso)** | Sí | Depende del soporte MPRIS del navegador |
| **Lectura de `.lrc` local junto al audio** | Sí (`cancion.lrc`) | No aplica |

## Instalación rápida
    git clone https://github.com/joker627/only-lyrics-plasma.git
    cd only-lyrics-plasma && chmod +x install.sh && ./install.sh

## Desinstalación
    kpackagetool6 -t Plasma/Applet -r org.manueldev.onlylyrics
    rm -rf ~/.cache/only-lyrics

## Licencia
GNU General Public License v3.0 (GPL-3.0)
