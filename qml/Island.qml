import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import "logic.js" as L
import "weather.js" as W
import "i18n.js" as I18n

Item {
    id: island

    // Active UI language ("en" or "de"); changing it re-evaluates tr() bindings and refreshes the cached panel.
    property string lang: I18n.lang
    function tr(s, p) { lang; return I18n.t(s, p) }
    onLangChanged: {
        refreshGlance()
        if (!open)
            panelLoader.active = false
    }

    property var player: null
    // The position to show, counted on between the player's own updates.
    readonly property real livePosition: clock.value
    readonly property LivePosition songClock: clock
    LivePosition { id: clock; player: island.player; active: island.mode === "peek" || island.mode === "open" || island.wantsLyrics }
    // Players to pick from in the Music tab (PlayerSource.choices), and the pick.
    property var playerChoices: []
    signal playerPicked(var p)
    // The player's cover as PlayerSource holds it; player.artUrl itself can blink out.
    property string artUrl: ""
    // The cover's colour (CoverColor), when there is one; music controls use musicTint.
    // Theme: light or dark colours for everything inside, and a see-through fill KWin blurs behind.
    property bool lightTheme: false
    // A background colour of the user's own (transparent for the theme's), how opaque the island
    // is (0..1), and whether KWin blurs what shows through.
    property color customColor: "transparent"
    property real fillOpacity: 1
    property bool blurBehind: false
    readonly property bool translucent: fillOpacity < 0.999
    readonly property var theme: L.themeColors(lightTheme, customColor.a > 0 ? customColor : "")
    // Dark text on a custom colour counts as the light look (it gets the faint edge too).
    readonly property bool lightLook: customColor.a > 0 ? theme.light === true : lightTheme
    palette.window: theme.window
    palette.windowText: theme.windowText
    palette.text: theme.text
    palette.placeholderText: theme.placeholderText
    palette.mid: theme.mid
    palette.base: theme.base
    palette.alternateBase: theme.alternateBase
    palette.button: theme.button
    palette.dark: theme.dark
    palette.brightText: theme.brightText
    // What the window's blur should cover: the island's visual shape including press scale.
    readonly property real blurRadius: notch.r * scale
    // The speakers' level (0..1) for the bars, or -1; wantsLevel says when it's needed.
    property real audioLevel: -1
    readonly property bool wantsLevel: playing && mode === "compact" && activity === "music"
    // The current lyric line takes the title's place on the pill. wantsLyrics says when lyrics
    // are worth asking for; LyricsSource does the asking (and only then).
    property bool pillLyrics: true
    readonly property bool wantsLyrics: pillLyrics && playing && mode === "compact" && activity === "music"
    readonly property bool showsLyricLine: wantsLyrics && lyrics !== null && lyrics.state === "synced"
    readonly property string pillLyric: showsLyricLine ? L.lyricTextAt(lyrics.lines, clock.value / 1000) : ""
    // The line's own width, so the pill can grow to fit it rather than scroll it.
    TextMetrics {
        id: lyricMetrics
        font.pixelSize: 12
        font.weight: Font.DemiBold
        text: island.pillLyric
    }
    // The width the compact pill needs for the line, and the most it may take on the screen.
    // 8 + 18 for the cover, 8 either side of the words, 18 for the bars and 10 at the edge.
    readonly property int compactPillWidth: {
        if (!showsLyricLine)
            return compactWidth
        const room = Math.ceil(lyricMetrics.advanceWidth) + 8 + 18 + 8 + 8 + 18 + 10 + 4
        if (room <= compactWidth)
            return compactWidth
        // A line that needs a wider pill gets a little air on either side of it.
        const most = Math.max(compactWidth, (parent ? parent.width : 900) - 20 - indicatorWidth)
        return Math.min(room + 24, most)
    }
    property bool coverTinted: false
    property color coverTint: "transparent"
    readonly property color musicTint: coverTinted ? coverTint : palette.accent
    Behavior on coverTint { ColorAnimation { duration: 400 } }
    property var timer: null
    property var weather: null
    property var calendar: null
    property var sound: null
    property var clipboard: null
    property var notes: null
    property var todos: null
    property var lyrics: null
    // Holiday calendar (CalendarSource) for the panel's calendar and Up next.
    property var holidays: null
    property bool observances: true
    property bool mondayFirst: false
    // Ticks a task off from the idle pill.
    signal todoDone(string id)
    // NotificationHistory for the Notifications tab, and its new count for the tab's badge.
    property var history: null
    property int newNotifications: 0
    // The amber chip only joins the glances: an animation or an empty pill stays as it is.
    readonly property bool showHistoryChip: mode === "idle" && idleMode === "glances" && newNotifications > 0
    readonly property real historyChipWidth: showHistoryChip ? historyChip.width + 8 : 0
    signal notificationsLeft()
    property string extraTool: "clipboard"
    // The clipboard and notes tabs need typing; the rest of the time the island never takes the keyboard.
    readonly property bool wantsKeyboard: open && panelLoader.item !== null && (panelLoader.item.wantsKeyboard || openedByKeyboard)
    property bool systemControls: true
    property bool open: false
    readonly property bool hovered: hover.hovered
    // Not named `state`: Item already has a `state` property.
    readonly property bool timerActive: timer !== null && (timer.running || timer.paused)
    // Active long-running CLI/build tasks from TaskWatcher: [{ pid, name, detail, elapsedSec }].
    property var tasks: []
    readonly property var activities: L.activities(island.playing, timerActive, jobs.count > 0, tasks.length > 0)
    property int current: 0
    readonly property string activity: activities.length > 0 ? activities[current % activities.length] : ""
    // iOS-style Split-Pill: when 2+ activities run, the next one detaches into a satellite bubble on the right.
    readonly property bool showSplitPill: mode === "compact" && activities.length > 1 && !tucked
    readonly property string secondaryActivity: activities.length > 1 ? activities[(current + 1) % activities.length] : ""
    property int cycleInterval: 6000
    property int swipeHold: 15000
    property int idleWidth: 180
    property int compactWidth: 260
    property int barHeight: 32
    property int cornerRadius: 12
    property int earSize: 8
    // Floating capsule instead of a notch joined to the top edge.
    property bool pill: false
    // Follows the notch/pill morph, so the gap from the screen edge opens with it.
    readonly property real pillAmount: notch.p
    property bool openOnHover: false
    property var quickHidden: []
    // Running jobs as JobsModel.summary gives them: { shown, count, percent }.
    property var jobs: ({ shown: [], count: 0, percent: 0 })
    // At most 4 rows when pointed at; past that, 3 rows and a "+N more" row.
    readonly property int jobRows: Math.min(jobs.count, 4)
    property bool panelTime: true
    property bool panelDate: true
    property var now: () => new Date()
    property int battery: -1
    property bool charging: false
    // For the battery ring's tooltip and live charging display.
    property string batteryState: ""
    property int batteryMinutes: -1
    property real batteryWatts: -1
    // Live screen recording indicator (iOS-style pulsing red badge + elapsed timer).
    property bool screenRecording: false
    property string screenRecorder: ""
    // Thermal / load indicator: only shows a compact badge when CPU temp, RAM or CPU load crosses threshold.
    property int cpuTemp: -1
    property int cpuLoad: -1
    property int ramPercent: -1
    property bool showThermal: true
    readonly property var thermalWarning: {
        if (!showThermal)
            return { active: false, hot: false, text: "" }
        if (cpuTemp >= 82)
            return { active: true, hot: cpuTemp >= 90, text: cpuTemp + "°" }
        if (ramPercent >= 90)
            return { active: true, hot: ramPercent >= 95, text: "RAM " + ramPercent + "%" }
        if (cpuLoad >= 88)
            return { active: true, hot: cpuLoad >= 95, text: "CPU " + cpuLoad + "%" }
        return { active: false, hot: false, text: "" }
    }
    property int recordingSeconds: 0
    onScreenRecordingChanged: recordingSeconds = 0
    Timer {
        interval: 1000
        repeat: true
        running: island.screenRecording
        onTriggered: island.recordingSeconds++
    }
    readonly property bool showChargingChip: mode === "idle" && idleMode === "glances" && charging && battery >= 0 && batteryWatts > 0.5
    readonly property bool chargingPeek: showChargingChip && hovered
    readonly property real chargingChipWidth: showChargingChip && !chargingPeek ? chargingChip.width + 8 : 0
    // Dedicated left-side Split-Pill while another activity (music, timer, …) occupies the main pill:
    // low Bluetooth battery (≤ 15%) takes priority as a warning; otherwise live charging status.
    readonly property var lowBtDevice: L.lowDevice(btDevices)
    readonly property bool showBtLowSplit: mode === "compact" && !tucked && lowBtDevice !== null
    readonly property bool showChargingSplit: mode === "compact" && !tucked && !showBtLowSplit && charging && battery >= 0 && (battery < 100 || batteryWatts > 0.5)
    readonly property bool showChargingSplitPill: showBtLowSplit || showChargingSplit
    // "glances", "animation" or "nothing".
    property string idleMode: "glances"
    property var glances: ({ events: true, battery: true, time: true, weather: true, updates: false, todo: true })
    // Repo packages waiting for an update; -1 while unknown. updatePackages lists them.
    property int updates: -1
    property var updatePackages: []
    // Connected Bluetooth devices (BluetoothWatcher.devices).
    property var btDevices: []
    signal upgradeRequested()
    // A file URL, or "builtin:<name>" for one of IdleArt's animations.
    property string idleAnimation: "builtin:aurora"
    property bool animateOnHoverOnly: true
    // Nobody is using the computer, so nobody is watching the animation.
    property bool userIdle: false
    property int glanceTick: 0
    readonly property var glance: {
        // Read only so refreshGlance() re-evaluates this binding.
        glanceTick
        const next = calendar && calendar.upNext ? calendar.upNext(1) : []
        return L.idleGlance({
            now: now(), show: glances, event: next.length ? next[0] : null,
            battery: battery, charging: charging,
            temperature: weather ? weather.temperature : NaN, updates: updates, devices: btDevices,
            todo: todos && todos.nextOpen && todos.nextOpen.id ? todos.nextOpen : null
        })
    }
    function refreshGlance() { glanceTick++ }
    signal settingsRequested()
    // Bring the app forward (its window showing the site, for a browser), starting it if it isn't open.
    signal notificationClicked(string desktopEntry, string origin)
    // First-run tour: a card per step of L.TOUR, until finished or skipped.
    property bool tourActive: false
    property int tourStep: 0
    signal tourFinished()
    function startTour() {
        open = false
        menuOpen = false
        tourStep = 0
        tourActive = true
    }
    function nextTourStep() {
        if (tourStep + 1 < L.TOUR.length) {
            tourStep++
        } else {
            tourActive = false
            tourFinished()
        }
    }
    function skipTour() {
        tourActive = false
        tourFinished()
    }

    // Right-click menu. Its timer rows start the timer here; the rest go out as menuAction(key).
    property bool menuOpen: false
    property bool dnd: false
    // Folded into a sliver at the top edge, like behind a full-screen app, until shown again.
    property bool hiddenByUser: false
    readonly property var menuRows: L.pillMenu({ dnd: dnd, hidden: hiddenByUser })
    signal menuAction(string key)
    // For `--trace`: a press on the pill, and the panel finished building.
    signal pressedForTrace()
    signal panelReady()
    function pickMenu(key, minutes) {
        menuOpen = false
        if (key === "timers") {
            if (timer)
                timer.start(minutes)
            return
        }
        menuAction(key)
    }
    // One of a notification's own actions: a button on its alert, or "default" for a click on it.
    signal notificationAction(int serverId, string key, string desktopEntry, string origin)
    // Scrolling up or down over the closed pill: steps of 5% speaker volume, positive is louder.
    signal volumeStep(int steps)
    signal linkRequested(string url)

    // A short alert (volume, notification, device, charger, colour) that takes over the closed pill.
    property var alert: null
    function showAlert(a, ms) {
        sliverWidth = L.alertSize(a.kind, barHeight, cornerRadius, a).w * 0.4
        alert = a
        alertTimer.interval = ms
        alertTimer.restart()
    }
    // Opened with Meta+N: the pointer is usually elsewhere, so hover-out only closes it once
    // the pointer has been on the panel (touched).
    property bool openedByKeyboard: false
    property bool touched: false
    // Opens straight to a tab from a shortcut (clipboard history), or closes when it's showing.
    function openTabFromKeyboard(tab) {
        if (open && panelLoader.item && panelLoader.item.tab === tab) {
            open = false
            return
        }
        openedByKeyboard = true
        requestedTab = tab
        if (open && panelLoader.item)
            panelLoader.item.tab = tab
        open = true
        if (panelLoader.item)
            panelLoader.item.focusTab()
    }
    function toggleFromKeyboard() {
        if (open) {
            open = false
            return
        }
        openedByKeyboard = true
        open = true
    }
    onHoveredChanged: if (open && hovered) touched = true
    onOpenChanged: {
        if (!open) {
            openedByKeyboard = false
            touched = false
        }
        if (open) {
            panelUnloadTimer.stop()
            alert = null
            menuOpen = false
            if (panelLoader.item) {
                panelLoader.item.tab = requestedTab || "home"
                panelReveal.restart()
                panelReady()
                flyCoverIn()
            } else {
                panelLoader.active = true
            }
        } else {
            requestedTab = ""
            panelReveal.stop()
            panelLoader.opacity = 0
            if (panelLoader.item)
                panelLoader.item.onPanelClosed()
            if (flyer.visible)
                landCover()
            if (panelLoader.active)
                panelUnloadTimer.restart()
        }
    }
    Timer {
        id: alertTimer
        // A notification stays while the pointer is on it.
        onTriggered: island.hovered && island.alert && island.alert.kind === "notification" ? restart() : island.alert = null
    }

    property var micApps: []
    property var cameraApps: []
    // File URLs dropped on the island, held until dragged out or removed.
    property var shelf: []
    property var links: []
    property var colors: []
    signal colorPickRequested()
    signal copyRequested(string text)
    property string requestedTab: ""
    function addToShelf(urls) {
        shelf = shelf.concat(urls.filter(u => !shelf.includes(u)))
        extraTool = "shelf"
        requestedTab = "shelf"
        open = true
        if (panelLoader.item)
            panelLoader.item.tab = "shelf"
    }
    readonly property bool showIndicators: micApps.length > 0 || cameraApps.length > 0 || shelf.length > 0 || screenRecording || thermalWarning.active
    readonly property real indicatorWidth: showIndicators ? indicators.implicitWidth + 10 : 0
    readonly property bool cyclePaused: swipePause.running
    property int wheelAccum: 0
    property bool swipeUsed: false
    readonly property string mode: L.islandState(activities.length > 0, hovered, open, alert !== null, menuOpen, tourActive)
    readonly property bool playing: player !== null && player.playbackStatus === L.Status.Playing

    readonly property var sizes: ({
        idle: chargingPeek ? { w: 300, h: 56, r: 20 } : { w: (idleMode !== "glances" ? idleWidth
                    : glance.kind === "event" ? Math.max(idleWidth, glance.link ? 290 : 230)
                    : glance.kind === "todo" ? Math.max(idleWidth, 250)
                    : glance.kind === "deviceLow" ? Math.max(idleWidth, 230)
                    : glance.kind === "clock" && glance.showBattery && glance.showTime && glance.showWeather ? Math.max(idleWidth, 200) + (glance.updates > 0 ? 44 : 0)
                    : glance.kind === "clock" && glance.updates > 0 ? idleWidth + 44
                    : idleWidth) + indicatorWidth + historyChipWidth + chargingChipWidth + (hovered ? 8 : 0), h: barHeight, r: cornerRadius },
        compact: { w: compactPillWidth + indicatorWidth, h: barHeight, r: cornerRadius },
        // Music is wider for its previous / play-pause / next buttons.
        peek: activity === "jobs" ? { w: 360, h: 22 + jobRows * 42, r: 20 }
            : activity === "task" ? { w: 360, h: 22 + Math.min(Math.max(tasks.length, 1), 4) * 38, r: 20 }
            : { w: activity === "music" ? 390 : 330, h: 60, r: 20 },
        // 14 + 18: panelLoader's top and bottom margins.
        tour: { w: 420, h: 116, r: 26 },
        menu: { w: 290, h: 16 + menuRows.length * 36, r: 22 },
        open: { w: Math.min(860, parent && parent.width > 0 ? parent.width - 20 : 860), h: panelLoader.item && panelLoader.item.fitHeight > 0 ? panelLoader.item.fitHeight + 14 + 18 : 420, r: 30 }
    })
    // Behind a full-screen app the pill folds into a sliver at the top edge; an alert grows out of it.
    property bool coveredByFullScreen: false
    property real sliverWidth: 120
    readonly property bool tucked: (coveredByFullScreen || hiddenByUser) && (mode === "idle" || mode === "compact" || mode === "peek")
    readonly property var size: mode === "alert" ? L.alertSize(alert.kind, barHeight, cornerRadius, alert)
                              : tucked ? { w: sliverWidth, h: 0, r: 6 }
                              : sizes[mode]
    // In front of the full-screen app while it has something to show, until it has folded away.
    readonly property bool wantsFront: coveredByFullScreen && (open || alert !== null || height > 0.5)
    // Where the island sits in its parent; the window's input region must track position too, not just size.
    readonly property rect inputRect: Qt.rect(x, y, width, height)
    // Visual bounds accounting for scale (e.g. press squish), so KWin's blur never peeks out at the edges.
    readonly property rect blurRect: Qt.rect(x + width * (1 - scale) / 2, y + height * (1 - scale) / 2, width * scale, height * scale)
    readonly property rect splitInputRect: showSplitPill ? Qt.rect(x + splitBubble.x, y + splitBubble.y, splitBubble.width, splitBubble.height) : Qt.rect(0, 0, 0, 0)
    readonly property rect splitBlurRect: showSplitPill ? Qt.rect(
        x + splitBubble.x + splitBubble.width * (1 - splitBubble.scale) / 2,
        y + splitBubble.y + splitBubble.height * (1 - splitBubble.scale) / 2,
        splitBubble.width * splitBubble.scale,
        splitBubble.height * splitBubble.scale
    ) : Qt.rect(0, 0, 0, 0)
    readonly property real splitBlurRadius: splitBubble.radius * splitBubble.scale
    readonly property rect chargingSplitInputRect: showChargingSplitPill ? Qt.rect(x + chargingSplitBubble.x, y + chargingSplitBubble.y, chargingSplitBubble.width, chargingSplitBubble.height) : Qt.rect(0, 0, 0, 0)
    readonly property rect chargingSplitBlurRect: showChargingSplitPill ? Qt.rect(
        x + chargingSplitBubble.x + chargingSplitBubble.width * (1 - chargingSplitBubble.scale) / 2,
        y + chargingSplitBubble.y + chargingSplitBubble.height * (1 - chargingSplitBubble.scale) / 2,
        chargingSplitBubble.width * chargingSplitBubble.scale,
        chargingSplitBubble.height * chargingSplitBubble.scale
    ) : Qt.rect(0, 0, 0, 0)
    readonly property real chargingSplitBlurRadius: chargingSplitBubble.radius * chargingSplitBubble.scale

    width: size.w
    height: size.h
    // Tucked behind a full-screen app the pill is a zero-height sliver; its contents mustn't spill out.
    clip: tucked

    // Silky Apple/Pixel-style fluid easing: calm launch with a barely-perceptible 1.5% cushion
    // on expand and a pure smooth deceleration on shrink — no rubbery bounce or hectic snap.
    property real animationScale: 1.0
    readonly property var fluidCurve: [0.22, 0.96, 0.36, 1.0, 1.0, 1.0]
    readonly property var smoothExpandCurve: [
        0.26, 0.92, 0.38, 1.015, 0.62, 1.015,
        0.78, 1.015, 0.88, 1.0, 1.0, 1.0
    ]
    readonly property bool expanding: size.w >= width && size.h >= height
    readonly property var morphCurve: expanding ? smoothExpandCurve : fluidCurve
    readonly property int morphDuration: Math.max(0, Math.round((expanding ? 520 : 440) * animationScale))
    readonly property int tuckDuration: Math.max(0, Math.round(360 * animationScale))
    readonly property int lyricDuration: Math.max(0, Math.round(380 * animationScale))

    // Gentle press squish on the closed pill.
    scale: !open && pillMouse.pressed ? 0.97 : 1.0
    Behavior on scale {
        NumberAnimation {
            duration: Math.max(0, Math.round((pillMouse.pressed ? 120 : 340) * island.animationScale))
            easing.type: pillMouse.pressed ? Easing.OutQuad : Easing.BezierSpline
            easing.bezierCurve: island.fluidCurve
        }
    }

    // Width, height and corner radii share the exact same fluid curve and duration so they move in lockstep.
    Behavior on width {
        NumberAnimation {
            duration: island.showsLyricLine ? island.lyricDuration : (island.tucked ? island.tuckDuration : island.morphDuration)
            easing.type: island.tucked ? Easing.InOutCubic : Easing.BezierSpline
            easing.bezierCurve: island.showsLyricLine ? island.fluidCurve : island.morphCurve
        }
    }
    Behavior on height {
        NumberAnimation {
            duration: island.tucked ? island.tuckDuration : island.morphDuration
            easing.type: island.tucked ? Easing.InOutCubic : Easing.BezierSpline
            easing.bezierCurve: island.morphCurve
        }
    }

    // The position timer only runs while playing, so fetch once on open.
    onModeChanged: {
        if ((mode === "open" || mode === "peek") && player && player.updatePosition)
            player.updatePosition()
        // Whether the cover was on the pill just before the panel opened, for its flight in.
        if (mode !== "open" && mode !== "alert")
            musicWasShown = musicShown
    }

    function step(dir) {
        if (activities.length > 1)
            current = ((current + dir) % activities.length + activities.length) % activities.length
    }

    HoverHandler { id: hover }

    // Keeps the clock and "in N min" current; cheap enough not to align to the minute.
    Timer {
        interval: 15000
        repeat: true
        running: island.mode === "idle" && island.idleMode === "glances"
        onTriggered: island.refreshGlance()
    }
    Connections {
        target: island.calendar && island.calendar.changed ? island.calendar : null
        ignoreUnknownSignals: true
        function onChanged() { island.refreshGlance() }
    }

    Timer {
        interval: island.cycleInterval
        repeat: true
        running: island.activities.length > 1 && island.mode === "compact" && !island.cyclePaused
        onTriggered: island.step(1)
    }

    // A swipe holds the chosen activity on screen for a while before cycling resumes.
    Timer {
        id: swipePause
        interval: island.swipeHold
    }

    // A swipe ends once wheel events stop for a moment; until then it can step only once.
    Timer {
        id: swipeEnd
        interval: 250
        onTriggered: {
            island.swipeUsed = false
            island.wheelAccum = 0
        }
    }

    // Layer-shell surfaces get no clicks outside their input region, so the open
    // island closes when the pointer stays away for a moment instead.
    Timer {
        interval: 300
        running: island.openOnHover && island.hovered && !island.open && !island.menuOpen && island.mode !== "tour"
        onTriggered: island.open = true
    }

    // The menu closes once the pointer has left it for a moment.
    Timer {
        interval: 500
        running: island.menuOpen && !island.hovered
        onTriggered: island.menuOpen = false
    }

    Timer {
        id: closeTimer
        interval: 600
        // Stays open while typing a note or a search, even with the pointer elsewhere.
        running: island.open && !island.hovered && !(panelLoader.item && panelLoader.item.typing)
                 && (!island.openedByKeyboard || island.touched)
        onTriggered: island.open = false
    }

    Timer {
        interval: 1000
        repeat: true
        // The music peek has a seek bar too.
        running: (island.mode === "open" || island.musicShown && island.mode === "peek") && island.playing
        onTriggered: island.player.updatePosition()
    }

    // Notch: flush with the screen top, with small curves into the panel. Pill: four rounded corners.
    // Switching shrinks the curves away first, then rounds the top corners.
    Shape {
        id: notch
        objectName: "islandShape"
        // 0 is notch, 1 is pill.
        property real p: island.pill ? 1 : 0
        Behavior on p {
            NumberAnimation {
                duration: Math.max(0, Math.round(520 * island.animationScale))
                easing.type: Easing.BezierSpline
                easing.bezierCurve: island.fluidCurve
            }
        }
        property real notchR: island.size.r
        property real pillR: Math.min(island.size.h / 2, Math.max(island.size.r, island.barHeight / 2))
        Behavior on notchR {
            NumberAnimation {
                duration: island.tucked ? island.tuckDuration : island.morphDuration
                easing.type: island.tucked ? Easing.InOutCubic : Easing.BezierSpline
                easing.bezierCurve: island.morphCurve
            }
        }
        Behavior on pillR {
            NumberAnimation {
                duration: island.tucked ? island.tuckDuration : island.morphDuration
                easing.type: island.tucked ? Easing.InOutCubic : Easing.BezierSpline
                easing.bezierCurve: island.morphCurve
            }
        }
        readonly property real r: notchR + (pillR - notchR) * p
        readonly property real ear: island.earSize * Math.max(0, 1 - 2 * p)
        readonly property real topR: r * Math.max(0, 2 * p - 1)
        // Only one of the two is ever non-zero, so one arc serves both.
        readonly property real corner: ear + topR
        readonly property int turn: topR > 0 ? PathArc.Clockwise : PathArc.Counterclockwise
        // Clamped radii for the rendered path so arcs never cross or glitch when height/width are tiny.
        readonly property real safeR: Math.max(0, Math.min(r, island.height / 2, island.width / 2))
        readonly property real safeCorner: Math.max(0, Math.min(corner, Math.max(0, island.height - safeR), island.width / 2))
        readonly property real safeTopR: topR > 0 ? safeCorner : 0
        readonly property real safeEar: topR > 0 ? 0 : safeCorner
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            objectName: "islandFill"
            fillColor: Qt.rgba(island.palette.window.r, island.palette.window.g, island.palette.window.b, island.fillOpacity)
            // A thin edge in the cover's colour while the music turn shows; a subtle glass rim-light when translucent, or a faint edge in light mode.
            readonly property bool tintEdge: island.coverTinted && island.musicShown
            strokeWidth: tintEdge || island.lightLook || island.translucent ? 1 : -1
            strokeColor: tintEdge ? Qt.rgba(island.coverTint.r, island.coverTint.g, island.coverTint.b, 0.55)
                       : island.lightLook ? Qt.rgba(0, 0, 0, 0.14)
                       : Qt.rgba(1, 1, 1, 0.14)
            startX: notch.safeTopR - notch.safeEar; startY: 0
            PathLine { x: island.width + notch.safeEar - notch.safeTopR; y: 0 }
            PathArc { x: island.width; y: notch.safeCorner; radiusX: notch.safeCorner; radiusY: notch.safeCorner; direction: notch.turn }
            PathLine { x: island.width; y: Math.max(notch.safeCorner, island.height - notch.safeR) }
            PathArc { x: island.width - notch.safeR; y: island.height; radiusX: notch.safeR; radiusY: notch.safeR }
            PathLine { x: notch.safeR; y: island.height }
            PathArc { x: 0; y: Math.max(notch.safeCorner, island.height - notch.safeR); radiusX: notch.safeR; radiusY: notch.safeR }
            PathLine { x: 0; y: notch.safeCorner }
            PathArc { x: notch.safeTopR - notch.safeEar; y: 0; radiusX: notch.safeCorner; radiusY: notch.safeCorner; direction: notch.turn }
        }
    }

    readonly property bool musicShown: activity === "music" && player !== null && (mode === "compact" || mode === "peek")
    property real verticalAccum: 0
    MouseArea {
        id: pillMouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onPressed: island.pressedForTrace()
        onClicked: mouse => {
            if (island.mode === "tour")
                return
            if (mouse.button === Qt.RightButton) {
                if (!island.open) {
                    island.menuOpen = !island.menuOpen
                }
                return
            }
            if (island.mode === "menu") {
                island.menuOpen = false
                return
            }
            if (mouse.button === Qt.MiddleButton) {
                if (island.player && !island.open)
                    island.player.PlayPause()
                return
            }
            if (island.mode === "alert" && island.alert.kind === "notification") {
                // The app's own default action opens the right chat or page; otherwise just the app.
                if (island.alert.hasDefault && island.alert.serverId > 0)
                    island.notificationAction(island.alert.serverId, "default", island.alert.desktopEntry || "", island.alert.origin || "")
                else
                    island.notificationClicked(island.alert.desktopEntry || "", island.alert.origin || "")
                island.alert = null
                return
            }
            if (island.mode === "alert" && island.alert.kind === "job") {
                if (island.alert.ok && island.alert.folder)
                    island.linkRequested(island.alert.folder)
                island.alert = null
                return
            }
            island.open = true
        }
        onWheel: wheel => {
            if (island.open) {
                wheel.accepted = false
                return
            }
            // Up and down: volume, or minutes on the timer's turn. Sideways: switch turns.
            if (Math.abs(wheel.angleDelta.y) > Math.abs(wheel.angleDelta.x)) {
                const v = L.wheelSteps(island.verticalAccum, L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
                island.verticalAccum = v.accum
                if (v.steps === 0)
                    return
                if (island.activity === "timer" && island.timerActive && (island.mode === "compact" || island.mode === "peek")) {
                    const t = island.timer
                    const add = L.timerStepMinutes(t.paused ? t.pausedRemainingMs : t.remainingMs, v.steps)
                    if (add !== 0)
                        t.addMinutes(add)
                } else {
                    island.volumeStep(v.steps)
                }
                return
            }
            swipeEnd.restart()
            if (island.swipeUsed)
                return
            const r = L.wheelSteps(island.wheelAccum, -wheel.angleDelta.x)
            island.wheelAccum = r.accum
            if (r.steps !== 0) {
                island.swipeUsed = true
                island.step(r.steps > 0 ? 1 : -1)
                swipePause.restart()
            }
        }
    }

    Slide {
        shown: island.mode === "idle" && island.idleMode !== "nothing"

        Row {
            objectName: "glanceRow"
            visible: island.idleMode === "glances" && island.glance.kind !== "none" && !island.chargingPeek
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -(island.indicatorWidth + island.historyChipWidth + island.chargingChipWidth) / 2 - (batteryRing.visible ? 10 : 0)
            spacing: 7
            readonly property string kind: island.glance.kind
            readonly property color tint: kind === "event" ? palette.accent : kind === "batteryLow" || kind === "deviceLow" ? "#ff6b6b" : palette.windowText

            // The next task: tick the circle to mark it done.
            Rectangle {
                objectName: "glanceTodoCheck"
                visible: parent.kind === "todo"
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                radius: 7
                color: todoCheckArea.containsMouse ? palette.accent : "transparent"
                border.color: palette.accent
                border.width: 1.5
                Text {
                    anchors.centerIn: parent
                    visible: todoCheckArea.containsMouse
                    text: "✓"
                    color: "#ffffff"
                    font.pixelSize: 9
                }
                MouseArea {
                    id: todoCheckArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: island.todoDone(island.glance.id)
                }
            }
            Kirigami.Icon {
                visible: parent.kind !== "clock" && parent.kind !== "todo"
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: parent.kind === "event" ? "view-calendar"
                      : parent.kind === "deviceLow" ? island.glance.icon
                      : "battery-010"
                color: parent.tint
                isMask: true
            }
            Text {
                objectName: "glanceTitle"
                visible: parent.kind !== "clock"
                width: Math.min(implicitWidth, island.width - 110 - island.historyChipWidth)
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.title || ""
                color: parent.kind === "batteryLow" || parent.kind === "deviceLow" ? "#ff8a8a" : palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                elide: Text.ElideRight
            }
            Text {
                objectName: "glanceDetail"
                visible: parent.kind !== "clock"
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.detail || ""
                color: palette.placeholderText
                font.pixelSize: 12
            }

            Rectangle {
                objectName: "glanceJoin"
                visible: parent.kind === "event" && !!island.glance.link && island.glances.meetings !== false
                anchors.verticalCenter: parent.verticalCenter
                width: joinText.implicitWidth + 20
                height: 20
                radius: 10
                color: joinArea.containsMouse ? Qt.lighter(palette.accent, 1.15) : palette.accent
                Text {
                    id: joinText
                    anchors.centerIn: parent
                    text: island.tr("Join")
                    color: "#ffffff"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: joinArea
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    onClicked: island.linkRequested(island.glance.link)
                }
            }

            Text {
                objectName: "glanceTime"
                visible: parent.kind === "clock" && island.glance.showTime
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.time || ""
                color: palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Rectangle {
                visible: parent.kind === "clock" && island.glance.showTime && island.glance.showWeather
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 12
                color: palette.dark
            }
            Kirigami.Icon {
                visible: parent.kind === "clock" && island.glance.showWeather
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: W.describe(island.weather ? island.weather.code : -1).icon
                color: palette.windowText
                isMask: true
            }
            Text {
                objectName: "glanceWeather"
                visible: parent.kind === "clock" && island.glance.showWeather
                anchors.verticalCenter: parent.verticalCenter
                text: island.weather ? island.weather.temperature + "°" : ""
                color: palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Rectangle {
                visible: parent.kind === "clock" && island.glance.updates > 0 && (island.glance.showTime || island.glance.showWeather)
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 12
                color: palette.dark
            }
            Kirigami.Icon {
                visible: parent.kind === "clock" && island.glance.updates > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: "update-none"
                fallback: "view-refresh"
                color: palette.windowText
                isMask: true
            }
            Item {
                visible: parent.kind === "clock" && island.glance.updates > 0
                anchors.verticalCenter: parent.verticalCenter
                width: updatesCount.implicitWidth
                height: updatesCount.implicitHeight
                Text {
                    id: updatesCount
                    objectName: "glanceUpdates"
                    text: island.glance.updates || ""
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                // Opens the list of updates; covers the icon before the count too.
                MouseArea {
                    objectName: "glanceUpdatesArea"
                    anchors.fill: parent
                    anchors.margins: -8
                    anchors.leftMargin: -26
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        island.requestedTab = "updates"
                        island.open = true
                    }
                }
            }
        }

        // Battery level as a ring at the right end; green while plugged in.
        Shape {
            id: batteryRing
            objectName: "batteryRing"
            visible: island.idleMode === "glances" && island.glance.kind === "clock" && !!island.glance.showBattery && !island.chargingPeek
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            readonly property string tip: L.batteryTooltip(island.battery, island.batteryState, island.batteryMinutes, island.batteryWatts)
            // Point at the ring for the battery's details.
            HoverHandler {
                id: batteryHover
                margin: 6
            }
            readonly property bool tipShown: batteryHover.hovered
            QQC.ToolTip.visible: tipShown
            QQC.ToolTip.text: tip
            QQC.ToolTip.delay: 300
            ShapePath {
                fillColor: "transparent"
                strokeColor: palette.dark
                strokeWidth: 2.2
                PathAngleArc { centerX: 7; centerY: 7; radiusX: 5.5; radiusY: 5.5; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: island.charging ? "#30d158" : palette.windowText
                strokeWidth: 2.2
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: 7; centerY: 7; radiusX: 5.5; radiusY: 5.5
                    startAngle: -90
                    sweepAngle: 360 * Math.max(0, Math.min(100, island.battery)) / 100
                    Behavior on sweepAngle { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
            }
        }

        // Compact live charging wattage chip shown beside the battery ring while charging.
        Rectangle {
            id: chargingChip
            objectName: "chargingChip"
            visible: island.showChargingChip && !island.chargingPeek
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: batteryRing.visible ? batteryRing.left : parent.right
            anchors.rightMargin: batteryRing.visible ? 8 : 12 + island.indicatorWidth
            width: chargingChipRow.implicitWidth + 12
            height: 18
            radius: 9
            color: Qt.rgba(0.19, 0.82, 0.35, 0.2)
            Row {
                id: chargingChipRow
                anchors.centerIn: parent
                spacing: 3
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "⚡"
                    color: "#30d158"
                    font.pixelSize: 10
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(island.batteryWatts) + " W"
                    color: "#30d158"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }

        // Expanded iOS-style live charging view when pointing at the idle pill while charging.
        Item {
            id: chargingPeekView
            objectName: "chargingPeekView"
            visible: island.chargingPeek
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 8
            anchors.bottomMargin: 8

            Row {
                anchors.left: parent.left
                anchors.top: parent.top
                spacing: 6
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "⚡"
                    color: "#30d158"
                    font.pixelSize: 14
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: island.tr("Charging") + " · " + island.battery + "%"
                    color: palette.windowText
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
            Text {
                anchors.right: parent.right
                anchors.top: parent.top
                text: island.batteryWatts.toFixed(1) + " W"
                color: "#30d158"
                font.pixelSize: 13
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.left: parent.left
                anchors.bottom: chargeBarBg.top
                anchors.bottomMargin: 5
                text: island.batteryMinutes >= 0
                    ? island.tr("{time} until full", { time: island.batteryMinutes >= 60 ? Math.floor(island.batteryMinutes / 60) + " h" + (island.batteryMinutes % 60 ? " " + (island.batteryMinutes % 60) + " min" : "") : island.batteryMinutes + " min" })
                    : island.tr("Plugged in, full")
                color: palette.placeholderText
                font.pixelSize: 11
            }
            Rectangle {
                id: chargeBarBg
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 4
                radius: 2
                color: palette.button
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(100, island.battery)) / 100
                    height: parent.height
                    radius: 2
                    color: "#30d158"
                    Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
            }
        }

        // Same shape as the jobs chip, in amber, so new notifications never read as a download or the battery.
        Rectangle {
            id: historyChip
            objectName: "historyChip"
            visible: island.showHistoryChip && !island.chargingPeek
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: chargingChip.visible ? chargingChip.left : batteryRing.visible ? batteryRing.left : parent.right
            anchors.rightMargin: chargingChip.visible || batteryRing.visible ? 8 : 12 + island.indicatorWidth
            width: historyRow.implicitWidth + 12
            height: 18
            radius: 9
            color: historyArea.containsMouse ? "#4a3815" : "#33270f"
            // Opens the Notifications tab.
            MouseArea {
                id: historyArea
                objectName: "historyChipArea"
                anchors.fill: parent
                anchors.margins: -5
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    island.requestedTab = "notifications"
                    island.open = true
                }
            }
            Row {
                id: historyRow
                anchors.centerIn: parent
                spacing: 4
                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 11
                    height: 11
                    source: "notifications"
                    color: "#ffb340"
                    isMask: true
                }
                Text {
                    objectName: "historyChipText"
                    anchors.verticalCenter: parent.verticalCenter
                    text: island.newNotifications
                    color: "#ffb340"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }

        IdleArt {
            objectName: "idleArt"
            visible: island.idleMode === "animation" && island.idleAnimation.startsWith("builtin:")
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            name: visible ? island.idleAnimation.slice(8) : ""
            playing: visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered)
        }

        AnimatedImage {
            objectName: "idleAnimation"
            visible: island.idleMode === "animation" && !island.idleAnimation.startsWith("builtin:")
            anchors.centerIn: parent
            width: island.width - 24
            height: island.height - 8
            fillMode: Image.PreserveAspectFit
            source: visible ? island.idleAnimation : ""
            // Playing all day keeps the GPU awake, so by default it only plays under the pointer.
            playing: visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered)
            asynchronous: true
        }
    }

    readonly property bool showMusic: activity === "music" && (mode === "compact" || mode === "peek")
    readonly property bool showTimer: activity === "timer" && (mode === "compact" || mode === "peek")
    readonly property bool showJobs: activity === "jobs" && (mode === "compact" || mode === "peek")
    readonly property bool showTask: activity === "task" && (mode === "compact" || mode === "peek")
    readonly property color jobInk: Qt.lighter(palette.accent, 1.45)
    readonly property color jobTile: Qt.rgba(palette.accent.r, palette.accent.g, palette.accent.b, 0.22)
    // Pomodoro phases colour the countdown: tomato while focusing, green on a break.
    readonly property color timerTint: timer && timer.pomodoro ? (timer.phase === "work" ? "#ff6b5a" : "#30d158") : palette.brightText
    readonly property string timerText: timerActive ? L.countdownText(timer.paused ? timer.pausedRemainingMs : timer.remainingMs) : ""

    // Jobs never use a circle, so they can't be mistaken for the idle battery ring.
    component JobTile: Rectangle {
        width: 18
        height: 18
        radius: 6
        color: island.jobTile
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 12
            height: 12
            source: "download-symbolic"
            color: island.jobInk
            isMask: true
        }
    }

    // Shown on the music and timer turns while jobs run, unless the Split-Pill already displays jobs.
    component JobChip: Rectangle {
        objectName: "jobChip"
        visible: island.jobs.count > 0 && island.mode === "compact" && !(island.showSplitPill && island.secondaryActivity === "jobs")
        anchors.verticalCenter: parent.verticalCenter
        width: chipRow.implicitWidth + 12
        height: 18
        radius: 9
        color: island.jobTile
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                source: "download-symbolic"
                color: island.jobInk
                isMask: true
            }
            Text {
                objectName: "jobChipText"
                anchors.verticalCenter: parent.verticalCenter
                text: (island.jobs.count > 1 ? island.jobs.count + " · " : "") + island.jobs.percent + "%"
                color: island.jobInk
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }


    Slide {
        shown: island.showMusic

        CoverArt {
            id: art
            readonly property int side: island.mode === "peek" ? 34 : 18
            width: side
            height: side
            radius: Math.round(width * 0.36)
            x: island.mode === "peek" ? 12 : 8
            y: (island.height - height) / 2
            Behavior on width { NumberAnimation { duration: island.morphDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: island.fluidCurve } }
            Behavior on height { NumberAnimation { duration: island.morphDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: island.fluidCurve } }
            Behavior on x { NumberAnimation { duration: island.morphDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: island.fluidCurve } }
            source: island.player ? island.artUrl : ""
            fallbackIcon: island.player ? island.player.iconName || island.player.desktopEntry || "" : ""
        }

        Bars {
            id: musicBars
            objectName: "bars"
            visible: island.mode === "compact"
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            running: island.playing
            level: island.audioLevel
            color: island.coverTinted ? island.coverTint : palette.brightText
            anchors.right: parent.right
            anchors.rightMargin: 10 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
        }

        // The song title between the cover and the bars, or the lyric line being sung when there
        // is one. A line too long for the gap scrolls slowly right to left, pausing at the start
        // of each pass.
        Item {
            id: compactTitle
            objectName: "compactTitle"
            visible: island.mode === "compact"
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            anchors.left: art.right
            anchors.leftMargin: 8
            anchors.right: musicBars.left
            anchors.rightMargin: 8
            anchors.verticalCenter: art.verticalCenter
            height: compactTitleText.implicitHeight
            clip: true

            readonly property bool lyric: island.showsLyricLine && island.pillLyric !== ""
            readonly property string title: lyric ? island.pillLyric : (island.player ? island.player.track || "" : "")
            readonly property int gap: 40
            // The room the words will have once the pill has settled: while it grows for a lyric
            // line this is already the end width, so a line that fits never starts scrolling.
            readonly property real room: lyric ? Math.max(0, island.compactPillWidth - 70) : width
            readonly property bool scrolls: compactTitleText.implicitWidth > room
            readonly property real distance: compactTitleText.implicitWidth + gap
            // 0 at the start of a pass; the marquee moves it left while a line scrolls.
            property real scrollX: 0
            onTitleChanged: {
                restartScroll()
                lineFade.restart()
            }
            onScrollsChanged: restartScroll()
            onVisibleChanged: restartScroll()

            function restartScroll() {
                marqueeScroll.stop()
                scrollX = 0
                if (scrolls && visible)
                    marqueeScroll.start()
            }

            Row {
                id: marquee
                // A lyric line sits in the middle of the gap between the cover and the bars.
                x: compactTitle.scrolls ? compactTitle.scrollX
                   : compactTitle.lyric ? (compactTitle.width - compactTitleText.implicitWidth) / 2
                   : 0
                spacing: compactTitle.gap
                Text {
                    id: compactTitleText
                    objectName: "compactTitleText"
                    text: compactTitle.title
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                // A second copy follows the first, so the loop has no jump.
                Text {
                    visible: compactTitle.scrolls
                    text: compactTitle.title
                    color: palette.windowText
                    font: compactTitleText.font
                }
            }

            // Each new lyric line comes in softly instead of snapping over the old one.
            NumberAnimation {
                id: lineFade
                target: marquee
                property: "opacity"
                from: 0
                to: 1
                duration: 180
                easing.type: Easing.OutQuad
            }

            SequentialAnimation {
                id: marqueeScroll
                loops: Animation.Infinite
                PauseAnimation { duration: 1500 }
                NumberAnimation {
                    target: compactTitle
                    property: "scrollX"
                    from: 0
                    to: -compactTitle.distance
                    // About 30 pixels a second, or 80 for a lyric line, which won't stay long.
                    duration: compactTitle.distance / (compactTitle.lyric ? 80 : 30) * 1000
                }
            }
        }

        Column {
            visible: island.mode === "peek"
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            anchors.left: art.right
            anchors.leftMargin: 10
            anchors.right: peekPrevious.left
            anchors.rightMargin: 6
            anchors.verticalCenter: art.verticalCenter

            Text {
                objectName: "title"
                width: parent.width
                text: island.player ? island.player.track : ""
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                objectName: "artist"
                width: parent.width
                text: island.player ? island.player.artist : ""
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        PeekSeekBar {
            island: island
            visible: island.mode === "peek" && island.player !== null && island.player.length > 0
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            anchors.left: art.left
            anchors.right: peekNext.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            height: 10
        }

        ControlButton {
            id: peekPrevious
            objectName: "peekPrevious"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoPrevious !== false
            opacity: visible ? (enabled ? 1 : 0.4) : 0
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            anchors.right: peekPlayPause.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: "media-skip-backward"
            onClicked: island.player.Previous()
        }

        ControlButton {
            id: peekPlayPause
            objectName: "peekPlayPause"
            visible: island.mode === "peek"
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            anchors.right: peekNext.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.playing ? "media-playback-pause" : "media-playback-start"
            onClicked: island.player.PlayPause()
        }

        ControlButton {
            id: peekNext
            objectName: "peekNext"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoNext !== false
            opacity: visible ? (enabled ? 1 : 0.4) : 0
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: "media-skip-forward"
            onClicked: island.player.Next()
        }

        JobChip {
            anchors.right: musicBars.left
            anchors.rightMargin: 8
        }
    }

    Slide {
        shown: island.showTimer

        Kirigami.Icon {
            id: timerIcon
            readonly property int side: island.mode === "peek" ? 24 : 16
            x: island.mode === "peek" ? 16 : 10
            anchors.verticalCenter: parent.verticalCenter
            width: side
            height: side
            Behavior on width { NumberAnimation { duration: island.morphDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: island.fluidCurve } }
            Behavior on height { NumberAnimation { duration: island.morphDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: island.fluidCurve } }
            Behavior on x { NumberAnimation { duration: island.morphDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: island.fluidCurve } }
            source: "chronometer"
            color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
            isMask: true
        }

        Text {
            id: timerCountdown
            objectName: "timerText"
            visible: island.mode === "compact"
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.timerText
            color: island.timerTint
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Column {
            visible: island.mode === "peek"
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            anchors.left: timerIcon.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: island.timerActive && island.timer.paused ? island.tr("Timer paused") : island.tr("Timer")
                color: palette.placeholderText
                font.pixelSize: 12
            }
            Text {
                objectName: "peekTimerText"
                text: island.timerText
                color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        ControlButton {
            objectName: "peekTimerToggle"
            visible: island.mode === "peek"
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.timerActive && island.timer.running ? "media-playback-pause" : "media-playback-start"
            onClicked: island.timer.running ? island.timer.pause() : island.timer.resume()
        }

        JobChip {
            anchors.right: timerCountdown.left
            anchors.rightMargin: 8
        }
    }

    Slide {
        shown: island.showJobs

        JobTile {
            id: jobsTile
            visible: island.mode === "compact"
            x: 8
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            objectName: "jobsTitle"
            visible: island.mode === "compact"
            anchors.left: jobsTile.right
            anchors.leftMargin: 8
            anchors.right: jobsPercent.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: island.jobs.count === 1 ? L.jobName(island.jobs.shown[0]) : island.tr("{n} jobs", { n: island.jobs.count })
            color: palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: jobsPercent
            objectName: "jobsPercent"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.jobs.percent + "%"
            color: palette.placeholderText
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
        // Combined progress along the bottom edge.
        Rectangle {
            visible: island.mode === "compact"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 1
            height: 2
            radius: 1
            color: palette.button
            Rectangle {
                objectName: "jobsLine"
                width: parent.width * island.jobs.percent / 100
                height: parent.height
                radius: 1
                color: palette.accent
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }

        Column {
            objectName: "jobsList"
            visible: island.mode === "peek"
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            Repeater {
                model: island.mode === "peek" ? island.jobs.shown.slice(0, island.jobs.count > 4 ? 3 : 4) : []
                delegate: Item {
                    id: row
                    required property var modelData
                    width: parent.width
                    height: 42
                    JobTile { id: rowTile; y: 2 }
                    Column {
                        anchors.left: rowTile.right
                        anchors.leftMargin: 10
                        anchors.right: rowPercent.left
                        anchors.rightMargin: 10
                        spacing: 3
                        Text {
                            width: parent.width
                            text: L.jobName(row.modelData)
                            color: palette.windowText
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            readonly property string timeLeft: L.jobTimeLeft(row.modelData)
                            width: parent.width
                            text: island.jobs.count === 1 && row.modelData.totalBytes > 0
                                  ? L.formatSize(row.modelData.processedBytes || 0) + " of " + L.formatSize(row.modelData.totalBytes)
                                    + (row.modelData.speed > 0 ? " · " + L.formatSize(row.modelData.speed) + "/s" : "") + (timeLeft ? " · " + timeLeft + " left" : "")
                                  : L.jobVerb(row.modelData) + (timeLeft ? " · " + timeLeft + " left" : "")
                            color: palette.placeholderText
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            width: parent.width
                            height: 3
                            radius: 1.5
                            color: palette.button
                            Rectangle {
                                width: parent.width * (row.modelData.percent || 0) / 100
                                height: parent.height
                                radius: 1.5
                                color: palette.accent
                            }
                        }
                    }
                    Text {
                        id: rowPercent
                        anchors.right: parent.right
                        y: 4
                        text: (row.modelData.percent || 0) + "%"
                        color: palette.placeholderText
                        font.pixelSize: 12
                        font.features: { "tnum": 1 }
                    }
                }
            }
            Text {
                objectName: "jobsMore"
                visible: island.jobs.count > 4
                height: 30
                verticalAlignment: Text.AlignVCenter
                leftPadding: 28
                text: island.tr("+{n} more", { n: island.jobs.count - 3 })
                color: palette.placeholderText
                font.pixelSize: 12
            }
        }
    }

    // Long-running CLI/build commands (cmake, ninja, yay, cargo, rsync, …).
    Slide {
        shown: island.showTask

        Rectangle {
            id: taskTile
            visible: island.mode === "compact"
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            radius: 6
            color: island.jobTile
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 12
                height: 12
                source: "utilities-terminal-symbolic"
                color: island.jobInk
                isMask: true
                SequentialAnimation on opacity {
                    running: island.showTask && island.mode === "compact"
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.4; duration: 900; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                }
            }
        }
        Text {
            objectName: "taskTitle"
            visible: island.mode === "compact"
            anchors.left: taskTile.right
            anchors.leftMargin: 8
            anchors.right: taskElapsed.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: island.tasks.length > 0 ? island.tasks[0].detail : ""
            color: palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: taskElapsed
            objectName: "taskElapsed"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.tasks.length > 0 ? L.formatTime((island.tasks[0].elapsedSec || 0) * 1000000) : ""
            color: island.jobInk
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        // Subtle indeterminate activity shimmer along the bottom edge.
        Item {
            visible: island.mode === "compact"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: 1
            height: 2
            clip: true
            Rectangle {
                width: Math.max(28, parent.width * 0.28)
                height: parent.height
                radius: 1
                color: palette.accent
                opacity: 0.85
                SequentialAnimation on x {
                    running: island.showTask && island.mode === "compact"
                    loops: Animation.Infinite
                    NumberAnimation { from: -40; to: 260; duration: 1500; easing.type: Easing.InOutSine }
                }
            }
        }

        Column {
            objectName: "tasksList"
            visible: island.mode === "peek"
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            anchors.fill: parent
            anchors.topMargin: 11
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            Repeater {
                model: island.mode === "peek" ? island.tasks.slice(0, 4) : []
                delegate: Item {
                    id: taskRow
                    required property var modelData
                    width: parent.width
                    height: 38
                    Rectangle {
                        id: rowTaskTile
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22
                        height: 22
                        radius: 7
                        color: island.jobTile
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 13
                            height: 13
                            source: "utilities-terminal-symbolic"
                            color: island.jobInk
                            isMask: true
                        }
                    }
                    Column {
                        anchors.left: rowTaskTile.right
                        anchors.leftMargin: 10
                        anchors.right: rowTaskTime.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Text {
                            width: parent.width
                            text: taskRow.modelData.name || ""
                            color: palette.windowText
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: taskRow.modelData.detail || ""
                            color: palette.placeholderText
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        id: rowTaskTime
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: L.formatTime((taskRow.modelData.elapsedSec || 0) * 1000000)
                        color: island.jobInk
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }

    // Dedicated left-side priority Split-Pill: low Bluetooth battery (≤ 15%) or live charging status alongside music/timer/jobs.
    Rectangle {
        id: chargingSplitBubble
        objectName: "chargingSplitBubble"
        z: -1
        y: 0
        height: island.barHeight
        width: Math.max(height, chargingSplitContent.implicitWidth + 14)
        radius: height / 2
        property real detach: island.showChargingSplitPill ? 1 : 0
        Behavior on detach {
            NumberAnimation {
                duration: Math.max(0, Math.round((island.showChargingSplitPill ? 460 : 320) * island.animationScale))
                easing.type: Easing.BezierSpline
                easing.bezierCurve: island.showChargingSplitPill ? island.smoothExpandCurve : island.fluidCurve
            }
        }
        x: -(width + 8) * detach
        opacity: island.showChargingSplitPill ? 1 : 0
        scale: island.showChargingSplitPill ? 1.0 : 0.72
        visible: opacity > 0.01
        color: Qt.rgba(island.palette.window.r, island.palette.window.g, island.palette.window.b, island.fillOpacity)
        border.width: 1
        border.color: island.showBtLowSplit
            ? (chargingSplitArea.containsMouse ? Qt.rgba(1.0, 0.42, 0.42, 0.65) : Qt.rgba(1.0, 0.42, 0.42, 0.38))
            : (chargingSplitArea.containsMouse ? Qt.rgba(0.19, 0.82, 0.35, 0.55) : Qt.rgba(0.19, 0.82, 0.35, 0.30))
        Behavior on border.color { ColorAnimation { duration: 180 } }

        Behavior on opacity { NumberAnimation { duration: Math.max(0, Math.round(260 * island.animationScale)); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Math.max(0, Math.round((island.showChargingSplitPill ? 460 : 320) * island.animationScale)); easing.type: Easing.BezierSpline; easing.bezierCurve: island.fluidCurve } }

        Row {
            id: chargingSplitContent
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon {
                visible: island.showBtLowSplit
                anchors.verticalCenter: parent.verticalCenter
                width: 13
                height: 13
                source: island.lowBtDevice ? ((island.lowBtDevice.icon || "preferences-system-bluetooth") + "-symbolic") : "preferences-system-bluetooth"
                fallback: "preferences-system-bluetooth"
                color: "#ff6b6b"
                isMask: true
            }
            Text {
                visible: !island.showBtLowSplit
                anchors.verticalCenter: parent.verticalCenter
                text: "⚡"
                color: "#30d158"
                font.pixelSize: 11
            }
            Text {
                objectName: "chargingSplitText"
                anchors.verticalCenter: parent.verticalCenter
                text: island.showBtLowSplit && island.lowBtDevice ? island.lowBtDevice.battery + "%" : island.battery + "%"
                color: island.showBtLowSplit ? "#ff8a8a" : "#30d158"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        MouseArea {
            id: chargingSplitArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: island.open = true
        }
        QQC.ToolTip.visible: chargingSplitArea.containsMouse
        QQC.ToolTip.text: island.showBtLowSplit && island.lowBtDevice
            ? island.lowBtDevice.name + " · " + island.lowBtDevice.battery + "%"
            : L.batteryTooltip(island.battery, island.batteryState, island.batteryMinutes, island.batteryWatts)
        QQC.ToolTip.delay: 300
    }

    // iOS-style detached Split-Pill satellite bubble on the right when 2+ activities run simultaneously.
    Rectangle {
        id: splitBubble
        objectName: "splitBubble"
        z: -1
        y: 0
        height: island.barHeight
        width: Math.max(height, splitContent.implicitWidth + 16)
        radius: height / 2
        // Normalized detach progress (0 = tucked inside right edge, 1 = 8 px outside). Animating
        // this instead of `x` keeps the bubble locked to `island.width` whenever the main pill
        // resizes (e.g. for lyrics), instead of restarting a 500 ms animation on every frame.
        property real detach: island.showSplitPill ? 1 : 0
        Behavior on detach {
            NumberAnimation {
                duration: Math.max(0, Math.round((island.showSplitPill ? 460 : 320) * island.animationScale))
                easing.type: Easing.BezierSpline
                easing.bezierCurve: island.showSplitPill ? island.smoothExpandCurve : island.fluidCurve
            }
        }
        x: (island.width - width) + (width + 8) * detach
        opacity: island.showSplitPill ? 1 : 0
        scale: island.showSplitPill ? 1.0 : 0.72
        visible: opacity > 0.01
        color: Qt.rgba(island.palette.window.r, island.palette.window.g, island.palette.window.b, island.fillOpacity)
        border.width: island.lightLook || island.translucent || splitArea.containsMouse ? 1 : 0
        border.color: splitArea.containsMouse ? Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.25)
                    : island.lightLook ? Qt.rgba(0, 0, 0, 0.14)
                    : Qt.rgba(1, 1, 1, 0.14)
        Behavior on border.color { ColorAnimation { duration: 180 } }

        Behavior on opacity { NumberAnimation { duration: Math.max(0, Math.round(260 * island.animationScale)); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Math.max(0, Math.round((island.showSplitPill ? 460 : 320) * island.animationScale)); easing.type: Easing.BezierSpline; easing.bezierCurve: island.fluidCurve } }

        Row {
            id: splitContent
            anchors.centerIn: parent
            spacing: 5

            // Secondary = Music
            CoverArt {
                visible: island.secondaryActivity === "music"
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                radius: 6
                source: island.player ? island.artUrl : ""
                fallbackIcon: island.player ? island.player.iconName || island.player.desktopEntry || "" : ""
            }

            // Secondary = Timer
            Kirigami.Icon {
                visible: island.secondaryActivity === "timer"
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: "chronometer"
                color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
                isMask: true
            }
            Text {
                visible: island.secondaryActivity === "timer"
                anchors.verticalCenter: parent.verticalCenter
                text: island.timerText
                color: island.timerTint
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }

            // Secondary = Jobs
            Kirigami.Icon {
                visible: island.secondaryActivity === "jobs"
                anchors.verticalCenter: parent.verticalCenter
                width: 13
                height: 13
                source: "download-symbolic"
                color: island.jobInk
                isMask: true
            }
            Text {
                objectName: "splitJobsText"
                visible: island.secondaryActivity === "jobs"
                anchors.verticalCenter: parent.verticalCenter
                text: (island.jobs.count > 1 ? island.jobs.count + " · " : "") + island.jobs.percent + "%"
                color: island.jobInk
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }

            // Secondary = CLI/Build Task
            Kirigami.Icon {
                visible: island.secondaryActivity === "task"
                anchors.verticalCenter: parent.verticalCenter
                width: 13
                height: 13
                source: "utilities-terminal-symbolic"
                color: island.jobInk
                isMask: true
            }
            Text {
                visible: island.secondaryActivity === "task"
                anchors.verticalCenter: parent.verticalCenter
                text: island.tasks.length > 0 ? L.formatTime((island.tasks[0].elapsedSec || 0) * 1000000) : ""
                color: island.jobInk
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        MouseArea {
            id: splitArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                island.step(1)
                swipePause.restart()
            }
        }
        QQC.ToolTip.visible: splitArea.containsMouse
        QQC.ToolTip.text: island.tr("Click to switch")
        QQC.ToolTip.delay: 400
    }

    Row {
        objectName: "dots"
        visible: island.activities.length > 1 && island.mode === "compact"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3
        spacing: 4
        Repeater {
            model: island.activities.length
            delegate: Rectangle {
                id: dot
                required property int index
                width: 4
                height: 4
                radius: 2
                color: dot.index === island.current % island.activities.length ? palette.windowText : palette.mid
            }
        }
    }

    TourCard { island: island }


    PillMenu { island: island }

    AlertView {
        alert: island.alert
        shown: island.mode === "alert"
        onButtonClicked: key => {
            if (island.alert && island.alert.serverId > 0)
                island.notificationAction(island.alert.serverId, key, island.alert.desktopEntry || "", island.alert.origin || "")
            island.alert = null
        }
    }

    // Mic and camera dots, plus the shelf count; they sit at the right end of the closed pill.
    Row {
        id: indicators
        objectName: "indicators"
        visible: island.showIndicators && (island.mode === "idle" || island.mode === "compact")
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        HoverHandler { id: indicatorHover }
        QQC.ToolTip.visible: indicatorHover.hovered && (island.screenRecording || island.thermalWarning.active || L.privacyText(island.micApps, island.cameraApps) !== "")
        QQC.ToolTip.text: {
            const parts = []
            if (island.screenRecording)
                parts.push(island.tr("Screen recording") + (island.screenRecorder ? " · " + island.screenRecorder : ""))
            if (island.thermalWarning.active) {
                const stats = []
                if (island.cpuTemp >= 0) stats.push(island.cpuTemp + " °C")
                if (island.cpuLoad >= 0) stats.push("CPU " + island.cpuLoad + "%")
                if (island.ramPercent >= 0) stats.push("RAM " + island.ramPercent + "%")
                if (stats.length) parts.push(stats.join(" · "))
            }
            const priv = L.privacyText(island.micApps, island.cameraApps)
            if (priv)
                parts.push(priv)
            return parts.join("\n")
        }
        QQC.ToolTip.delay: 300

        // Compact thermal / load warning badge (only visible under high CPU temp, RAM or CPU load).
        Rectangle {
            objectName: "thermalBadge"
            visible: island.thermalWarning.active
            anchors.verticalCenter: parent.verticalCenter
            width: thermalRow.implicitWidth + 12
            height: 18
            radius: 9
            color: island.thermalWarning.hot ? Qt.rgba(1.0, 0.27, 0.23, 0.22) : Qt.rgba(1.0, 0.62, 0.04, 0.20)
            border.color: island.thermalWarning.hot ? Qt.rgba(1.0, 0.27, 0.23, 0.45) : Qt.rgba(1.0, 0.62, 0.04, 0.42)
            Row {
                id: thermalRow
                anchors.centerIn: parent
                spacing: 4
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 5
                    height: 5
                    radius: 2.5
                    color: island.thermalWarning.hot ? "#ff453a" : "#ff9f0a"
                }
                Text {
                    objectName: "thermalBadgeText"
                    anchors.verticalCenter: parent.verticalCenter
                    text: island.thermalWarning.text
                    color: island.thermalWarning.hot ? "#ff6961" : "#ffb340"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }

        // iOS-style pulsing red screen-recording badge with live elapsed time.
        Rectangle {
            objectName: "recordingBadge"
            visible: island.screenRecording
            anchors.verticalCenter: parent.verticalCenter
            width: recRow.implicitWidth + 12
            height: 18
            radius: 9
            color: Qt.rgba(1.0, 0.27, 0.23, 0.22)
            border.color: Qt.rgba(1.0, 0.27, 0.23, 0.45)
            Row {
                id: recRow
                anchors.centerIn: parent
                spacing: 5
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6
                    height: 6
                    radius: 3
                    color: "#ff453a"
                    SequentialAnimation on opacity {
                        running: island.screenRecording
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.25; duration: 700; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: L.formatTime(island.recordingSeconds * 1000000)
                    color: "#ff6961"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }

        Row {
            visible: island.shelf.length > 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 12
                height: 12
                source: "folder-download-symbolic"
                color: palette.placeholderText
                isMask: true
            }
            Text {
                objectName: "shelfCount"
                anchors.verticalCenter: parent.verticalCenter
                text: island.shelf.length
                color: palette.placeholderText
                font.pixelSize: 11
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            objectName: "micDot"
            visible: island.micApps.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: "#ff9f0a"
        }
        Rectangle {
            objectName: "cameraDot"
            visible: island.cameraApps.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: "#30d158"
        }
    }

    DropArea {
        anchors.fill: parent
        onEntered: drag => drag.accepted = drag.hasUrls && !island.open
        onDropped: drop => island.addToShelf(drop.urls.map(u => String(u)))
    }

    // Opening from the music turn: the pill's cover flies to its place in the panel while the
    // island grows.
    property bool animateOpen: true
    CoverFlyer {
        id: flyer
        island: island
    }
    function landCover() { flyer.land() }
    property bool musicWasShown: false
    onMusicShownChanged: if (musicShown) musicWasShown = true
    function flyCoverIn() {
        if (!animateOpen || !musicWasShown || !panelLoader.item || !island.parent)
            return
        const target = panelLoader.item.coverTarget()
        if (target)
            flyer.fly(art, target, panelLoader.item)
    }

    // Keeps the panel warm in memory briefly after closing so reopening has zero build hitch.
    Timer {
        id: panelUnloadTimer
        interval: 30000
        onTriggered: if (!island.open) panelLoader.active = false
    }

    Loader {
        id: panelLoader
        active: false
        visible: island.open
        clip: true
        opacity: 0
        scale: island.open ? 1.0 : 0.97
        Behavior on scale {
            NumberAnimation {
                duration: Math.max(0, Math.round(380 * island.animationScale))
                easing.type: Easing.BezierSpline
                easing.bezierCurve: island.fluidCurve
            }
        }
        onLoaded: {
            if (!island.open)
                return
            panelReveal.restart()
            island.panelReady()
            island.flyCoverIn()
        }
        SequentialAnimation {
            id: panelReveal
            PauseAnimation { duration: Math.max(0, Math.round(60 * island.animationScale)) }
            NumberAnimation {
                target: panelLoader
                property: "opacity"
                from: 0
                to: 1
                duration: Math.max(0, Math.round(240 * island.animationScale))
                easing.type: Easing.OutCubic
            }
        }
        focus: true
        anchors.fill: parent
        anchors.margins: 18
        anchors.topMargin: 14
        sourceComponent: HomePanel {
            tab: island.requestedTab || "home"
            songClock: island.songClock
            onCloseRequested: island.open = false
            showJoin: island.glances.meetings !== false
            onLinkRequested: url => {
                island.open = false
                island.linkRequested(url)
            }
            shelf: island.shelf
            onShelfChanged: island.shelf = shelf
            links: island.links
            colors: island.colors
            onColorPickRequested: {
                island.open = false
                island.colorPickRequested()
            }
            onCopyRequested: text => island.copyRequested(text)
            clipboard: island.clipboard
            notes: island.notes
            todos: island.todos
            updatePackages: island.updatePackages
            btDevices: island.btDevices
            onUpgradeRequested: {
                island.open = false
                island.upgradeRequested()
            }
            lyrics: island.lyrics
            holidays: island.holidays
            observances: island.observances
            mondayFirst: island.mondayFirst
            history: island.history
            newNotifications: island.newNotifications
            onNotificationsLeft: island.notificationsLeft()
            onNotificationClicked: (entry, origin) => {
                island.open = false
                island.notificationClicked(entry, origin)
            }
            extraTool: island.extraTool
            onExtraToolChanged: island.extraTool = extraTool
            player: island.player
            playerChoices: island.playerChoices
            onPlayerPicked: p => island.playerPicked(p)
            artUrl: island.artUrl
            musicTint: island.coverTinted ? island.coverTint : palette.brightText
            accentTint: island.musicTint
            timer: island.timer
            weather: island.weather
            calendar: island.calendar
            showQuickButtons: island.systemControls
            quickHidden: island.quickHidden
            showTime: island.panelTime
            showDate: island.panelDate
            sound: island.sound
            onSettingsRequested: {
                island.open = false
                island.settingsRequested()
            }
        }
    }
}
