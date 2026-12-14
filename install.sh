#!/usr/bin/env bash
set -e
PLUGIN_ID="org.manueldev.onlylyrics"
mkdir -p ~/.local/share/icons/hicolor/scalable/apps
cp contents/icons/only-lyrics.svg ~/.local/share/icons/hicolor/scalable/apps/only-lyrics.svg
if kpackagetool6 -t Plasma/Applet -s "$PLUGIN_ID" &>/dev/null; then
    kpackagetool6 -t Plasma/Applet -u .
else
    kpackagetool6 -t Plasma/Applet -i .
fi
echo "Only Lyrics v1.1.0 instalado correctamente."
