import QtQuick
import QtQml.WorkerScript
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons as Commons
import qs.Ui as Ui
import "AlarmLogic.js" as Logic
import "CalendarLogic.js" as Calendar

Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/omarchy-alarm"
  readonly property int maxNoteLength: 300
  readonly property int maxAlarms: 50
  // Show a missed alarm for up to six hours after its set time.
  readonly property int missedGraceMs: 6 * 60 * 60 * 1000

  // The bar widget sets these values from its settings.
  property int snoozeMinutes: 5
  property string sound: ""
  property bool notify: false
  property string clock: "auto"
  // Calendar links (.ics). The bar widget sets calendarSetting from the "calendar" setting.
  // Private links go in calendarsFile. That file is outside the shell settings,
  // so the links do not go into a dotfiles repo.
  property var calendarSetting: ""
  readonly property string calendarsFile: Quickshell.env("HOME") + "/.config/omarchy-alarm/calendars"
  property string calendarsText: ""
  readonly property var calendarEntries: Calendar.sourceEntries(calendarsText)
  readonly property var calendarSources: Calendar.normalizeSources(
    calendarEntries.map(function(entry) { return entry.src })
      .concat(Calendar.normalizeSources(calendarSetting, Quickshell.env("HOME"))),
    Quickshell.env("HOME"))
  property int calendarLead: 5
  property int calendarRefresh: 5
  property string calendarDefault: "off"

  readonly property bool use12h: clock === "12h"
    || (clock !== "24h" && /a/i.test(Qt.locale(Commons.I18n.formatLocale).timeFormat(Locale.ShortFormat)))

  property var alarms: []
  property var ringingAlarms: []
  readonly property bool ringing: ringingAlarms.length > 0
  // Alarms made from calendar meetings. They are not in the alarm file.
  property var calendarAlarms: []
  property var calendarMeetings: []
  property var calendarChoices: ({ series: {}, one: {} })
  property real lastCalendarFetch: 0
  // The calendar alarms that rang already: [{ id, at }].
  property var fired: []
  // Your alarms and the calendar alarms, sorted by time.
  readonly property var allAlarms: Logic.sortAlarms(alarms.concat(calendarAlarms))
  readonly property bool armed: allAlarms.length > 0
  readonly property var next: armed ? allAlarms[0] : null

  // Calendar status, for the panel.
  property int calendarFailed: 0
  property bool calendarLoading: false
  // A meeting rings if it started less than this time ago.
  readonly property int calendarGraceMs: 15 * 60 * 1000
  // url -> { meetings }: the meetings of each calendar, from its last load.
  // The worker finds them from one hour ago to three days ahead.
  property var calendarCache: ({})
  property int parseToken: 0
  property var pendingParse: null
  property var fetchQueue: []
  property int fetchFailures: 0
  property bool fetchAgain: false
  property string sourcesKey: ""

  property bool stateReady: false
  property bool loaded: false
  property string lastWritten: ""

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function cleanNote(text) { return Logic.cleanNote(text, maxNoteLength) }

  function add(epochMs, text, days) {
    var t = Math.floor(Number(epochMs) || 0)
    if (!loaded || t <= Date.now() || alarms.length >= maxAlarms) return ""
    var id = String(Date.now()) + "-" + Math.floor(Math.random() * 1e6)
    alarms = Logic.sortAlarms(alarms.concat([{ id: id, at: t, note: cleanNote(text), days: Logic.sortedDays(days) }]))
    save()
    return id
  }

  // Replace an alarm. Keep its id.
  function update(id, epochMs, text, days) {
    var t = Math.floor(Number(epochMs) || 0)
    if (!loaded || t <= Date.now()) return false
    var found = false
    var list = alarms.map(function(a) {
      if (a.id !== id) return a
      found = true
      return { id: a.id, at: t, note: cleanNote(text), days: Logic.sortedDays(days) }
    })
    if (!found) return false
    alarms = Logic.sortAlarms(list)
    save()
    return true
  }

  function remove(id) {
    alarms = alarms.filter(function(a) { return a.id !== id })
    save()
  }

  function dismiss() {
    if (!ringing) return
    ringingAlarms = []
    save()
  }

  // Snooze makes one-time copies. A repeating alarm keeps its next time.
  function snooze() {
    if (!ringing) return
    var later = Date.now() + snoozeMinutes * 60 * 1000
    var again = ringingAlarms.map(function(a, i) {
      return { id: String(Date.now()) + "-s" + i, at: later, note: a.note, days: [] }
    })
    ringingAlarms = []
    alarms = Logic.sortAlarms(alarms.concat(again))
    save()
  }

  function check() {
    if (!loaded) return
    var now = Date.now()
    var due = []
    var result = Logic.takeDue(alarms, now)
    if (result) {
      alarms = result.alarms
      due = result.due
    }
    // Calendar alarms ring one time. Missed meetings go away.
    var calDue = calendarAlarms.filter(function(a) { return a.at <= now && a.start > now - calendarGraceMs })
    if (calDue.length > 0) {
      fired = fired.concat(calDue.map(function(a) { return { id: a.id, at: a.start } }))
        .filter(function(f) { return f.at >= now - 2 * 86400000 }).slice(-500)
      due = due.concat(calDue.map(function(a) {
        return { id: a.id, at: a.start, note: a.note, days: [], calendar: true }
      }))
    }
    var keep = calendarAlarms.filter(function(a) { return a.at > now && a.start > now - calendarGraceMs })
    if (keep.length !== calendarAlarms.length) calendarAlarms = keep
    if (due.length > 0) {
      ringingAlarms = ringingAlarms.concat(due)
      save()
      announce(due)
    }
    schedule()
  }

  // Make the calendar alarms again from the calendars that are loaded.
  function rebuildCalendar() {
    if (!loaded) return
    var now = Date.now()
    var meetings = []
    var labels = {}
    var home = Quickshell.env("HOME")
    calendarEntries.forEach(function(entry) {
      var url = Calendar.normalizeSources([entry.src], home)[0]
      if (url && !Object.prototype.hasOwnProperty.call(labels, url)) labels[url] = entry.label
    })
    var lead = Math.max(0, calendarLead) * 60 * 1000
    var seen = {}
    calendarChoices = Logic.cleanCalendarChoices(calendarChoices, now)
    calendarSources.forEach(function(url) {
      var cached = calendarCache[url]
      if (!cached || !Array.isArray(cached.meetings)) return
      cached.meetings.forEach(function(found) {
        if (found.start < now - calendarGraceMs || found.start > now + 2 * 86400000 || seen[found.id]) return
        seen[found.id] = true
        var m = Object.assign({}, found)
        m.at = m.start - lead
        m.note = cleanNote(m.note)
        m.label = labels[url] || ""
        m.days = []
        m.calendar = true
        m.enabled = Calendar.meetingEnabled(m, calendarChoices, calendarDefault === "on")
        meetings.push(m)
      })
    })
    calendarMeetings = Logic.sortAlarms(meetings)
    calendarAlarms = Calendar.alarmsFrom(calendarMeetings, lead, fired, now, calendarGraceMs)
    check()
  }

  function setMeeting(key, on, entireSeries) {
    if (!loaded || typeof on !== "boolean") return false
    var now = Date.now()
    var meeting = calendarMeetings.find(function(m) { return m.key === key && m.start >= now })
    if (!meeting) return false
    var choices = Logic.cleanCalendarChoices(calendarChoices, now)
    // A single meeting uses its UID so its choice stays when it moves.
    if (!meeting.recurring || entireSeries) {
      delete choices.series[meeting.uid]
      Object.defineProperty(choices.series, meeting.uid, {
        value: on, enumerable: true, writable: true, configurable: true
      })
      if (meeting.recurring) {
        // Apply the new choice to every instance, including earlier exceptions.
        Object.keys(choices.one).forEach(function(instanceKey) {
          if (instanceKey.slice(0, instanceKey.lastIndexOf("@")) === meeting.uid)
            delete choices.one[instanceKey]
        })
      }
    } else {
      delete choices.one[key]
      choices.one[key] = { on: on, start: meeting.start }
    }
    calendarChoices = choices
    save()
    rebuildCalendar()
    return true
  }

  function refreshCalendarOnOpen() {
    rebuildCalendar()
    if (!calendarLoading && (lastCalendarFetch === 0 || Date.now() - lastCalendarFetch > 60000))
      fetchCalendars()
  }

  // Load each calendar link, one at a time. Do not write the links to the log:
  // a calendar link can work as a password.
  function fetchCalendars() {
    if (calendarSources.length === 0) return
    if (fetcher.running || fetchQueue.length > 0) { fetchAgain = true; return }
    fetchFailures = 0
    calendarLoading = true
    fetchQueue = calendarSources.slice()
    fetchNext()
  }

  function fetchNext() {
    if (fetchQueue.length === 0) {
      calendarLoading = false
      calendarFailed = fetchFailures
      if (fetchFailures === 0 && !fetchAgain) lastCalendarFetch = Date.now()
      rebuildCalendar()
      if (fetchAgain) { fetchAgain = false; fetchCalendars() }
      return
    }
    // The link goes to curl on stdin (--config -), not in the arguments: a
    // calendar link can work as a password. Only https, also for each redirect.
    var config = Calendar.curlConfig(fetchQueue[0])
    if (config === "") { fetchDone(-1, ""); return }
    fetcher.config = config
    fetcher.stdinEnabled = true
    fetcher.command = ["curl", "-q", "-fsL", "--max-time", "30", "--max-filesize", "10485760",
      "--proto", "=https,file", "--proto-redir", "=https", "--config", "-"]
    fetcher.running = true
  }

  function fetchDone(exitCode, text) {
    var url = fetchQueue[0]
    var n = calendarSources.indexOf(url) + 1
    if (n === 0) {
      fetchQueue = fetchQueue.slice(1)
      fetchNext()
      return
    }
    if (exitCode === 0 && text.indexOf("BEGIN:VCALENDAR") !== -1) {
      // Read the calendar on the worker thread. parsed() goes on with the queue.
      const now = Date.now()
      parseToken = parseToken + 1
      pendingParse = { token: parseToken, text: text, from: now - 60 * 60 * 1000, to: now + 3 * 86400000 }
      sendParse()
      return
    }
    if (exitCode === 0) console.warn("omarchy-alarm: calendar " + n + " is not an iCalendar file")
    else console.warn("omarchy-alarm: could not load calendar " + n + " (curl exit " + exitCode + ")")
    calendarDone(false)
  }

  // Send the waiting calendar text to the worker when the worker is ready.
  function sendParse() {
    if (pendingParse === null || !calendarWorker.ready) return
    const msg = pendingParse
    pendingParse = null
    calendarWorker.sendMessage(msg)
  }

  function parsed(reply) {
    if (!reply || reply.token !== parseToken || fetchQueue.length === 0) return
    var url = fetchQueue[0]
    var n = calendarSources.indexOf(url) + 1
    if (reply.ok && n > 0) {
      let cache = Object.assign({}, calendarCache)
      cache[url] = { meetings: reply.meetings }
      calendarCache = cache
      if (reply.truncated) console.warn("omarchy-alarm: calendar " + n + " is too large; some meetings are left out")
    } else if (!reply.ok) {
      console.warn("omarchy-alarm: calendar " + n + " is not an iCalendar file")
    }
    calendarDone(reply.ok)
  }

  // A calendar that did not load keeps the meetings from its last load.
  function calendarDone(ok) {
    if (!ok) fetchFailures = fetchFailures + 1
    fetchQueue = fetchQueue.slice(1)
    fetchNext()
  }

  onCalendarSourcesChanged: {
    var key = JSON.stringify(calendarSources)
    if (key === sourcesKey) { rebuildCalendar(); return }
    sourcesKey = key
    var cache = {}
    calendarSources.forEach(function(url) { if (calendarCache[url]) cache[url] = calendarCache[url] })
    calendarCache = cache
    calendarFailed = 0
    lastCalendarFetch = 0
    rebuildCalendar()
    fetchCalendars()
  }
  onCalendarLeadChanged: rebuildCalendar()
  onCalendarDefaultChanged: rebuildCalendar()

  // Play the sound and send a notification, if the settings ask for them.
  function announce(due) {
    if (sound !== "" && !player.running) {
      player.command = ["pw-play", sound]
      player.running = true
    }
    if (notify) {
      for (let i = 0; i < due.length; i++)
        Quickshell.execDetached(["notify-send", "-a", "Alarm", "-u", "critical",
          due[i].note || strings.t("overlay.label"), hhmm(due[i].at)])
    }
  }

  // Wait until the next alarm. Wake at least every 30 seconds, so that a
  // resume from sleep or a clock change does not cause a late alarm.
  function schedule() {
    var list = alarms.concat(calendarAlarms)
    if (list.length === 0) { tick.stop(); return }
    var first = list[0].at
    for (let i = 1; i < list.length; i++) first = Math.min(first, list[i].at)
    tick.interval = Math.max(50, Math.min(30000, first - Date.now()))
    tick.restart()
  }

  onAlarmsChanged: schedule()
  onCalendarAlarmsChanged: schedule()

  function save() {
    if (!loaded) return
    lastWritten = Logic.serialize(alarms, ringingAlarms, fired, calendarChoices)
    stateFile.setText(lastWritten)
  }

  function load(raw) {
    loaded = true
    if (raw === lastWritten) return
    lastWritten = raw
    var state = { alarms: [], ringing: [], fired: [], calendarChoices: { series: {}, one: {} } }
    try {
      state = Logic.parseState(raw, Date.now(), missedGraceMs, maxAlarms, maxNoteLength)
    } catch (e) {
      console.warn("omarchy-alarm: could not read alarm.json: " + e)
    }
    alarms = state.alarms
    ringingAlarms = state.ringing
    fired = state.fired
    calendarChoices = state.calendarChoices
    rebuildCalendar()
  }

  // Read a time such as "14:30", "2:30pm", "20m" or "1h30".
  function parseWhen(text) { return Logic.parseWhen(text, Date.now()) }

  function formatTime(ms) {
    return new Date(ms).toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), use12h ? "h:mm AP" : "HH:mm")
  }

  // Name the repeat days: "Every day", "Weekdays", or short day names.
  function daysLabel(days) {
    var list = Logic.sortedDays(days)
    if (list.length === 0) return ""
    if (list.length === 7) return strings.t("repeat.daily")
    if (Logic.sameDays(list, [1, 2, 3, 4, 5])) return strings.t("repeat.weekdays")
    if (Logic.sameDays(list, [0, 6])) return strings.t("repeat.weekends")
    var loc = Qt.locale(Commons.I18n.formatLocale)
    var first = loc.firstDayOfWeek % 7
    var names = []
    for (let i = 0; i < 7; i++) {
      let d = (first + i) % 7
      if (list.indexOf(d) !== -1) names.push(loc.dayName(d, Locale.ShortFormat))
    }
    return names.join(", ")
  }

  function hhmm(ms) { return formatTime(ms) }

  Timer {
    id: tick
    repeat: false
    onTriggered: root.check()
  }

  // Load the calendars again at each refresh time.
  Timer {
    interval: Math.max(1, root.calendarRefresh) * 60 * 1000
    repeat: true
    running: root.loaded && root.calendarSources.length > 0
    onTriggered: root.fetchCalendars()
  }

  Process {
    id: fetcher
    property string config: ""
    stdout: StdioCollector { id: fetchOutput }
    onStarted: {
      write(config)
      config = ""
      stdinEnabled = false
    }
    onExited: function(exitCode) { root.fetchDone(exitCode, fetchOutput.text) }
  }

  WorkerScript {
    id: calendarWorker
    source: "CalendarWorker.js"
    onReadyChanged: root.sendParse()
    onMessage: function(reply) { root.parsed(reply) }
  }

  Process {
    id: player
    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn("omarchy-alarm: pw-play could not play " + root.sound + " (exit " + exitCode + ")")
    }
  }

  // Make the state folder before the alarm file loads.
  Process {
    running: true
    command: ["mkdir", "-p", "-m", "700", "--", root.stateDir]
    onExited: function(exitCode) {
      if (exitCode === 0) root.stateReady = true
      else console.warn("omarchy-alarm: could not make " + root.stateDir)
    }
  }

  // Commands: omarchy-shell alarm add "14:30" "Note", list, dismiss, snooze.
  IpcHandler {
    target: "alarm"
    function add(when: string, note: string): string {
      if (!root.loaded) return "error: the alarm file is not ready"
      var parsed = root.parseWhen(when)
      if (!parsed || parsed.rest !== "") return "error: use a time such as 14:30, 2:30pm, 20m or 1h30"
      if (root.alarms.length >= root.maxAlarms) return "error: too many alarms"
      return root.add(parsed.at, note, []) !== "" ? "ok " + root.formatTime(parsed.at) : "error: could not add the alarm"
    }
    function list(): string {
      var now = Date.now()
      var meetings = root.calendarMeetings.filter(function(m) { return m.start >= now })
      return JSON.stringify({ alarms: root.alarms, calendar: meetings, ringing: root.ringingAlarms })
    }
    function setMeeting(key: string, on: bool): string {
      return root.setMeeting(key, on, false) ? "ok" : "error: meeting not found"
    }
    function dismiss(): string { root.dismiss(); return "ok" }
    function snooze(): string { root.snooze(); return "ok" }
  }

  FileView {
    id: stateFile
    path: root.stateReady ? root.stateDir + "/alarm.json" : ""
    preload: true
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.load(text())
    onLoadFailed: function(error) {
      if (root.stateReady && error === FileViewError.FileNotFound) {
        root.loaded = true
        root.rebuildCalendar()
      }
    }
  }

  FileView {
    path: root.calendarsFile
    preload: true
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.calendarsText = text()
    onLoadFailed: root.calendarsText = ""
  }

  Variants {
    model: root.ringing ? Quickshell.screens : []

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData

      // Give the keyboard focus to the active screen.
      readonly property bool primary: {
        var focused = Hyprland.focusedMonitor
        if (focused) return focused.name === modelData.name
        return Quickshell.screens.indexOf(modelData) === 0
      }
      readonly property color alertColor: Commons.Color.urgent || "#d0101c"
      readonly property color alertText: Commons.Util.luminance(alertColor) > 0.23 ? "#000000" : "#ffffff"
      readonly property var first: root.ringingAlarms.length > 0 ? root.ringingAlarms[0] : null
      readonly property var others: root.ringingAlarms.slice(1)
      readonly property int margin: Math.round(Math.min(width, height) * 0.06)

      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "omarchy-alarm"
      WlrLayershell.keyboardFocus: primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

      // The full screen is the theme urgent color.
      Rectangle {
        anchors.fill: parent
        color: win.alertColor
        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity { NumberAnimation { duration: Commons.Style.duration(180); easing.type: Easing.OutCubic } }

        // Make the background brighter and darker slowly while the alarm shows.
        Rectangle {
          anchors.fill: parent
          color: "#000000"
          opacity: 0
          SequentialAnimation on opacity {
            loops: Animation.Infinite
            running: Commons.Style.duration(1000) > 0
            NumberAnimation { from: 0; to: 0.22; duration: Commons.Style.duration(1400); easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.22; to: 0; duration: Commons.Style.duration(1400); easing.type: Easing.InOutSine }
          }
        }

        MouseArea { anchors.fill: parent }

        Item {
          anchors.fill: parent
          focus: true
          Component.onCompleted: forceActiveFocus()
          // Esc snoozes the alarm. Block all other keys.
          // Only a click on Dismiss closes the alarm, so a key push by
          // accident cannot cause a missed alarm.
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape && !event.isAutoRepeat) root.snooze()
            event.accepted = true
          }
        }

        Text {
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.margins: win.margin
          textFormat: Text.PlainText
          text: strings.t(win.first && win.first.calendar ? "overlay.calendar" : "overlay.label").toUpperCase()
          color: win.alertText
          opacity: 0.6
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.heading
          font.bold: true
          font.letterSpacing: Commons.Style.font.heading * 0.3
        }

        // The time of the alarm, very large. The alarm name is below it.
        Column {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: win.margin
          anchors.rightMargin: win.margin
          spacing: Math.round(win.height * 0.01)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Commons.Style.font.display
            text: win.first ? root.hhmm(win.first.at) : ""
            color: win.alertText
            font.family: Commons.Style.font.family
            font.pixelSize: Math.round(win.height * 0.3)
            font.bold: true
            font.letterSpacing: -Math.round(win.height * 0.006)
          }

          Text {
            width: parent.width
            visible: !!win.first && win.first.note !== ""
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: win.first ? win.first.note : ""
            color: win.alertText
            font.family: Commons.Style.font.family
            font.pixelSize: Math.round(win.height * 0.065)
            font.bold: true
          }

          // Other alarms that ring at the same time.
          Repeater {
            model: win.others
            Text {
              required property var modelData
              width: parent.width
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: strings.t("overlay.other").arg(root.hhmm(modelData.at)).arg(modelData.note || strings.t("overlay.label"))
              color: win.alertText
              opacity: 0.75
              font.family: Commons.Style.font.family
              font.pixelSize: Math.round(win.height * 0.03)
            }
          }
        }

        Text {
          anchors.left: parent.left
          anchors.bottom: parent.bottom
          anchors.margins: win.margin
          textFormat: Text.PlainText
          text: strings.t("overlay.hint")
          color: win.alertText
          opacity: 0.6
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.body
        }

        Row {
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.margins: win.margin
          spacing: Commons.Style.space(12)

          Ui.Button {
            text: strings.t("overlay.snooze").arg(root.snoozeMinutes)
            foreground: win.alertColor
            accent: win.alertColor
            background: win.alertText
            fontSize: Commons.Style.font.heading
            horizontalPadding: Commons.Style.space(22)
            verticalPadding: Commons.Style.space(12)
            onClicked: root.snooze()
          }
          Ui.Button {
            text: strings.t("overlay.dismiss")
            foreground: win.alertText
            accent: win.alertText
            background: Qt.rgba(win.alertText.r, win.alertText.g, win.alertText.b, 0.12)
            fontSize: Commons.Style.font.heading
            horizontalPadding: Commons.Style.space(22)
            verticalPadding: Commons.Style.space(12)
            onClicked: root.dismiss()

            // The theme border is too thin on the alarm color. Draw a clear border.
            Rectangle {
              anchors.fill: parent
              color: "transparent"
              radius: parent.radius
              border.width: Math.max(2, Math.round(win.height * 0.002))
              border.color: win.alertText
            }
          }
        }
      }
    }
  }
}
