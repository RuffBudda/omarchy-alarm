import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
import "AlarmLogic.js" as Logic

Ui.BarWidget {
  id: root
  moduleName: "io.github.ruffbudda.alarm"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property var service: bar && bar.shell ? bar.shell.serviceFor("io.github.ruffbudda.alarm") : null
  // Your alarms. Only these can change.
  property var alarms: service ? service.alarms : []
  // Your alarms and the calendar alarms, sorted by time.
  readonly property var listAlarms: service ? service.allAlarms : []
  readonly property var nextAlarm: listAlarms.length > 0 ? listAlarms[0] : null

  // Settings. Set them with: omarchy bar set io.github.ruffbudda.alarm <key> <value>
  readonly property int snoozeMinutes: Math.max(1, Math.floor(Number(setting("snoozeMinutes", 5)) || 5))
  readonly property int minuteStep: Math.max(1, Math.min(30, Math.floor(Number(setting("minuteStep", 5)) || 5)))
  readonly property var presets: {
    var raw = setting("presets", [15, 30, 60, 120])
    var list = (Array.isArray(raw) ? raw : String(raw).split(","))
      .map(function(v) { return Math.floor(Number(v)) })
      .filter(function(v) { return v > 0 && v <= 7 * 24 * 60 })
    return list.length > 0 ? list.slice(0, 6) : [15, 30, 60, 120]
  }
  readonly property string soundSetting: String(setting("sound", ""))
  readonly property bool notifySetting: setting("notify", false) === true || setting("notify", false) === "true"
  // One .ics link or path, or a list of them.
  readonly property var calendarSetting: setting("calendar", "")
  readonly property int calendarLead: Math.max(0, Math.min(120, Math.floor(Number(setting("calendarLead", 5))) || 0))
  readonly property int calendarRefresh: {
    var minutes = Math.floor(Number(setting("calendarRefresh", 5)))
    return Number.isFinite(minutes) ? Math.max(1, Math.min(1440, minutes)) : 5
  }
  readonly property string calendarDefault: setting("calendarDefault", "off") === "on" ? "on" : "off"
  readonly property string clockSetting: {
    var c = String(setting("clock", "auto"))
    return c === "12h" || c === "24h" ? c : "auto"
  }

  // Give the settings to the service. The overlay and the alarm sound use them.
  Binding { target: root.service; property: "snoozeMinutes"; value: root.snoozeMinutes; when: !!root.service }
  Binding { target: root.service; property: "sound"; value: root.soundSetting; when: !!root.service }
  Binding { target: root.service; property: "notify"; value: root.notifySetting; when: !!root.service }
  Binding { target: root.service; property: "clock"; value: root.clockSetting; when: !!root.service }
  Binding { target: root.service; property: "calendarSetting"; value: root.calendarSetting; when: !!root.service }
  Binding { target: root.service; property: "calendarLead"; value: root.calendarLead; when: !!root.service }
  Binding { target: root.service; property: "calendarRefresh"; value: root.calendarRefresh; when: !!root.service }

  Binding { target: root.service; property: "calendarDefault"; value: root.calendarDefault; when: !!root.service }

  readonly property bool use12h: service ? service.use12h : false

  readonly property color barForeground: bar ? bar.barForeground : Commons.Color.foreground
  readonly property string alarmIcon: "\u{F0020}"
  readonly property color fg: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent

  property bool popupOpen: false
  // The shell uses open(), close() and opened for: omarchy-shell shell toggle <id>
  readonly property bool opened: popupOpen
  property int pickHour: 0
  property int pickMinute: 0
  property int presetMinutes: 0
  property var repeatDays: []
  property string editingId: ""
  // The part of the big clock that the arrow keys change: "hour" or "minute".
  property string selectedPart: "hour"
  // The time of the alarm in the form before the user changed it, or 0.
  property real editingAt: 0
  // The time that the user typed at the start of the note, or null.
  property var typed: null
  property real now: Date.now()

  function close() { popupOpen = false }
  function open() { if (!popupOpen) openPanel() }
  function hhmm(ms) { return service ? service.formatTime(ms) : new Date(ms).toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), "HH:mm") }
  function daysLabel(days) { return service ? service.daysLabel(days) : "" }
  // A calendar alarm shows the start time of its meeting.
  function shownAt(alarm) { return alarm.calendar ? alarm.start : alarm.at }

  function setPick(ms) {
    var d = new Date(ms)
    pickHour = d.getHours()
    pickMinute = d.getMinutes()
  }

  function resetForm() {
    now = Date.now()
    // Set the start time to 30 minutes from now. Round it up to the next step mark.
    var d = new Date(now + 30 * 60 * 1000)
    d.setMinutes(Math.ceil(d.getMinutes() / minuteStep) * minuteStep, 0, 0)
    setPick(d.getTime())
    presetMinutes = 0
    repeatDays = []
    editingId = ""
    editingAt = 0
    selectedPart = "hour"
    typed = null
  }

  function openPanel() {
    if (!bar) return
    if (!popupLoader.item)
      popupLoader.setSource(Qt.resolvedUrl("AlarmPanel.qml"), { widget: root })
    if (!popupLoader.item) return
    resetForm()
    popupOpen = true
    if (service) service.refreshCalendarOnOpen()
  }

  // Put an alarm in the form, so that the user can change it.
  function edit(alarm) {
    if (alarm.calendar) return
    if (!alarms.some(function(a) { return a.id === alarm.id })) return
    now = Date.now()
    setPick(alarm.at)
    presetMinutes = 0
    repeatDays = Logic.sortedDays(alarm.days)
    editingId = alarm.id
    editingAt = alarm.at
    typed = null
    if (popupLoader.item) popupLoader.item.setNote(alarm.note)
  }

  function cancelEdit() {
    resetForm()
    if (popupLoader.item) popupLoader.item.setNote("")
  }

  function noteChanged(text) {
    now = Date.now()
    typed = Logic.parseWhen(text, now)
  }

  // The time of the alarm that the form makes now.
  function formEpoch() {
    // If the user did not change the time of the alarm, keep its time.
    // Thus, an alarm that is days away does not move to an earlier day.
    if (editingId !== "" && editingAt > now && !typed && presetMinutes === 0) {
      let was = new Date(editingAt)
      let sameTime = was.getHours() === pickHour && was.getMinutes() === pickMinute
      let alarm = alarms.filter(function(a) { return a.id === editingId })[0]
      if (sameTime && alarm && Logic.sameDays(alarm.days, repeatDays)) return editingAt
    }
    var at
    if (typed) at = typed.at
    else if (presetMinutes > 0) at = now + presetMinutes * 60 * 1000
    else at = Logic.nextOccurrence(pickHour, pickMinute, [], now)
    if (repeatDays.length > 0) {
      let d = new Date(at)
      at = Logic.nextOccurrence(d.getHours(), d.getMinutes(), repeatDays, now)
    }
    return at
  }

  function dayOffset(ms) {
    var a = new Date(now); a.setHours(0, 0, 0, 0)
    var b = new Date(ms); b.setHours(0, 0, 0, 0)
    return Math.round((b.getTime() - a.getTime()) / 86400000)
  }

  function timeLeft(ms) {
    var mins = Math.max(1, Math.ceil((ms - now) / 60000))
    if (mins < 60) return strings.tn("left.min", mins).arg(Commons.I18n.formatNumber(mins))
    if (mins < 24 * 60) return strings.t("left.hm").arg(Commons.I18n.formatNumber(Math.floor(mins / 60)))
      .arg(Commons.I18n.formatNumber(mins % 60))
    return strings.t("left.dh").arg(Commons.I18n.formatNumber(Math.floor(mins / 1440)))
      .arg(Commons.I18n.formatNumber(Math.floor((mins % 1440) / 60)))
  }

  function usePreset(minutes) {
    now = Date.now()
    setPick(now + minutes * 60 * 1000)
    presetMinutes = minutes
  }

  function toggleDay(day) {
    var list = repeatDays.slice()
    var i = list.indexOf(day)
    if (i === -1) list.push(day)
    else list.splice(i, 1)
    repeatDays = Logic.sortedDays(list)
  }

  // Add the alarm, or save the changes to the alarm in the form.
  function submit(text) {
    now = Date.now()
    var parsed = Logic.parseWhen(text, now)
    typed = parsed
    var note = parsed ? parsed.rest : text
    var at = formEpoch()
    if (service && at > now) {
      if (editingId !== "") service.update(editingId, at, note, repeatDays)
      else service.add(at, note, repeatDays)
    }
    close()
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Timer {
    interval: 10000
    repeat: true
    running: root.popupOpen
    onTriggered: root.now = Date.now()
  }

  Ui.WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    foreground: root.barForeground
    text: {
      if (!root.nextAlarm) return root.alarmIcon
      // The icon is wide in the bar font. An en space keeps it clear of the time.
      var gap = root.vertical ? "\n" : "\u2002"
      return root.alarmIcon + gap + root.hhmm(root.shownAt(root.nextAlarm))
    }
    active: !!root.nextAlarm
    dimmed: !root.nextAlarm
    tooltipText: {
      if (!root.nextAlarm) return strings.t("tooltip.off")
      var a = root.nextAlarm
      var at = root.hhmm(root.shownAt(a))
      var line = a.note ? strings.t("tooltip.nextWithNote").arg(at).arg(a.note)
        : strings.t("tooltip.next").arg(at)
      if (a.calendar) return line + "\n" + strings.t("tooltip.calendar").arg(root.hhmm(a.at))
      var days = root.daysLabel(a.days)
      return days !== "" ? line + "\n" + strings.t("tooltip.repeat").arg(days) : line
    }
    onPressed: {
      if (root.popupOpen) root.close()
      else root.openPanel()
    }
  }

  Loader { id: popupLoader }
}
