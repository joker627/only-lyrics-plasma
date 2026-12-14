import QtCore
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    readonly property bool inPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property bool isVerticalPanel: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    preferredRepresentation: inPanel ? compactRepresentation : fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    property int currentIndex: -1
    property real lineProgress: 0.0
    property real currentPosSec: 0.0
    property string lastTrackKey: ""
    property bool isSearching: false
    property bool notFound: false
    property bool isTrackInstrumental: false
    property bool isInstrumentalGap: false
    property bool isSyncedLyrics: true
    property bool splitFromTitle: false
    property string currentSection: ""
    property real timeOffsetSec: 0.0

    property real lastMprisPos: -1
    property real localElapsed: 0
    property double lastSyncWallMs: 0
    property bool wasPlaying: false
    property string settledRawKey: ""
    property string currentCacheSlug: ""
    property string pendingTitle: ""
    property int searchGeneration: 0
    property var activeXhr: null
    property var pendingCacheRequests: ({})
    property var stalePlainFallback: null

    property bool userScrolling: false
    property int playerCount: 0
    property var candidateResults: []
    property int candidateIndex: 0

    readonly property int panelBoxWidth: Plasmoid.configuration.panelWidth || 260
    readonly property int baseFontSize: Plasmoid.configuration.fontSize || 20
    readonly property int verseSpacing: Plasmoid.configuration.lineSpacing || 10
    readonly property int textAlignMode: Plasmoid.configuration.textAlign !== undefined ? Plasmoid.configuration.textAlign : 1
    readonly property int bgStyleMode: Plasmoid.configuration.bgStyle !== undefined ? Plasmoid.configuration.bgStyle : 0
    readonly property bool wordHighlightEnabled: Plasmoid.configuration.wordHighlight !== undefined ? Plasmoid.configuration.wordHighlight : true
    readonly property bool showInstrumentalDots: Plasmoid.configuration.showInstrumental !== undefined ? Plasmoid.configuration.showInstrumental : true
    readonly property bool showEmptyState: Plasmoid.configuration.showEmptyState !== undefined ? Plasmoid.configuration.showEmptyState : true
    readonly property bool marqueePanelEnabled: Plasmoid.configuration.marqueePanel !== undefined ? Plasmoid.configuration.marqueePanel : true
    readonly property int cachePlainTtlHours: Plasmoid.configuration.cachePlainTtlHours !== undefined ? Plasmoid.configuration.cachePlainTtlHours : 24

    readonly property color activeTextColor: Plasmoid.configuration.useSystemAccent
        ? Kirigami.Theme.highlightColor
        : (Plasmoid.configuration.customColor || "#FFFFFF")
    readonly property color baseInactiveColor: bgStyleMode === 0 ? Kirigami.Theme.textColor : "#E2E8F0"
    readonly property color unlitWordColor: bgStyleMode === 0
        ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.42)
        : Qt.rgba(248 / 255, 250 / 255, 252 / 255, 0.42)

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
        onRowsInserted: root.syncPlayerCount()
        onRowsRemoved: root.syncPlayerCount()
        onModelReset: root.syncPlayerCount()
        Component.onCompleted: root.syncPlayerCount()
    }

    function syncPlayerCount() {
        root.playerCount = mprisModel.rowCount();
    }

    function cycleMprisPlayer() {
        const count = mprisModel.rowCount();
        if (count <= 1) return;
        mprisModel.currentIndex = (mprisModel.currentIndex + 1) % count;
        root.lastTrackKey = "";
    }

    property bool ctlPlaying: false
    property string ctlTrack: ""
    property string ctlArtist: ""
    property real ctlPositionSec: 0.0
    property real ctlLengthMicros: 0.0

    readonly property var player: mprisModel.currentPlayer
    readonly property bool hasMprisPlayer: !!(player && player.track && player.track.length > 0)
    readonly property string activeTrack: hasMprisPlayer ? player.track : ctlTrack
    readonly property string activeArtist: hasMprisPlayer ? (player.artist || "") : ctlArtist
    readonly property string activeAlbum: hasMprisPlayer ? (player.album || "") : ""
    readonly property string activePlayerLabel: hasMprisPlayer ? (player.identity || "MPRIS") : (ctlTrack ? "playerctl" : "")
    readonly property real activeDurationMicros: (hasMprisPlayer && player.length > 0) ? player.length : ctlLengthMicros
    readonly property real playbackRate: (hasMprisPlayer && player.rate > 0) ? player.rate : 1.0
    readonly property bool isPlaying: hasMprisPlayer
        ? (player.playbackStatus === Mpris.PlaybackStatus.Playing)
        : ctlPlaying

    Connections {
        target: root.player
        enabled: root.hasMprisPlayer
        function onPositionChanged() {
            if (lyricsModel.count > 0 && root.hasMprisPlayer) {
                const posSec = (root.player.position || 0) / 1000000.0;
                root.lastMprisPos = posSec;
                root.localElapsed = posSec;
                root.lastSyncWallMs = Date.now();
            }
        }
    }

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
                    if (parts.length >= 5) {
                        const lenVal = parseFloat(parts[4].trim());
                        root.ctlLengthMicros = !isNaN(lenVal) ? lenVal : 0.0;
                    }
                }
            } else {
                root.ctlPlaying = false;
                root.ctlTrack = "";
                root.ctlArtist = "";
                root.ctlPositionSec = 0.0;
                root.ctlLengthMicros = 0.0;
            }
            disconnectSource(sourceName);
        }
    }

    Timer {
        interval: root.ctlPlaying ? 900 : 2500
        running: !root.hasMprisPlayer
        repeat: true
        triggeredOnStart: true
        onTriggered: ctlSource.connectSource("playerctl metadata --format '{{status}}|||{{title}}|||{{artist}}|||{{position}}|||{{mpris:length}}' 2>/dev/null")
    }

    Timer {
        id: searchTimeoutTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (root.isSearching) {
                root.abortActiveXhr();
                root.searchGeneration += 1;
                root.isSearching = false;
                if (!root.restoreStaleFallback()) {
                    if (lyricsModel.count === 0) {
                        root.notFound = true;
                    }
                }
            }
        }
    }

    Timer {
        id: manualScrollResetTimer
        interval: 3500
        repeat: false
        onTriggered: root.userScrolling = false
    }

    Timer {
        id: trackSettleTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (root.activeTrack) {
                root.fetchLyrics(root.activeTrack, root.activeArtist, false);
            }
        }
    }

    Timer {
        id: offsetPersistTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.currentCacheSlug && root.isSyncedLyrics && lyricsModel.count > 0) {
                root.saveToLocalCache(root.currentCacheSlug);
            }
        }
    }

    Plasma5Support.DataSource {
        id: seekExec
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName) { disconnectSource(sourceName); }
    }

    Plasma5Support.DataSource {
        id: cacheExec
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            const stdout = (data["stdout"] || "").trim();
            disconnectSource(sourceName);

            const tagIdx = sourceName.indexOf("__CACHE_READ__");
            if (tagIdx === -1) return;

            const gen = parseInt(sourceName.substring(tagIdx + 14), 10);
            const req = root.pendingCacheRequests[gen];
            delete root.pendingCacheRequests[gen];

            if (!req || gen !== root.searchGeneration) return;

            if (stdout.indexOf("__LOCAL_LRC__\n") === 0) {
                const lrcBody = stdout.substring("__LOCAL_LRC__\n".length);
                root.loadLRCIntoModel(lrcBody, null);
                if (lyricsModel.count > 0) {
                    root.currentIndex = 0;
                    root.isSyncedLyrics = true;
                    root.isSearching = false;
                    root.notFound = false;
                    searchTimeoutTimer.stop();
                    return;
                }
            }

            if (stdout !== "__MISS__" && stdout.charAt(0) === "{") {
                try {
                    const cached = JSON.parse(stdout);
                    if (cached && Array.isArray(cached.lines) && cached.lines.length > 0) {
                        const synced = cached.synced !== undefined ? !!cached.synced : true;
                        const ageMs = cached.cachedAt ? (Date.now() - cached.cachedAt) : 0;
                        const ttlMs = root.cachePlainTtlHours * 3600 * 1000;
                        const plainExpired = !synced && root.cachePlainTtlHours > 0 && ageMs > ttlMs;

                        if (plainExpired) {
                            root.stalePlainFallback = cached;
                        } else {
                            root.applyCachedPayload(cached);
                            return;
                        }
                    }
                } catch (e) {}
            }

            root.fetchFromNetwork(req.artist, req.title, req.slug, gen);
        }
    }

    function fixMojibake(str) {
        if (!str || !/Ã[\x80-\xBF]/.test(str)) return str;
        try {
            return decodeURIComponent(escape(str));
        } catch (e) {
            return str;
        }
    }

    function applyCachedPayload(cached) {
        lyricsModel.clear();
        for (let i = 0; i < cached.lines.length; i++) {
            const line = cached.lines[i];
            lyricsModel.append({
                time: line.time,
                text: fixMojibake(line.text || ""),
                section: fixMojibake(line.section || ""),
                wordsJson: fixMojibake(line.wordsJson || "")
            });
        }
        root.candidateResults = [];
        root.candidateIndex = 0;
        root.isTrackInstrumental = false;
        root.isSyncedLyrics = cached.synced !== undefined ? !!cached.synced : true;
        root.timeOffsetSec = typeof cached.timeOffsetSec === "number" ? cached.timeOffsetSec : 0.0;
        root.currentIndex = 0;
        root.isSearching = false;
        root.notFound = false;
        searchTimeoutTimer.stop();
    }

    function restoreStaleFallback() {
        if (root.stalePlainFallback) {
            const cached = root.stalePlainFallback;
            root.stalePlainFallback = null;
            root.applyCachedPayload(cached);
            return true;
        }
        return false;
    }

    function abortActiveXhr() {
        if (root.activeXhr) {
            try { root.activeXhr.abort(); } catch (e) {}
            root.activeXhr = null;
        }
    }

    function slugifyTrack(artist, title) {
        const raw = (artist + "_" + title).toLowerCase();
        return raw.replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "").substring(0, 96) || "unknown_track";
    }

    function utf8ToBase64(str) {
        const encoded = encodeURIComponent(str);
        let bytes = [];
        for (let i = 0; i < encoded.length; i++) {
            if (encoded[i] === "%") {
                bytes.push(parseInt(encoded.substr(i + 1, 2), 16));
                i += 2;
            } else {
                bytes.push(encoded.charCodeAt(i));
            }
        }
        return Qt.btoa(new Uint8Array(bytes).buffer);
    }

    function saveToLocalCache(slug) {
        if (!slug || lyricsModel.count === 0) return;
        let arr = [];
        for (let i = 0; i < lyricsModel.count; i++) {
            const item = lyricsModel.get(i);
            let entry = { time: item.time, text: item.text };
            if (item.section) entry.section = item.section;
            if (item.wordsJson) entry.wordsJson = item.wordsJson;
            arr.push(entry);
        }
        const payload = {
            cachedAt: Date.now(),
            synced: root.isSyncedLyrics,
            timeOffsetSec: Number(root.timeOffsetSec.toFixed(2)),
            lines: arr
        };
        const jsonStr = JSON.stringify(payload);
        const b64 = utf8ToBase64(jsonStr);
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
            .replace(/\[Audio.*?\]/gi, "")
            .replace(/\(Video.*?\)/gi, "")
            .replace(/\[Video.*?\]/gi, "")
            .replace(/\(Sub.*?\)/gi, "")
            .replace(/\[Sub.*?\]/gi, "")
            .replace(/\(Traduc.*?\)/gi, "")
            .replace(/\[Traduc.*?\]/gi, "")
            .replace(/\(Espa[nñ]ol.*?\)/gi, "")
            .replace(/\[Espa[nñ]ol.*?\]/gi, "")
            .replace(/\(English.*?\)/gi, "")
            .replace(/\[English.*?\]/gi, "")
            .replace(/\(Visualizer.*?\)/gi, "")
            .replace(/\[Visualizer.*?\]/gi, "")
            .replace(/\s*[-–—|\/]\s*(traducid[oa]|traducci[oó]n|subtitulad[oa]|sub\.?\s*espa[nñ]ol|espa[nñ]ol|letra|lyrics).*$/gi, "")
            .replace(/\|.*/g, "")
            .replace(/\s*\b(?:ft|feat|featuring)\.?\s+.*$/gi, "")
            .replace(/ - Topic$/i, "")
            .replace(/\s{2,}/g, " ")
            .trim();
    }

    function detectSectionTag(rawText) {
        const tagMatch = rawText.match(/^[\[\(](Coro|Chorus|Estribillo|Pre-Coro|Pre-Chorus|Verso\s*\d*|Verse\s*\d*|Puente|Bridge|Intro|Outro|Instrumental|Solo)[\]\)]$/i);
        return tagMatch ? tagMatch[1].toUpperCase() : "";
    }

    function parseEnhancedWords(rawBody, lineStartSec) {
        const tokenRegex = /<(\d{1,3}):(\d{2})(?:\.(\d{1,3}))?>([^<]*)/g;
        let match;
        let tokens = [];
        while ((match = tokenRegex.exec(rawBody)) !== null) {
            const min = parseInt(match[1], 10);
            const sec = parseInt(match[2], 10);
            const msStr = (match[3] || "0").padEnd(3, "0").substring(0, 3);
            const tSec = min * 60 + sec + parseInt(msStr, 10) / 1000.0;
            const chunk = match[4];
            if (chunk.length > 0) {
                tokens.push({ time: tSec, text: chunk });
            }
        }
        return tokens;
    }

    function loadLRCIntoModel(lrcText, cacheSlug) {
        lyricsModel.clear();
        if (!lrcText) return;
        const rawLines = lrcText.replace(/\r/g, "").split("\n");
        const lineTagRegex = /^\[(\d{1,3}):(\d{2})(?:\.(\d{1,3}))?\]/;
        let parsed = [];
        let activeTag = "";
        let lrcOffsetMs = 0;

        for (let i = 0; i < rawLines.length; i++) {
            let rest = rawLines[i].trim();
            const offsetMatch = rest.match(/^\[offset:\s*([+-]?\d+)\s*\]$/i);
            if (offsetMatch) {
                lrcOffsetMs = parseInt(offsetMatch[1], 10) || 0;
                continue;
            }
            let timestamps = [];

            while (true) {
                const m = rest.match(lineTagRegex);
                if (!m) break;
                const min = parseInt(m[1], 10);
                const sec = parseInt(m[2], 10);
                const msStr = (m[3] || "0").padEnd(3, "0").substring(0, 3);
                timestamps.push(min * 60 + sec + parseInt(msStr, 10) / 1000.0);
                rest = rest.substring(m[0].length);
            }

            if (timestamps.length === 0) continue;

            const hasWordTags = /<\d{1,3}:\d{2}(?:\.\d{1,3})?>/.test(rest);
            const cleanLine = rest.replace(/<\d{1,3}:\d{2}(?:\.\d{1,3})?>/g, "").replace(/\s{2,}/g, " ").trim();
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

            if (lyricBody.length === 0) continue;

            for (let t = 0; t < timestamps.length; t++) {
                const timeSec = timestamps[t];
                let wordsJson = "";
                if (hasWordTags && timestamps.length === 1) {
                    const tokens = parseEnhancedWords(rest, timeSec);
                    if (tokens.length > 0) {
                        wordsJson = JSON.stringify(tokens);
                    }
                }
                parsed.push({
                    time: timeSec,
                    text: lyricBody,
                    section: inlineTag,
                    wordsJson: wordsJson
                });
            }
        }

        if (lrcOffsetMs !== 0) {
            const shiftSec = lrcOffsetMs / 1000.0;
            for (let i = 0; i < parsed.length; i++) {
                parsed[i].time = Math.max(0.0, parsed[i].time - shiftSec);
                if (parsed[i].wordsJson) {
                    try {
                        let toks = JSON.parse(parsed[i].wordsJson);
                        for (let k = 0; k < toks.length; k++) {
                            toks[k].time = Math.max(0.0, toks[k].time - shiftSec);
                        }
                        parsed[i].wordsJson = JSON.stringify(toks);
                    } catch (e) {}
                }
            }
        }

        parsed.sort(function(a, b) { return a.time - b.time; });

        let lastTime = -1;
        for (let i = 0; i < parsed.length; i++) {
            if (Math.abs(parsed[i].time - lastTime) > 0.04) {
                lyricsModel.append(parsed[i]);
                lastTime = parsed[i].time;
            }
        }

        root.isSyncedLyrics = lyricsModel.count > 0;
        if (lyricsModel.count > 0 && cacheSlug) {
            saveToLocalCache(cacheSlug);
        }
    }

    function loadPlainIntoModel(plainText, cacheSlug) {
        lyricsModel.clear();
        if (!plainText) return;
        const rawLines = plainText.replace(/\r/g, "").split("\n").filter(function(l) { return l.trim().length > 0; });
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

        const durSec = (root.activeDurationMicros > 0)
            ? (root.activeDurationMicros / 1000000.0)
            : (filtered.length * 3.5);
        const step = durSec / Math.max(filtered.length, 1);

        for (let i = 0; i < filtered.length; i++) {
            lyricsModel.append({
                time: i * step,
                text: filtered[i].text,
                section: filtered[i].section,
                wordsJson: ""
            });
        }
        root.isSyncedLyrics = false;
        if (lyricsModel.count > 0 && cacheSlug) {
            saveToLocalCache(cacheSlug);
        }
    }

    function escapeHtml(str) {
        return str.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    function buildHighlightedHtml(rawText, wordsJson, progress, posSec) {
        if (!rawText) return "";
        const activeHex = root.activeTextColor.toString();
        const inactiveHex = root.unlitWordColor.toString();

        if (!root.wordHighlightEnabled || !root.isSyncedLyrics) {
            return "<font color=\"" + activeHex + "\">" + escapeHtml(rawText) + "</font>";
        }

        if (wordsJson && wordsJson.length > 0) {
            try {
                const tokens = JSON.parse(wordsJson);
                if (Array.isArray(tokens) && tokens.length > 0) {
                    let parts = [];
                    for (let i = 0; i < tokens.length; i++) {
                        const tok = tokens[i];
                        const safe = escapeHtml(tok.text);
                        if (posSec >= tok.time) {
                            parts.push("<font color=\"" + activeHex + "\">" + safe + "</font>");
                        } else {
                            parts.push("<font color=\"" + inactiveHex + "\">" + safe + "</font>");
                        }
                    }
                    return parts.join("");
                }
            } catch (e) {}
        }

        const words = rawText.split(/\s+/);
        if (words.length === 0) return "";

        let totalChars = 0;
        for (let i = 0; i < words.length; i++) totalChars += words[i].length;
        const targetChars = Math.max(1, progress * Math.max(1, totalChars));

        let acc = 0;
        let parts = [];
        for (let i = 0; i < words.length; i++) {
            const safe = escapeHtml(words[i]);
            const lit = (i === 0) || (acc < targetChars);
            acc += words[i].length;
            parts.push("<font color=\"" + (lit ? activeHex : inactiveHex) + "\">" + safe + "</font>");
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
        if (!root.activeTrack) return;
        const adjusted = Math.max(0, targetSec - root.timeOffsetSec);
        const targetMicros = Math.round(adjusted * 1000000);

        if (root.hasMprisPlayer && player) {
            if (player.canSeek) {
                try {
                    player.position = targetMicros;
                } catch (e) {
                    const currentMicros = player.position || 0;
                    player.Seek(targetMicros - currentMicros);
                }
            }
        } else {
            seekExec.connectSource("playerctl position " + adjusted.toFixed(2) + " 2>/dev/null");
        }

        root.localElapsed = adjusted;
        root.lastMprisPos = adjusted;
        root.lastSyncWallMs = Date.now();
        root.userScrolling = false;
    }

    function finishNetworkSuccess(gen) {
        if (gen !== root.searchGeneration) return;
        root.activeXhr = null;
        root.stalePlainFallback = null;
        root.currentIndex = 0;
        root.isSearching = false;
        root.notFound = false;
        searchTimeoutTimer.stop();
    }

    function finishNetworkFailure(gen) {
        if (gen !== root.searchGeneration) return;
        root.activeXhr = null;
        root.isSearching = false;
        searchTimeoutTimer.stop();
        if (!root.restoreStaleFallback()) {
            root.notFound = true;
        }
    }

    function fetchFallbackLyrics(artist, title, cacheSlug, gen) {
        if (gen !== root.searchGeneration) return;
        if (!artist || !title) {
            finishNetworkFailure(gen);
            return;
        }
        const xhr2 = new XMLHttpRequest();
        xhr2.timeout = 4500;
        root.activeXhr = xhr2;
        const url2 = "https://api.lyrics.ovh/v1/" + encodeURIComponent(artist) + "/" + encodeURIComponent(title);
        xhr2.open("GET", url2);
        xhr2.onreadystatechange = function() {
            if (xhr2.readyState === XMLHttpRequest.DONE) {
                if (gen !== root.searchGeneration) return;
                if (xhr2.status === 200) {
                    try {
                        const data = JSON.parse(xhr2.responseText);
                        if (data && data.lyrics) {
                            loadPlainIntoModel(data.lyrics, cacheSlug);
                            if (lyricsModel.count > 0) {
                                finishNetworkSuccess(gen);
                                return;
                            }
                        }
                    } catch (e) {}
                }
                finishNetworkFailure(gen);
            }
        };
        xhr2.send();
    }

    function normalizeForMatch(str) {
        if (!str) return "";
        return str
            .toLowerCase()
            .normalize("NFD")
            .replace(/[\u0300-\u036f]/g, "")
            .replace(/[^a-z0-9\s]/g, " ")
            .replace(/\s{2,}/g, " ")
            .trim();
    }

    function scoreLrclibCandidate(r, artist, title, durSec) {
        if (!r || r.instrumental) return -999;
        if (!r.syncedLyrics && !r.plainLyrics) return -999;

        const normTitle = normalizeForMatch(title);
        const normArtist = normalizeForMatch(artist);
        const normAlbum = normalizeForMatch(root.activeAlbum);
        const candTitle = normalizeForMatch(r.trackName || r.name || "");
        const candArtist = normalizeForMatch(r.artistName || "");
        const candAlbum = normalizeForMatch(r.albumName || "");

        let score = 0;

        if (normTitle && candTitle) {
            if (candTitle === normTitle) {
                score += 50;
            } else if (candTitle.indexOf(normTitle) !== -1 || normTitle.indexOf(candTitle) !== -1) {
                score += 18;
            } else {
                score -= 75;
            }
        }

        if (normArtist && candArtist) {
            if (candArtist === normArtist) {
                score += 55;
            } else if (candArtist.indexOf(normArtist) !== -1 || normArtist.indexOf(candArtist) !== -1) {
                score += 32;
            } else {
                const stopWords = { "the": 1, "los": 1, "las": 1, "del": 1, "con": 1, "and": 1, "feat": 1, "official": 1, "oficial": 1, "music": 1, "vevo": 1, "records": 1 };
                const artistTokens = normArtist.split(" ").filter(function(t) { return t.length > 2 && !stopWords[t]; });
                let matched = 0;
                for (let k = 0; k < artistTokens.length; k++) {
                    if (candArtist.indexOf(artistTokens[k]) !== -1) matched += 1;
                }
                if (artistTokens.length > 0 && matched > 0) {
                    score += Math.round((matched / artistTokens.length) * 38);
                } else {
                    score -= 65;
                }
            }
        }

        if (normAlbum && candAlbum) {
            if (candAlbum === normAlbum) score += 28;
            else if (candAlbum.indexOf(normAlbum) !== -1 || normAlbum.indexOf(candAlbum) !== -1) score += 14;
        }

        if (durSec > 0 && r.duration > 0) {
            const diff = Math.abs(r.duration - durSec);
            if (diff <= 3) score += 45;
            else if (diff <= 8) score += 25;
            else if (diff <= 15) score += 5;
            else if (diff > 25) score -= 55;
        }

        const variantRe = /\b(traducid[oa]|traduccion|translated|translation|subtitulad[oa]|spanish ver|english ver|castellano|espanol|romanized|parodia|parody|adaptacion|adapted|tributo|tribute|karaoke|instrumental|cover|acustico|acoustic|en vivo|live|remix|bootleg|mashup|nightcore|sped up|slowed|reverb|version|ver)\b/;
        const userQueryNorm = normTitle + " " + normArtist + " " + normAlbum;
        const candMetaNorm = candTitle + " " + candArtist + " " + candAlbum;
        const candMatch = candMetaNorm.match(variantRe);
        if (candMatch && userQueryNorm.indexOf(candMatch[1]) === -1) {
            score -= 85;
        }

        const sampleBody = normalizeForMatch((r.syncedLyrics || r.plainLyrics || "").substring(0, 180));
        if (/\b(traduccion|translated by|lyrics translated|parodia|adaptacion)\b/.test(sampleBody)) {
            score -= 70;
        }

        score += r.syncedLyrics ? 15 : 5;
        return score;
    }

    function rankLrclibResults(results, artist, title, durSec) {
        if (!Array.isArray(results) || results.length === 0) return [];
        const normTitle = normalizeForMatch(title);
        const normArtist = normalizeForMatch(artist);

        for (let i = 0; i < results.length; i++) {
            const r = results[i];
            if (r && r.instrumental && !r.syncedLyrics && !r.plainLyrics) {
                const ct = normalizeForMatch(r.trackName || r.name || "");
                const ca = normalizeForMatch(r.artistName || "");
                const durOk = (durSec <= 0 || !r.duration || Math.abs(r.duration - durSec) <= 8);
                if (ct === normTitle && (!normArtist || ca === normArtist) && durOk) {
                    root.isTrackInstrumental = true;
                    return [];
                }
            }
        }

        let scored = [];
        for (let i = 0; i < results.length; i++) {
            const r = results[i];
            if (!normArtist && (durSec <= 0 || !r.duration || Math.abs(r.duration - durSec) > 8)) {
                continue;
            }
            const s = scoreLrclibCandidate(r, artist, title, durSec);
            if (s >= 60) {
                scored.push({ score: s, item: r });
            }
        }
        scored.sort(function(a, b) { return b.score - a.score; });
        return scored.slice(0, 6).map(function(entry) { return entry.item; });
    }

    function pickBestLrclibResult(results, artist, title, durSec) {
        const ranked = rankLrclibResults(results, artist, title, durSec);
        if (ranked.length === 0) return null;
        root.candidateResults = ranked;
        root.candidateIndex = 0;
        return ranked[0];
    }

    function cycleLyricsCandidate() {
        if (!root.candidateResults || root.candidateResults.length <= 1) return;
        const nextIdx = (root.candidateIndex + 1) % root.candidateResults.length;
        root.candidateIndex = nextIdx;
        const cand = root.candidateResults[nextIdx];
        root.timeOffsetSec = 0.0;
        if (cand.syncedLyrics) {
            loadLRCIntoModel(cand.syncedLyrics, root.currentCacheSlug);
        } else if (cand.plainLyrics) {
            loadPlainIntoModel(cand.plainLyrics, root.currentCacheSlug);
        }
        root.currentIndex = 0;
    }

    function applyLrclibRecord(best, cacheSlug, gen) {
        if (!best) return false;
        if (best.syncedLyrics) {
            loadLRCIntoModel(best.syncedLyrics, cacheSlug);
            if (lyricsModel.count > 0) { finishNetworkSuccess(gen); return true; }
        } else if (best.plainLyrics) {
            loadPlainIntoModel(best.plainLyrics, cacheSlug);
            if (lyricsModel.count > 0) { finishNetworkSuccess(gen); return true; }
        }
        return false;
    }

    function fetchFromNetwork(artist, title, cacheSlug, gen, forceRefresh) {
        if (gen !== root.searchGeneration) return;
        const durSec = Math.round(root.activeDurationMicros / 1000000);
        if (!forceRefresh && artist && title && durSec > 0) {
            const xExact = new XMLHttpRequest();
            xExact.timeout = 4500;
            root.activeXhr = xExact;
            const uExact = "https://lrclib.net/api/get?artist_name=" + encodeURIComponent(artist) + "&track_name=" + encodeURIComponent(title) + "&duration=" + durSec;
            xExact.open("GET", uExact);
            xExact.onreadystatechange = function() {
                if (xExact.readyState === XMLHttpRequest.DONE) {
                    if (gen !== root.searchGeneration) return;
                    if (xExact.status === 200) {
                        try {
                            const best = JSON.parse(xExact.responseText);
                            if (best && best.instrumental && !best.syncedLyrics && !best.plainLyrics) {
                                root.isTrackInstrumental = true;
                                finishNetworkFailure(gen);
                                return;
                            }
                            if (best && scoreLrclibCandidate(best, artist, title, durSec) >= 60) {
                                root.candidateResults = [best];
                                root.candidateIndex = 0;
                                if (applyLrclibRecord(best, cacheSlug, gen)) return;
                            }
                        } catch (e) {}
                    }
                    fetchStructuredSearch(artist, title, cacheSlug, gen, durSec);
                }
            };
            xExact.send();
            return;
        }
        if (artist && title) {
            fetchStructuredSearch(artist, title, cacheSlug, gen, durSec);
        } else {
            fetchSearchFallback(artist, title, cacheSlug, gen, durSec);
        }
    }

    function fetchStructuredSearch(artist, title, cacheSlug, gen, durSec) {
        if (gen !== root.searchGeneration) return;
        const xhr = new XMLHttpRequest();
        xhr.timeout = 4500;
        root.activeXhr = xhr;
        const url = "https://lrclib.net/api/search?track_name=" + encodeURIComponent(title) + "&artist_name=" + encodeURIComponent(artist);
        xhr.open("GET", url);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (gen !== root.searchGeneration) return;
                if (xhr.status === 200) {
                    try {
                        const results = JSON.parse(xhr.responseText);
                        const best = pickBestLrclibResult(results, artist, title, durSec);
                        if (applyLrclibRecord(best, cacheSlug, gen)) return;
                        if (root.isTrackInstrumental) {
                            finishNetworkFailure(gen);
                            return;
                        }
                    } catch (e) {}
                }
                fetchSearchFallback(artist, title, cacheSlug, gen, durSec);
            }
        };
        xhr.send();
    }

    function fetchSearchFallback(artist, title, cacheSlug, gen, durSec) {
        if (gen !== root.searchGeneration) return;
        const xhr = new XMLHttpRequest();
        xhr.timeout = 4500;
        root.activeXhr = xhr;
        const query = encodeURIComponent((artist ? artist + " " : "") + title);
        const url = "https://lrclib.net/api/search?q=" + query;

        xhr.open("GET", url);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (gen !== root.searchGeneration) return;
                if (xhr.status === 200) {
                    try {
                        const results = JSON.parse(xhr.responseText);
                        let best = pickBestLrclibResult(results, artist, title, durSec);
                        if (!best && root.splitFromTitle && artist && title) {
                            best = pickBestLrclibResult(results, title, artist, durSec);
                        }
                        if (applyLrclibRecord(best, cacheSlug, gen)) return;
                        if (root.isTrackInstrumental) {
                            finishNetworkFailure(gen);
                            return;
                        }
                    } catch (e) {}
                }
                fetchFallbackLyrics(artist, title, cacheSlug, gen);
            }
        };
        xhr.send();
    }

    function fetchLyrics(rawTitle, rawArtist, forceRefresh) {
        let title = cleanMetadata(rawTitle);
        let artist = cleanMetadata(rawArtist);

        let didSplit = false;
        const lowerArtist = artist.toLowerCase();
        if ((!artist || lowerArtist.indexOf("youtube") !== -1 || lowerArtist.indexOf("brave") !== -1 ||
             lowerArtist.indexOf("firefox") !== -1 || lowerArtist.indexOf("chrome") !== -1 ||
             lowerArtist.indexOf("chromium") !== -1) && title.indexOf(" - ") !== -1) {
            const parts = title.split(" - ");
            artist = parts[0].trim();
            title = parts.slice(1).join(" - ").trim();
            didSplit = true;
        }

        if (!title) {
            lyricsModel.clear();
            currentIndex = -1;
            isSearching = false;
            notFound = false;
            isTrackInstrumental = false;
            pendingTitle = "";
            return;
        }

        const trackKey = artist + " - " + title;
        if (!forceRefresh && trackKey === lastTrackKey) return;

        lastTrackKey = trackKey;
        root.splitFromTitle = didSplit;
        root.abortActiveXhr();
        root.searchGeneration += 1;
        const currentGen = root.searchGeneration;

        lyricsModel.clear();
        currentIndex = -1;
        lineProgress = 0.0;
        currentPosSec = 0.0;
        isInstrumentalGap = false;
        isTrackInstrumental = false;
        isSyncedLyrics = true;
        currentSection = "";
        timeOffsetSec = 0.0;
        lastMprisPos = -1;
        localElapsed = 0;
        lastSyncWallMs = 0;
        userScrolling = false;
        candidateResults = [];
        candidateIndex = 0;
        stalePlainFallback = null;
        notFound = false;
        isSearching = true;
        searchTimeoutTimer.restart();

        const slug = slugifyTrack(artist, title);
        root.currentCacheSlug = slug;
        root.pendingTitle = title;

        if (!forceRefresh) {
            root.pendingCacheRequests[currentGen] = { artist: artist, title: title, slug: slug };
            const readCmd =
                "sh -c '" +
                "url=$(playerctl metadata --format \"{{xesam:url}}\" 2>/dev/null || true); " +
                "case \"$url\" in file://*) " +
                "p=$(printf \"%b\" \"$(printf \"%s\" \"${url#file://}\" | sed \"s/%/\\\\x/g\")\"); " +
                "lrc=\"${p%.*}.lrc\"; " +
                "if [ -f \"$lrc\" ]; then printf \"__LOCAL_LRC__\\n\"; cat \"$lrc\"; exit 0; fi ;; " +
                "esac; " +
                "if [ -f \"$HOME/.cache/only-lyrics/" + slug + ".json\" ]; then cat \"$HOME/.cache/only-lyrics/" + slug + ".json\"; else echo __MISS__; fi" +
                "' # __CACHE_READ__" + currentGen;
            cacheExec.connectSource(readCmd);
        } else {
            fetchFromNetwork(artist, title, slug, currentGen, true);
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
                currentPosSec = 0.0;
                isInstrumentalGap = false;
                currentSection = "";
                lastTrackKey = "";
                settledRawKey = "";
                pendingTitle = "";
                isSearching = false;
                notFound = false;
                isTrackInstrumental = false;
                trackSettleTimer.stop();
                searchTimeoutTimer.stop();
                return;
            }

            if (root.hasMprisPlayer && typeof player.updatePosition === "function") {
                player.updatePosition();
            }

            const rawKey = root.activeArtist + "|||" + root.activeTrack;
            if (rawKey !== root.settledRawKey) {
                root.settledRawKey = rawKey;
                trackSettleTimer.restart();
            }

            if (lyricsModel.count > 0) {
                const now = Date.now();
                const rawPos = root.hasMprisPlayer
                    ? ((player.position || 0) / 1000000.0)
                    : (root.ctlPositionSec / 1000000.0);

                if (root.isPlaying && !root.wasPlaying) {
                    root.lastSyncWallMs = now;
                    root.lastMprisPos = root.localElapsed;
                }
                root.wasPlaying = root.isPlaying;

                if (Math.abs(rawPos - root.lastMprisPos) > 0.02) {
                    root.lastMprisPos = rawPos;
                    root.localElapsed = rawPos;
                    root.lastSyncWallMs = now;
                } else if (root.isPlaying) {
                    if (root.lastSyncWallMs <= 0) root.lastSyncWallMs = now;
                    root.localElapsed = root.lastMprisPos + ((now - root.lastSyncWallMs) / 1000.0) * root.playbackRate;
                }

                const posSec = root.localElapsed + root.timeOffsetSec;
                root.currentPosSec = posSec;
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

                if (root.isSyncedLyrics && root.showInstrumentalDots &&
                    (posSec < lyricsModel.get(0).time - 1.2 || (gap > 7.5 && (posSec - startT) > 6.5))) {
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
        Layout.fillHeight: !root.isVerticalPanel
        Layout.fillWidth: root.isVerticalPanel
        Layout.minimumWidth: root.isVerticalPanel ? 24 : root.panelBoxWidth
        Layout.preferredWidth: root.isVerticalPanel ? 32 : root.panelBoxWidth
        Layout.maximumWidth: root.isVerticalPanel ? 48 : root.panelBoxWidth
        Layout.minimumHeight: root.isVerticalPanel ? 32 : 24
        Layout.preferredHeight: root.isVerticalPanel ? 36 : -1
        clip: true

        readonly property string activeLineText: {
            if (root.isSearching) return i18n("Searching lyrics...");
            if (lyricsModel.count > 0 && root.currentIndex >= 0 && root.currentIndex < lyricsModel.count) {
                return lyricsModel.get(root.currentIndex).text || "♪";
            }
            if (root.pendingTitle) return root.pendingTitle;
            return "Only Lyrics";
        }

        readonly property string tooltipText: {
            if (root.activeTrack) {
                return (root.activeArtist ? (root.activeArtist + " — ") : "") + root.activeTrack;
            }
            return i18n("Only Lyrics");
        }

        RowLayout {
            id: compactRow
            anchors.fill: parent
            anchors.leftMargin: root.isVerticalPanel ? 0 : 8
            anchors.rightMargin: root.isVerticalPanel ? 0 : 8
            spacing: 7

            Text {
                Layout.alignment: Qt.AlignVCenter | (root.isVerticalPanel ? Qt.AlignHCenter : Qt.AlignLeft)
                Layout.fillWidth: root.isVerticalPanel
                horizontalAlignment: Text.AlignHCenter
                text: "♪"
                color: root.activeTextColor
                font.pixelSize: root.isVerticalPanel ? 18 : Math.max(13, Math.round(compactRoot.height * 0.44))
                font.bold: true
            }

            Item {
                id: compactClip
                visible: !root.isVerticalPanel
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                readonly property bool needsMarquee: root.marqueePanelEnabled && compactLabel.implicitWidth > width && width > 20
                onNeedsMarqueeChanged: compactLabel.syncMarquee()

                Text {
                    id: compactLabel
                    y: Math.round((parent.height - height) / 2)
                    x: 0
                    width: compactClip.needsMarquee ? implicitWidth : parent.width
                    text: compactRoot.activeLineText
                    color: lyricsModel.count > 0 ? root.activeTextColor : Kirigami.Theme.textColor
                    font.pixelSize: Math.max(12, Math.round(compactRoot.height * 0.38))
                    font.weight: lyricsModel.count > 0 ? Font.DemiBold : Font.Normal
                    elide: compactClip.needsMarquee ? Text.ElideNone : Text.ElideRight
                    maximumLineCount: 1

                    function syncMarquee() {
                        marqueeAnim.stop();
                        x = 0;
                        if (compactClip.needsMarquee) {
                            marqueeAnim.start();
                        }
                    }

                    onTextChanged: syncMarquee()

                    SequentialAnimation {
                        id: marqueeAnim
                        loops: Animation.Infinite
                        PauseAnimation { duration: 1100 }
                        NumberAnimation {
                            target: compactLabel
                            property: "x"
                            from: 0
                            to: Math.min(0, compactClip.width - compactLabel.implicitWidth - 8)
                            duration: Math.max(1800, Math.round((compactLabel.implicitWidth - compactClip.width) * 28))
                            easing.type: Easing.InOutSine
                        }
                        PauseAnimation { duration: 1100 }
                        NumberAnimation {
                            target: compactLabel
                            property: "x"
                            to: 0
                            duration: 500
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }

        MouseArea {
            id: compactMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }

        QQC2.ToolTip.visible: compactMouse.containsMouse
        QQC2.ToolTip.delay: 500
        QQC2.ToolTip.text: compactRoot.tooltipText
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
            visible: (!root.inPanel || root.expanded) && opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            Row {
                id: emptyRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: root.isSearching ? "⏳" : (root.isTrackInstrumental ? "♪" : (root.notFound ? "∅" : "♪"))
                    color: Kirigami.Theme.highlightColor
                    font.pixelSize: 13
                    font.bold: true
                }

                Text {
                    text: {
                        if (root.isSearching) return i18n("Searching lyrics...");
                        if (root.isTrackInstrumental) return i18n("Instrumental track");
                        if (root.notFound) return i18n("Lyrics not available for this track");
                        return i18n("Play a song to view synced lyrics");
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
            opacity: (lyricsModel.count > 0 && (root.isInstrumentalGap || root.currentSection !== "" || !root.isSyncedLyrics)) ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 220 } }

            Text {
                id: badgeLabel
                anchors.centerIn: parent
                text: {
                    if (root.isInstrumentalGap) return "♪  " + i18n("INSTRUMENTAL");
                    if (root.currentSection !== "") return "♪  " + root.currentSection;
                    if (!root.isSyncedLyrics) return "♪  " + i18n("PLAIN LYRICS");
                    return "";
                }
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
            interactive: true
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            spacing: root.verseSpacing

            model: lyricsModel
            currentIndex: root.currentIndex

            onCurrentIndexChanged: {
                if (!root.userScrolling && currentIndex >= 0 && currentIndex < lyricsModel.count) {
                    lyricsList.positionViewAtIndex(currentIndex, ListView.Center);
                }
            }

            onMovementStarted: {
                root.userScrolling = true;
                manualScrollResetTimer.restart();
            }

            WheelHandler {
                onWheel: {
                    root.userScrolling = true;
                    manualScrollResetTimer.restart();
                }
            }

            Behavior on contentY {
                enabled: !root.userScrolling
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
                    visible: root.bgStyleMode !== 0 || (rowDelegate.isCurrent ? root.activeTextColor.hslLightness > 0.45 : root.baseInactiveColor.hslLightness > 0.45)
                    opacity: lineText.opacity * 0.85
                }

                Text {
                    id: lineText
                    anchors.centerIn: parent
                    width: parent.width
                    text: isCurrent
                        ? root.buildHighlightedHtml(model.text, model.wordsJson || "", root.lineProgress, root.currentPosSec)
                        : model.text
                    textFormat: isCurrent ? Text.StyledText : Text.PlainText
                    color: isCurrent ? root.activeTextColor : root.baseInactiveColor
                    font.pixelSize: isCurrent ? root.baseFontSize : Math.max(12, root.baseFontSize - 5)
                    font.weight: isCurrent ? Font.Bold : Font.Medium
                    font.letterSpacing: isCurrent ? 0.35 : 0.15
                    horizontalAlignment: root.resolvedAlignment
                    wrapMode: Text.WordWrap

                    opacity: {
                        if (root.userScrolling) return isCurrent ? 1.0 : 0.72;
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
            width: hudRow.implicitWidth + 20
            height: 24
            radius: 12
            color: "#660B0B14"
            border.width: 1
            border.color: "#33FFFFFF"
            opacity: ((widgetHover.hovered || root.userScrolling) && lyricsModel.count > 0) ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 180 } }

            Row {
                id: hudRow
                anchors.centerIn: parent
                spacing: 10

                Text {
                    visible: root.activePlayerLabel !== ""
                    text: root.playerCount > 1 ? ("⇄ " + root.activePlayerLabel) : root.activePlayerLabel
                    color: root.playerCount > 1 ? "#38BDF8" : "#94A3B8"
                    font.pixelSize: 10
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.playerCount > 1
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.cycleMprisPlayer()
                    }
                }

                Text {
                    visible: root.userScrolling
                    text: i18n("Sync")
                    color: "#FBBF24"
                    font.pixelSize: 11
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.userScrolling = false;
                            if (root.currentIndex >= 0 && root.currentIndex < lyricsModel.count) {
                                lyricsList.positionViewAtIndex(root.currentIndex, ListView.Center);
                            }
                        }
                    }
                }

                Text {
                    visible: root.isSyncedLyrics
                    text: "-1s"
                    color: "#94A3B8"
                    font.pixelSize: 10
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.timeOffsetSec -= 1.0;
                            offsetPersistTimer.restart();
                        }
                    }
                }

                Text {
                    visible: root.isSyncedLyrics
                    text: "-0.2s"
                    color: "#CBD5E1"
                    font.pixelSize: 11
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.timeOffsetSec -= 0.2;
                            offsetPersistTimer.restart();
                        }
                    }
                }

                Text {
                    visible: root.isSyncedLyrics
                    text: (root.timeOffsetSec >= 0 ? "+" : "") + root.timeOffsetSec.toFixed(1) + "s"
                    color: Math.abs(root.timeOffsetSec) < 0.05 ? "#94A3B8" : "#A7F3D0"
                    font.pixelSize: 11
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.timeOffsetSec = 0.0;
                            offsetPersistTimer.restart();
                        }
                    }
                }

                Text {
                    visible: root.isSyncedLyrics
                    text: "+0.2s"
                    color: "#CBD5E1"
                    font.pixelSize: 11
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.timeOffsetSec += 0.2;
                            offsetPersistTimer.restart();
                        }
                    }
                }

                Text {
                    visible: root.isSyncedLyrics
                    text: "+1s"
                    color: "#94A3B8"
                    font.pixelSize: 10
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.timeOffsetSec += 1.0;
                            offsetPersistTimer.restart();
                        }
                    }
                }

                Text {
                    visible: root.candidateResults && root.candidateResults.length > 1
                    text: "v" + (root.candidateIndex + 1) + "/" + root.candidateResults.length
                    color: "#38BDF8"
                    font.pixelSize: 10
                    font.bold: true
                    MouseArea {
                        id: candMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.cycleLyricsCandidate()
                    }
                    QQC2.ToolTip.visible: candMouse.containsMouse && root.candidateResults.length > 1
                    QQC2.ToolTip.delay: 300
                    QQC2.ToolTip.text: (root.candidateResults[root.candidateIndex]
                        ? ((root.candidateResults[root.candidateIndex].artistName || "") + " — " + (root.candidateResults[root.candidateIndex].trackName || ""))
                        : "")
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
                            if (root.activeTrack) {
                                root.fetchLyrics(root.activeTrack, root.activeArtist, true);
                            }
                        }
                    }
                }
            }
        }
    }
}
