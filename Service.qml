import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons as Commons
import qs.Ui as Ui

Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/omarchy-alarm"
  readonly property int snoozeMinutes: 5
  readonly property int maxNoteLength: 300
  readonly property int maxAlarms: 50
  // Show a missed alarm for up to six hours after its set time.
  readonly property int missedGraceMs: 6 * 60 * 60 * 1000

  property var alarms: []
  property var ringingAlarms: []
  readonly property bool ringing: ringingAlarms.length > 0
  readonly property bool armed: alarms.length > 0
  readonly property var next: armed ? alarms[0] : null

  property bool stateReady: false
  property bool loaded: false
  property string lastWritten: ""

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function cleanNote(text) {
    return String(text || "").replace(/\s+/g, " ").trim().substring(0, maxNoteLength)
  }

  function sorted(list) {
    return list.slice().sort(function(a, b) { return a.at - b.at })
  }

  function add(epochMs, text) {
    var t = Math.floor(Number(epochMs) || 0)
    if (!loaded || t <= Date.now() || alarms.length >= maxAlarms) return
    var id = String(Date.now()) + "-" + Math.floor(Math.random() * 1e6)
    alarms = sorted(alarms.concat([{ id: id, at: t, note: cleanNote(text) }]))
    save()
  }

  function remove(id) {
    alarms = alarms.filter(function(a) { return a.id !== id })
    save()
  }

  function dismiss() {
    ringingAlarms = []
  }

  function snooze() {
    var later = Date.now() + snoozeMinutes * 60 * 1000
    var again = ringingAlarms.map(function(a) { return { id: a.id, at: later, note: a.note } })
    ringingAlarms = []
    alarms = sorted(alarms.concat(again))
    save()
  }

  function check() {
    var now = Date.now()
    var due = alarms.filter(function(a) { return a.at <= now })
    if (due.length === 0) return
    alarms = alarms.filter(function(a) { return a.at > now })
    ringingAlarms = ringingAlarms.concat(due)
    save()
  }

  function save() {
    if (!loaded) return
    lastWritten = JSON.stringify({ alarms: alarms }, null, 2) + "\n"
    stateFile.setText(lastWritten)
  }

  function load(raw) {
    loaded = true
    if (raw === lastWritten) return
    lastWritten = raw
    var list = []
    try {
      let data = JSON.parse(raw)
      // An old file can contain one alarm with no list.
      let src = Array.isArray(data.alarms) ? data.alarms : (data.at ? [data] : [])
      for (let i = 0; i < src.length && list.length < maxAlarms; i++) {
        let t = Math.floor(Number(src[i].at) || 0)
        if (t <= 0 || t < Date.now() - missedGraceMs) continue
        list.push({ id: String(src[i].id || (t + "-" + i)), at: t, note: cleanNote(src[i].note) })
      }
    } catch (e) {
      console.warn("omarchy-alarm: could not read alarm.json: " + e)
    }
    alarms = sorted(list)
    check()
  }

  function hhmm(ms) { return new Date(ms).toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), "HH:mm") }

  // Check the clock each second while an alarm is set.
  Timer {
    interval: 1000
    repeat: true
    running: root.armed
    triggeredOnStart: true
    onTriggered: root.check()
  }

  Process {
    running: true
    command: ["sh", decodeURIComponent(Qt.resolvedUrl("prepare-state.sh").toString().slice(7)), root.stateDir]
    onExited: function(exitCode) {
      if (exitCode === 0) root.stateReady = true
      else console.warn("omarchy-alarm: could not prepare the alarm file")
    }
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
      if (root.stateReady && error === FileViewError.FileNotFound) root.loaded = true
    }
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
      readonly property bool single: root.ringingAlarms.length === 1

      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "omarchy-alarm"
      WlrLayershell.keyboardFocus: primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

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
          // Esc closes the alarm. Block all other keys.
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) root.dismiss()
            event.accepted = true
          }
        }

        Column {
          anchors.centerIn: parent
          width: parent.width - Commons.Style.space(96)
          spacing: Commons.Style.space(20)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.NoWrap
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Commons.Style.font.display
            text: strings.t("overlay.title")
            color: win.alertText
            font.family: Commons.Style.font.family
            font.pixelSize: Math.round(win.height * 0.14)
            font.bold: true
          }

          // Show the notes. For two or more alarms, also show the time of each alarm.
          Repeater {
            model: root.ringingAlarms
            Text {
              required property var modelData
              width: parent.width
              textFormat: Text.PlainText
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
              maximumLineCount: win.single ? 4 : 2
              elide: Text.ElideRight
              visible: !win.single || (modelData.note !== "" && modelData.note !== strings.t("overlay.title"))
              text: win.single ? modelData.note
                : strings.t("overlay.noteWithTime").arg(root.hhmm(modelData.at)).arg(modelData.note || strings.t("overlay.noNote"))
              color: win.alertText
              font.family: Commons.Style.font.family
              font.pixelSize: Math.round(win.height * (win.single ? 0.045 : 0.03))
            }
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            visible: win.single
            text: win.single ? strings.t("overlay.since").arg(root.hhmm(root.ringingAlarms[0].at)) : ""
            color: win.alertText
            opacity: 0.75
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.displayLarge
          }

          Item { width: 1; height: Commons.Style.space(16) }

          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Commons.Style.space(16)

            Ui.Button {
              text: strings.t("overlay.dismiss")
              bordered: true
              foreground: win.alertText
              accent: win.alertText
              background: Qt.rgba(1, 1, 1, 0.14)
              fontSize: Commons.Style.font.heading
              horizontalPadding: Commons.Style.space(22)
              verticalPadding: Commons.Style.space(12)
              onClicked: root.dismiss()
            }
            Ui.Button {
              text: strings.t("overlay.snooze").arg(root.snoozeMinutes)
              bordered: true
              foreground: win.alertText
              accent: win.alertText
              background: Qt.rgba(1, 1, 1, 0.14)
              fontSize: Commons.Style.font.heading
              horizontalPadding: Commons.Style.space(22)
              verticalPadding: Commons.Style.space(12)
              onClicked: root.snooze()
            }
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            text: strings.t("overlay.hint")
            color: win.alertText
            opacity: 0.6
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
          }
        }
      }
    }
  }
}
