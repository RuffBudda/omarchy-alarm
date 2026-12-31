import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui

Ui.BarWidget {
  id: root
  moduleName: "io.github.ruffbudda.alarm"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property var service: bar && bar.shell ? bar.shell.serviceFor("io.github.ruffbudda.alarm") : null
  property var alarms: service ? service.alarms : []
  readonly property var nextAlarm: alarms.length > 0 ? alarms[0] : null
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)

  readonly property color barForeground: bar ? bar.barForeground : Commons.Color.foreground
  readonly property string alarmIcon: "\u{F078E}"
  readonly property color fg: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent

  property bool popupOpen: false
  property int pickHour: 0
  property int pickMinute: 0
  property int presetMinutes: 0
  property real now: Date.now()

  function close() { popupOpen = false }
  function hhmm(ms) { return new Date(ms).toLocaleTimeString(root.locale, "HH:mm") }

  function setPick(ms) {
    var d = new Date(ms)
    pickHour = d.getHours()
    pickMinute = d.getMinutes()
  }

  function openPanel() {
    if (!bar) return
    if (!popupLoader.item)
      popupLoader.setSource(Qt.resolvedUrl("AlarmPanel.qml"), { widget: root })
    if (!popupLoader.item) return
    now = Date.now()
    // Set the start time to 30 minutes from now. Round it up to the next five-minute mark.
    var d = new Date(now + 30 * 60 * 1000)
    d.setMinutes(Math.ceil(d.getMinutes() / 5) * 5, 0, 0)
    setPick(d.getTime())
    presetMinutes = 0
    popupOpen = true
  }

  // If the selected time has passed today, use the same time tomorrow.
  function pickedEpoch() {
    var d = new Date(now)
    d.setHours(pickHour, pickMinute, 0, 0)
    if (d.getTime() <= now) d.setDate(d.getDate() + 1)
    return d.getTime()
  }

  function isTomorrow(ms) { return new Date(ms).getDate() !== new Date(now).getDate() }

  function timeLeft(ms) {
    var mins = Math.max(1, Math.ceil((ms - now) / 60000))
    if (mins < 60) return strings.tn("left.min", mins).arg(Commons.I18n.formatNumber(mins))
    return strings.t("left.hm").arg(Commons.I18n.formatNumber(Math.floor(mins / 60)))
      .arg(Commons.I18n.formatNumber(mins % 60))
  }

  function usePreset(minutes) {
    now = Date.now()
    setPick(now + minutes * 60 * 1000)
    presetMinutes = minutes
  }

  function addAlarm(note) {
    now = Date.now()
    var at = presetMinutes > 0 ? now + presetMinutes * 60 * 1000 : pickedEpoch()
    if (service) service.add(at, note)
    presetMinutes = 0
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
      var gap = root.vertical ? "\n" : " "
      var time = root.hhmm(root.nextAlarm.at)
      var extra = root.alarms.length - 1
      return root.alarmIcon + gap + time + (extra > 0 ? gap + "+" + Commons.I18n.formatNumber(extra) : "")
    }
    active: !!root.nextAlarm
    dimmed: !root.nextAlarm
    tooltipText: !root.nextAlarm ? strings.t("tooltip.off")
      : (root.nextAlarm.note ? strings.t("tooltip.nextWithNote").arg(root.hhmm(root.nextAlarm.at)).arg(root.nextAlarm.note)
        : strings.t("tooltip.next").arg(root.hhmm(root.nextAlarm.at)))
    onPressed: {
      if (root.popupOpen) root.close()
      else root.openPanel()
    }
  }

  Loader { id: popupLoader }
}
