#!/usr/bin/env bash
set -e
PLUGIN_ID="org.manueldev.onlylyrics"
if kpackagetool6 -t Plasma/Applet -s "$PLUGIN_ID" &>/dev/null; then
    kpackagetool6 -t Plasma/Applet -u .
else
    kpackagetool6 -t Plasma/Applet -i .
fi
echo "Only Lyrics v1.0.0 instalado correctamente."
