import QtCore
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    readonly property bool inPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    preferredRepresentation: inPanel ? compactRepresentation : fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    property int currentIndex: -1
    property real lineProgress: 0.0
    property string lastTrackKey: ""
    property bool isSearching: false
    property bool notFound: false
    property bool isInstrumentalGap: false
    property string currentSection: ""
    property real timeOffsetSec: 0.0

    property real lastMprisPos: -1
    property real localElapsed: 0
    property string currentCacheSlug: ""
    property string pendingArtist: ""
    property string pendingTitle: ""
    property int searchGeneration: 0

    readonly property int panelBoxWidth: Plasmoid.configuration.panelWidth || 260
    readonly property int baseFontSize: Plasmoid.configuration.fontSize || 20
    readonly property int verseSpacing: Plasmoid.configuration.lineSpacing || 10
    readonly property int textAlignMode: Plasmoid.configuration.textAlign !== undefined ? Plasmoid.configuration.textAlign : 1
    readonly property int bgStyleMode: Plasmoid.configuration.bgStyle !== undefined ? Plasmoid.configuration.bgStyle : 0
    readonly property bool wordHighlightEnabled: Plasmoid.configuration.wordHighlight !== undefined ? Plasmoid.configuration.wordHighlight : true
    readonly property bool showInstrumentalDots: Plasmoid.configuration.showInstrumental !== undefined ? Plasmoid.configuration.showInstrumental : true
    readonly property bool showEmptyState: Plasmoid.configuration.showEmptyState !== undefined ? Plasmoid.configuration.showEmptyState : true
    readonly property color activeTextColor: Plasmoid.configuration.useSystemAccent
        ? Kirigami.Theme.highlightColor
        : (Plasmoid.configuration.customColor || "#FFFFFF")

    readonly property int resolvedAlignment: {
        if (textAlignMode === 0) return Text.AlignLeft;
        if (textAlignMode === 2) return Text.AlignRight;
        return Text.AlignHCenter;
    }

    ListModel {
        id: lyricsModel
    }

    Mpris.Mpris2Model {
        id: mprisModel
    }

    property bool ctlPlaying: false
    property string ctlTrack: ""
    property string ctlArtist: ""
    property real ctlPositionSec: 0.0

    readonly property var player: mprisModel.currentPlayer
    readonly property bool hasMprisPlayer: player && player.track && player.track.length > 0
    readonly property string activeTrack: hasMprisPlayer ? player.track : ctlTrack
    readonly property string activeArtist: hasMprisPlayer ? (player.artist || "") : ctlArtist
    readonly property bool isPlaying: hasMprisPlayer
        ? (player.playbackStatus === Mpris.PlaybackStatus.Playing)
        : ctlPlaying

    Plasma5Support.DataSource {
        id: ctlSource
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            const out = (data["stdout"] || "").trim();
            if (out) {
                const parts = out.split("|||");
                if (parts.length >= 4) {
                    root.ctlPlaying = (parts[0].trim() === "Playing");
                    root.ctlTrack = parts[1].trim();
                    root.ctlArtist = parts[2].trim();
                    const posVal = parseFloat(parts[3].trim());
                    if (!isNaN(posVal)) root.ctlPositionSec = posVal;
                }
            } else {
                root.ctlPlaying = false;
                root.ctlTrack = "";
                root.ctlArtist = "";
            }
            disconnectSource(sourceName);
        }
    }

    Timer {
        interval: 900
        running: !root.hasMprisPlayer
        repeat: true
        triggeredOnStart: true
        onTriggered: ctlSource.connectSource("playerctl metadata --format '{{status}}|||{{title}}|||{{artist}}|||{{position}}' 2>/dev/null")
    }

    // Temporizador de seguridad: evita que "Searching lyrics..." se quede pegado si una API no responde
    Timer {
        id: searchTimeoutTimer
        interval: 6500
        repeat: false
        onTriggered: {
            if (root.isSearching) {
                root.isSearching = false;
                if (lyricsModel.count === 0) {
                    root.notFound = true;
                }
            }
        }
    }

    Plasma5Support.DataSource {
        id: cacheExec
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            const stdout = (data["stdout"] || "").trim();
            disconnectSource(sourceName);

            if (sourceName.indexOf("__CACHE_READ__") !== -1) {
                if (stdout !== "__MISS__" && stdout.charAt(0) === "{") {
                    try {
                        const cached = JSON.parse(stdout);
                        if (cached && Array.isArray(cached.lines) && cached.lines.length > 0) {
                            lyricsModel.clear();
                            for (let i = 0; i < cached.lines.length; i++) {
                                lyricsModel.append({
                                    time: cached.lines[i].time,
                                    text: cached.lines[i].text,
                                    section: cached.lines[i].section || ""
                                });
                            }
                            root.currentIndex = 0;
                            root.isSearching = false;
                            root.notFound = false;
                            searchTimeoutTimer.stop();
                            return;
                        }
                    } catch (e) {}
                }
                // No estaba en caché: buscar inmediatamente en LRCLIB / Lyrics.ovh
                root.fetchFromNetwork(root.pendingArtist, root.pendingTitle, root.currentCacheSlug, root.searchGeneration);
            }
        }
    }

    function slugifyTrack(artist, title) {
        const raw = (artist + "_" + title).toLowerCase();
        return raw.replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "").substring(0, 96) || "unknown_track";
    }

    function saveToLocalCache(slug) {
        if (!slug || lyricsModel.count === 0) return;
        let arr = [];
        for (let i = 0; i < lyricsModel.count; i++) {
            const item = lyricsModel.get(i);
            arr.push({ time: item.time, text: item.text, section: item.section || "" });
        }
        const jsonStr = JSON.stringify({ cachedAt: Date.now(), lines: arr });
        const b64 = Qt.btoa(unescape(encodeURIComponent(jsonStr)));
        const cmd = "mkdir -p ~/.cache/only-lyrics && printf %s \"" + b64 + "\" | base64 -d > ~/.cache/only-lyrics/" + slug + ".json";
        cacheExec.connectSource(cmd);
    }

    function cleanMetadata(str) {
        if (!str) return "";
        return str
            .replace(/\(Official.*?\)/gi, "")
            .replace(/\[Official.*?\]/gi, "")
            .replace(/\(Lyrics.*?\)/gi, "")
            .replace(/\[Lyrics.*?\]/gi, "")
            .replace(/\(Letra.*?\)/gi, "")
            .replace(/\[Letra.*?\]/gi, "")
            .replace(/\(Audio.*?\)/gi, "")
            .replace(/\(Video.*?\)/gi, "")
            .replace(/\(Sub.*?\)/gi, "")
            .replace(/\[Sub.*?\]/gi, "")
            .replace(/\(Traduc.*?\)/gi, "")
            .replace(/\[Traduc.*?\]/gi, "")
            .replace(/\(Visualizer.*?\)/gi, "")
            .replace(/\[Visualizer.*?\]/gi, "")
            .replace(/\|.*/g, "")
            .replace(/\bft\..*/gi, "")
            .replace(/\bfeat\..*/gi, "")
            .replace(/\bx\b/gi, " ")
            .replace(/ - Topic$/i, "")
            .trim();
    }

    function detectSectionTag(rawText) {
        const tagMatch = rawText.match(/^[\[\(](Coro|Chorus|Estribillo|Pre-Coro|Pre-Chorus|Verso\s*\d*|Verse\s*\d*|Puente|Bridge|Intro|Outro|Instrumental|Solo)[\]\)]$/i);
        return tagMatch ? tagMatch[1].toUpperCase() : "";
    }

    function loadLRCIntoModel(lrcText, cacheSlug) {
        lyricsModel.clear();
        if (!lrcText) return;
        const regex = /\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)/;
        const rawLines = lrcText.split("\n");
        let lastTime = -1;
        let activeTag = "";

        for (let i = 0; i < rawLines.length; i++) {
            const match = rawLines[i].match(regex);
            if (match) {
                const min = parseInt(match[1], 10);
                const sec = parseInt(match[2], 10);
                const ms = parseInt(match[3].padEnd(3, "0"), 10);
                const timeSec = min * 60 + sec + ms / 1000.0;
                const cleanLine = match[4].replace(/<\d{2}:\d{2}\.\d{2,3}>/g, "").trim();

                if (cleanLine.length === 0) continue;

                const sectionFound = detectSectionTag(cleanLine);
                if (sectionFound !== "") {
                    activeTag = sectionFound;
                    continue;
                }

                let inlineTag = "";
                let lyricBody = cleanLine;
                const inlineMatch = cleanLine.match(/^[\[\(](Coro|Chorus|Estribillo|Puente|Bridge|Verso\s*\d*|Verse\s*\d*)[\]\)]\s*(.+)/i);
                if (inlineMatch) {
                    inlineTag = inlineMatch[1].toUpperCase();
                    lyricBody = inlineMatch[2].trim();
                } else if (activeTag !== "") {
                    inlineTag = activeTag;
                    activeTag = "";
                }

                if (lyricBody.length > 0 && Math.abs(timeSec - lastTime) > 0.05) {
                    lyricsModel.append({
                        time: timeSec,
                        text: lyricBody,
                        section: inlineTag
                    });
                    lastTime = timeSec;
                }
            }
        }
        if (lyricsModel.count > 0 && cacheSlug) {
            saveToLocalCache(cacheSlug);
        }
    }

    function loadPlainIntoModel(plainText, cacheSlug) {
        lyricsModel.clear();
        if (!plainText) return;
        const rawLines = plainText.split("\n").filter(l => l.trim().length > 0);
        let filtered = [];
        let pendingTag = "";

        for (let i = 0; i < rawLines.length; i++) {
            const line = rawLines[i].trim();
            const tag = detectSectionTag(line);
            if (tag !== "") {
                pendingTag = tag;
            } else {
                filtered.push({ text: line, section: pendingTag });
                pendingTag = "";
            }
        }

        const durSec = (player && player.length > 0) ? (player.length / 1000000.0) : (filtered.length * 3.5);
        const step = durSec / Math.max(filtered.length, 1);
        for (let i = 0; i < filtered.length; i++) {
            lyricsModel.append({
                time: i * step,
                text: filtered[i].text,
                section: filtered[i].section
            });
        }
        if (lyricsModel.count > 0 && cacheSlug) {
            saveToLocalCache(cacheSlug);
        }
    }

    function buildHighlightedHtml(rawText, progress) {
        if (!rawText) return "";
        const hexColor = root.activeTextColor.toString();
        if (!root.wordHighlightEnabled) {
            return "<span style=\"color:" + hexColor + ";\">" +
                rawText.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") + "</span>";
        }
        const words = rawText.split(/\s+/);
        if (words.length === 0) return "";
        const activeCount = Math.max(1, Math.min(words.length, Math.ceil(progress * words.length)));
        let parts = [];
        for (let i = 0; i < words.length; i++) {
            const safe = words[i].replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
            if (i < activeCount) {
                parts.push("<span style=\"color:" + hexColor + ";\">" + safe + "</span>");
            } else {
                parts.push("<span style=\"color:rgba(248, 250, 252, 0.38);\">" + safe + "</span>");
            }
        }
        return parts.join(" ");
    }

    function findLineIndexBinary(targetSec) {
        let low = 0;
        let high = lyricsModel.count - 1;
        let best = 0;
        while (low <= high) {
            const mid = (low + high) >> 1;
            if (lyricsModel.get(mid).time <= targetSec) {
                best = mid;
                low = mid + 1;
            } else {
                high = mid - 1;
            }
        }
        return best;
    }

    function seekToSeconds(targetSec) {
        if (!player) return;
        const adjusted = Math.max(0, targetSec - root.timeOffsetSec);
        const targetMicros = Math.round(adjusted * 1000000);
        if (typeof player.setPosition === "function") {
            player.setPosition(targetMicros);
        } else if (typeof player.seek === "function") {
            const currentMicros = player.position || 0;
            player.seek(targetMicros - currentMicros);
        }
        root.localElapsed = adjusted;
        root.timeOffsetSec = 0.0;
        root.lastMprisPos = adjusted;
    }

    function fetchFallbackLyrics(artist, title, cacheSlug, gen) {
        if (gen !== root.searchGeneration) return;
        if (!artist || !title) {
            isSearching = false;
            notFound = true;
            searchTimeoutTimer.stop();
            return;
        }
        const xhr2 = new XMLHttpRequest();
        const url2 = "https://api.lyrics.ovh/v1/" + encodeURIComponent(artist) + "/" + encodeURIComponent(title);
        xhr2.open("GET", url2);
        xhr2.onreadystatechange = function() {
            if (xhr2.readyState === XMLHttpRequest.DONE) {
                if (gen !== root.searchGeneration) return;
                isSearching = false;
                searchTimeoutTimer.stop();
                if (xhr2.status === 200) {
                    try {
                        const data = JSON.parse(xhr2.responseText);
                        if (data && data.lyrics) {
                            loadPlainIntoModel(data.lyrics, cacheSlug);
                            currentIndex = 0;
                            notFound = false;
                            return;
                        }
                    } catch (e) {}
                }
                notFound = true;
            }
        };
        xhr2.send();
    }

    function fetchFromNetwork(artist, title, cacheSlug, gen) {
        if (gen !== root.searchGeneration) return;
        const durSec = Math.round((mprisModel.currentPlayer && mprisModel.currentPlayer.length ? mprisModel.currentPlayer.length : 0) / 1000000);
        if (artist && title && durSec > 0) {
            const xExact = new XMLHttpRequest();
            const uExact = "https://lrclib.net/api/get?artist_name=" + encodeURIComponent(artist) + "&track_name=" + encodeURIComponent(title) + "&duration=" + durSec;
            xExact.open("GET", uExact);
            xExact.onreadystatechange = function() {
                if (xExact.readyState === XMLHttpRequest.DONE) {
                    if (gen !== root.searchGeneration) return;
                    if (xExact.status === 200) {
                        try {
                            const best = JSON.parse(xExact.responseText);
                            if (best && best.syncedLyrics) {
                                loadLRCIntoModel(best.syncedLyrics, cacheSlug);
                                currentIndex = 0; isSearching = false; notFound = false; searchTimeoutTimer.stop(); return;
                            } else if (best && best.plainLyrics) {
                                loadPlainIntoModel(best.plainLyrics, cacheSlug);
                                currentIndex = 0; isSearching = false; notFound = false; searchTimeoutTimer.stop(); return;
                            }
                        } catch (e) {}
                    }
                    fetchSearchFallback(artist, title, cacheSlug, gen);
                }
            };
            xExact.send();
            return;
        }
        fetchSearchFallback(artist, title, cacheSlug, gen);
    }

    function fetchSearchFallback(artist, title, cacheSlug, gen) {
        if (gen !== root.searchGeneration) return;
        const xhr = new XMLHttpRequest();
        const query = encodeURIComponent((artist ? artist + " " : "") + title);
        const url = "https://lrclib.net/api/search?q=" + query;

        xhr.open("GET", url);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (gen !== root.searchGeneration) return;
                if (xhr.status === 200) {
                    try {
                        const results = JSON.parse(xhr.responseText);
                        if (Array.isArray(results) && results.length > 0) {
                            let best = results.find(r =>
                                r.syncedLyrics &&
                                r.trackName &&
                                r.trackName.toLowerCase() === title.toLowerCase()
                            ) || results.find(r => r.syncedLyrics && r.syncedLyrics.length > 0) || results[0];

                            if (best && best.syncedLyrics) {
                                loadLRCIntoModel(best.syncedLyrics, cacheSlug);
                                currentIndex = 0;
                                isSearching = false;
                                notFound = false;
                                searchTimeoutTimer.stop();
                                return;
                            } else if (best && best.plainLyrics) {
                                loadPlainIntoModel(best.plainLyrics, cacheSlug);
                                currentIndex = 0;
                                isSearching = false;
                                notFound = false;
                                searchTimeoutTimer.stop();
                                return;
                            }
                        }
                    } catch (e) {}
                }
                // Si LRCLIB no encontró nada, intenta con título solo o Lyrics.ovh
                fetchFallbackLyrics(artist, title, cacheSlug, gen);
            }
        };
        xhr.send();
    }

    function fetchLyrics(rawTitle, rawArtist, forceRefresh) {
        let title = cleanMetadata(rawTitle);
        let artist = cleanMetadata(rawArtist);

        if ((!artist || artist.toLowerCase().includes("youtube") || artist.toLowerCase().includes("brave")) && title.includes(" - ")) {
            const parts = title.split(" - ");
            artist = parts[0].trim();
            title = parts.slice(1).join(" - ").trim();
        }

        if (!title) {
            lyricsModel.clear();
            currentIndex = -1;
            isSearching = false;
            notFound = false;
            return;
        }

        const trackKey = artist + " - " + title;
        if (!forceRefresh && trackKey === lastTrackKey) return;

        lastTrackKey = trackKey;
        root.searchGeneration += 1;
        const currentGen = root.searchGeneration;

        lyricsModel.clear();
        currentIndex = -1;
        lineProgress = 0.0;
        isInstrumentalGap = false;
        currentSection = "";
        timeOffsetSec = 0.0;
        lastMprisPos = -1;
        localElapsed = 0;
        notFound = false;
        isSearching = true;
        searchTimeoutTimer.restart();

        const slug = slugifyTrack(artist, title);
        root.currentCacheSlug = slug;
        root.pendingArtist = artist;
        root.pendingTitle = title;

        if (!forceRefresh) {
            const readCmd = "sh -c 'if [ -f ~/.cache/only-lyrics/" + slug + ".json ]; then cat ~/.cache/only-lyrics/" + slug + ".json; else echo __MISS__; fi' # __CACHE_READ__" + currentGen;
            cacheExec.connectSource(readCmd);
        } else {
            fetchFromNetwork(artist, title, slug, currentGen);
        }
    }

    Timer {
        interval: root.isPlaying ? 85 : 1000
        running: true
        repeat: true
        onTriggered: {
            if (!root.activeTrack) {
                if (lyricsModel.count > 0) lyricsModel.clear();
                currentIndex = -1;
                lineProgress = 0.0;
                isInstrumentalGap = false;
                currentSection = "";
                lastTrackKey = "";
                isSearching = false;
                notFound = false;
                searchTimeoutTimer.stop();
                return;
            }

            if (root.hasMprisPlayer && typeof player.updatePosition === "function") {
                player.updatePosition();
            }

            fetchLyrics(root.activeTrack, root.activeArtist, false);

            if (lyricsModel.count > 0) {
                const rawPos = root.hasMprisPlayer
                    ? ((player.position || 0) / 1000000.0)
                    : (root.ctlPositionSec / 1000000.0);

                if (Math.abs(rawPos - root.lastMprisPos) > 0.05) {
                    root.lastMprisPos = rawPos;
                    root.localElapsed = rawPos;
                } else if (root.isPlaying) {
                    root.localElapsed += 0.085;
                }

                const posSec = root.localElapsed + root.timeOffsetSec;
                const idx = findLineIndexBinary(posSec);

                if (idx !== root.currentIndex) {
                    root.currentIndex = idx;
                    const secTag = lyricsModel.get(idx).section;
                    if (secTag && secTag !== "") {
                        root.currentSection = secTag;
                    }
                }

                const startT = lyricsModel.get(idx).time;
                const nextT = (idx + 1 < lyricsModel.count) ? lyricsModel.get(idx + 1).time : (startT + 5.0);
                const gap = nextT - startT;
                const activeDuration = Math.min(gap, 6.5);

                if (root.showInstrumentalDots && (posSec < lyricsModel.get(0).time - 1.2 || (gap > 7.5 && (posSec - startT) > 6.5))) {
                    root.isInstrumentalGap = true;
                } else {
                    root.isInstrumentalGap = false;
                }

                root.lineProgress = Math.max(0.0, Math.min(1.0, (posSec - startT) / Math.max(0.4, activeDuration)));
            }
        }
    }

    compactRepresentation: Item {
        id: compactRoot
        Layout.fillHeight: true
        Layout.minimumWidth: root.panelBoxWidth
        Layout.preferredWidth: root.panelBoxWidth
        Layout.maximumWidth: root.panelBoxWidth
        clip: true

        readonly property string activeLineText: {
            if (root.isSearching) return "Buscando letra...";
            if (lyricsModel.count > 0 && root.currentIndex >= 0 && root.currentIndex < lyricsModel.count) {
                return lyricsModel.get(root.currentIndex).text || "♪";
            }
            if (root.pendingTitle) return root.pendingTitle;
            return "Only Lyrics";
        }

        RowLayout {
            id: compactRow
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 7

            Text {
                text: "♪"
                color: root.activeTextColor
                font.pixelSize: Math.max(13, Math.round(compactRoot.height * 0.44))
                font.bold: true
            }

            Text {
                Layout.fillWidth: true
                text: compactRoot.activeLineText
                color: lyricsModel.count > 0 ? root.activeTextColor : Kirigami.Theme.textColor
                font.pixelSize: Math.max(12, Math.round(compactRoot.height * 0.38))
                font.weight: lyricsModel.count > 0 ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                maximumLineCount: 1
                verticalAlignment: Text.AlignVCenter
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }

    fullRepresentation: Item {
        id: container
        Layout.minimumWidth: 340
        Layout.minimumHeight: 180
        Layout.preferredWidth: 640
        Layout.preferredHeight: 240

        HoverHandler {
            id: widgetHover
        }

        Rectangle {
            anchors.fill: parent
            radius: 18
            visible: root.bgStyleMode !== 0 && lyricsModel.count > 0
            color: root.bgStyleMode === 1 ? "#360A0A12" : "#22000000"
            border.width: root.bgStyleMode === 1 ? 1 : 0
            border.color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.25)
        }

        Rectangle {
            id: emptyPill
            anchors.centerIn: parent
            width: emptyRow.implicitWidth + 32
            height: 36
            radius: 18
            color: "#380B0B14"
            border.width: 1
            border.color: "#22FFFFFF"
            opacity: (lyricsModel.count === 0 && (root.isSearching || root.notFound || root.showEmptyState)) ? 1.0 : 0.0
            visible: !root.inPanel && opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            Row {
                id: emptyRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: root.isSearching ? "⏳" : (root.notFound ? "∅" : "♪")
                    color: Kirigami.Theme.highlightColor
                    font.pixelSize: 13
                    font.bold: true
                }

                Text {
                    text: {
                        if (root.isSearching) return "Searching lyrics...";
                        if (root.notFound) return "Lyrics not available for this track";
                        return "Play a song to view synced lyrics";
                    }
                    color: "#CBD5E1"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    font.letterSpacing: 0.25
                }
            }
        }

        Rectangle {
            id: sectionBadge
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: 4
            width: badgeLabel.implicitWidth + 20
            height: 20
            radius: 10
            color: "#440B0B14"
            border.width: 1
            border.color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.45)
            opacity: (lyricsModel.count > 0 && (root.isInstrumentalGap || root.currentSection !== "")) ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 220 } }

            Text {
                id: badgeLabel
                anchors.centerIn: parent
                text: root.isInstrumentalGap ? "♪  INSTRUMENTAL" : ("♪  " + root.currentSection)
                color: "#E2E8F0"
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 1.2
            }
        }

        ListView {
            id: lyricsList
            anchors.top: sectionBadge.bottom
            anchors.topMargin: 4
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: hoverHud.top
            anchors.bottomMargin: 4
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            interactive: false
            clip: true
            spacing: root.verseSpacing

            model: lyricsModel
            currentIndex: root.currentIndex

            onCurrentIndexChanged: {
                if (currentIndex >= 0 && currentIndex < lyricsModel.count) {
                    lyricsList.positionViewAtIndex(currentIndex, ListView.Center);
                }
            }

            Behavior on contentY {
                NumberAnimation { duration: 340; easing.type: Easing.OutCubic }
            }

            delegate: Item {
                id: rowDelegate
                width: lyricsList.width
                height: lineText.implicitHeight + 8

                readonly property bool isCurrent: index === root.currentIndex
                readonly property bool isPast: index < root.currentIndex
                readonly property int distance: Math.abs(index - root.currentIndex)

                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    radius: 8
                    color: "#22FFFFFF"
                    opacity: rowMouse.containsMouse ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                }

                Text {
                    anchors.centerIn: lineText
                    anchors.verticalCenterOffset: 1.5
                    width: lineText.width
                    text: model.text
                    textFormat: Text.PlainText
                    font: lineText.font
                    color: "#B8000000"
                    horizontalAlignment: root.resolvedAlignment
                    wrapMode: Text.WordWrap
                    opacity: lineText.opacity * 0.9
                }

                Text {
                    id: lineText
                    anchors.centerIn: parent
                    width: parent.width
                    text: isCurrent ? root.buildHighlightedHtml(model.text, root.lineProgress) : model.text
                    textFormat: isCurrent ? Text.RichText : Text.PlainText
                    color: isCurrent ? root.activeTextColor : "#E2E8F0"
                    font.pixelSize: isCurrent ? root.baseFontSize : Math.max(12, root.baseFontSize - 5)
                    font.weight: isCurrent ? Font.Bold : Font.Medium
                    font.letterSpacing: isCurrent ? 0.35 : 0.15
                    horizontalAlignment: root.resolvedAlignment
                    wrapMode: Text.WordWrap

                    opacity: {
                        if (rowMouse.containsMouse && !isCurrent) return 0.92;
                        if (root.isInstrumentalGap && isCurrent) return 0.35;
                        if (isCurrent) return 1.0;
                        if (isPast) return distance === 1 ? 0.22 : 0.0;
                        if (distance === 1) return 0.58;
                        if (distance === 2) return 0.32;
                        return 0.0;
                    }

                    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on font.pixelSize { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.seekToSeconds(model.time)
                }
            }
        }

        Rectangle {
            id: hoverHud
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottomMargin: 2
            width: hudRow.implicitWidth + 18
            height: 24
            radius: 12
            color: "#660B0B14"
            border.width: 1
            border.color: "#33FFFFFF"
            opacity: (widgetHover.hovered && lyricsModel.count > 0) ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 180 } }

            Row {
                id: hudRow
                anchors.centerIn: parent
                spacing: 10

                Text {
                    text: "-0.5s"
                    color: "#CBD5E1"
                    font.pixelSize: 11
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.timeOffsetSec -= 0.5
                    }
                }

                Text {
                    text: (root.timeOffsetSec >= 0 ? "+" : "") + root.timeOffsetSec.toFixed(1) + "s"
                    color: root.timeOffsetSec === 0 ? "#94A3B8" : "#A7F3D0"
                    font.pixelSize: 11
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.timeOffsetSec = 0.0
                    }
                }

                Text {
                    text: "+0.5s"
                    color: "#CBD5E1"
                    font.pixelSize: 11
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.timeOffsetSec += 0.5
                    }
                }

                Text {
                    text: "↻"
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (player && player.track) {
                                root.fetchLyrics(player.track, player.artist || "", true);
                            }
                        }
                    }
                }
            }
        }
    }
}
