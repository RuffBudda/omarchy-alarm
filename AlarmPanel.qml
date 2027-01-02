pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui

Ui.KeyboardPanel {
  id: popup
  required property Item widget
  anchorItem: widget
  bar: widget.bar
  owner: widget
  open: widget.popupOpen
  onOpenChanged: if (open) noteField.text = ""
  focusTarget: noteField
  contentWidth: popup.fittedContentWidth(Commons.Style.space(340))
  contentHeight: popup.fittedContentHeight(column.implicitHeight)

  // The panel can only hold visual items, so the strings are a property.
  readonly property Commons.Translations strings: Commons.Translations { directory: Qt.resolvedUrl("i18n") }

  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
  readonly property bool editing: widget.editingId !== ""
  readonly property color fg: widget.fg
  readonly property color accent: widget.accent

  // The time that the form makes now. The big clock shows it.
  readonly property real formAt: widget.formEpoch()
  readonly property date formDate: new Date(formAt)

  function setNote(text) {
    noteField.text = text || ""
    noteField.forceActiveFocus()
  }

  function two(n) { return (n < 10 ? "0" : "") + n }

  // Change the selected part of the clock by one step.
  function bump(part, delta) {
    var w = popup.widget
    if (w.typed) return
    w.presetMinutes = 0
    if (part === "hour") {
      let h = w.pickHour
      if (w.use12h) w.pickHour = (h >= 12 ? 12 : 0) + (((h % 12) + delta) % 12 + 12) % 12
      else w.pickHour = ((h + delta) % 24 + 24) % 24
    } else {
      let step = w.minuteStep
      let m = w.pickMinute
      let next = delta > 0 ? (Math.floor(m / step) + 1) * step : (Math.ceil(m / step) - 1) * step
      w.pickMinute = (next % 60 + 60) % 60
    }
    w.selectedPart = part
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: popup.fg
    font.family: Commons.Style.font.family
    font.pixelSize: Commons.Style.font.body
  }

  // One part of the big clock: hours or minutes.
  component Digit: Rectangle {
    id: digit
    property string part: "hour"
    property string text: ""
    readonly property bool current: popup.widget.selectedPart === digit.part && !popup.widget.typed
    implicitWidth: digitLabel.implicitWidth + Commons.Style.space(12)
    implicitHeight: digitLabel.implicitHeight
    radius: Commons.Style.cornerRadius
    color: digit.current ? Qt.rgba(popup.accent.r, popup.accent.g, popup.accent.b, 0.18) : "transparent"
    Label {
      id: digitLabel
      anchors.centerIn: parent
      text: digit.text
      font.pixelSize: Math.round(Commons.Style.font.display * 1.9)
      font.bold: true
    }
    TapHandler { onTapped: popup.widget.selectedPart = digit.part }
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: function(event) { popup.bump(digit.part, event.angleDelta.y > 0 ? 1 : -1) }
    }
  }

  Column {
    id: column
    width: parent.width
    spacing: Commons.Style.space(12)

    Shortcut {
      sequence: "Escape"
      context: Qt.WindowShortcut
      enabled: popup.widget.popupOpen
      // Esc stops the edit first. Then Esc closes the panel.
      onActivated: popup.editing ? popup.widget.cancelEdit() : popup.widget.close()
    }

    Label {
      width: parent.width
      visible: popup.widget.listAlarms.length === 0
      text: strings.t("popup.empty")
      opacity: 0.5
      wrapMode: Text.WordWrap
    }

    // The alarm list. Click an alarm to change it.
    Column {
      width: parent.width
      visible: popup.widget.listAlarms.length > 0

      Repeater {
        model: popup.widget.listAlarms
        Rectangle {
          id: alarmRow
          required property var modelData
          required property int index
          readonly property bool current: popup.widget.editingId === alarmRow.modelData.id
          // A calendar alarm comes from a meeting. It cannot change here.
          readonly property bool fromCalendar: alarmRow.modelData.calendar === true
          width: parent.width
          height: rowContent.implicitHeight + Commons.Style.space(16)
          radius: Commons.Style.cornerRadius
          color: alarmRow.current ? Qt.rgba(popup.accent.r, popup.accent.g, popup.accent.b, 0.18)
            : rowHover.hovered && !alarmRow.fromCalendar ? Qt.rgba(popup.fg.r, popup.fg.g, popup.fg.b, 0.05) : "transparent"

          HoverHandler { id: rowHover; cursorShape: alarmRow.fromCalendar ? Qt.ArrowCursor : Qt.PointingHandCursor }
          TapHandler { enabled: !alarmRow.fromCalendar; onTapped: popup.widget.edit(alarmRow.modelData) }

          // A thin line between the alarms.
          Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            visible: alarmRow.index < popup.widget.listAlarms.length - 1
            color: Qt.rgba(popup.fg.r, popup.fg.g, popup.fg.b, 0.1)
          }

          Row {
            id: rowContent
            anchors.left: parent.left
            anchors.right: deleteButton.left
            anchors.leftMargin: Commons.Style.space(4)
            anchors.rightMargin: Commons.Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Commons.Style.space(12)

            Label {
              id: timeLabel
              width: Commons.Style.space(popup.widget.use12h ? 84 : 58)
              anchors.verticalCenter: parent.verticalCenter
              text: popup.widget.hhmm(popup.widget.shownAt(alarmRow.modelData))
              font.pixelSize: Commons.Style.font.heading
              font.bold: true
            }

            Column {
              anchors.verticalCenter: parent.verticalCenter
              width: rowContent.width - timeLabel.width - rowContent.spacing
              spacing: Commons.Style.space(1)
              Label {
                width: parent.width
                text: alarmRow.modelData.note || strings.t("popup.noName")
                opacity: alarmRow.modelData.note ? 1 : 0.5
                elide: Text.ElideRight
              }
              Label {
                width: parent.width
                text: alarmRow.fromCalendar
                  ? strings.t("repeat.calendar") + " · " + popup.widget.timeLeft(alarmRow.modelData.start)
                  : (popup.widget.daysLabel(alarmRow.modelData.days) || strings.t("repeat.once"))
                    + " · " + popup.widget.timeLeft(alarmRow.modelData.at)
                opacity: 0.5
                elide: Text.ElideRight
                font.pixelSize: Commons.Style.font.caption
              }
            }
          }

          Ui.PanelActionButton {
            id: deleteButton
            anchors.right: parent.right
            anchors.rightMargin: Commons.Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            iconText: "\u{F0156}"
            tooltipText: strings.t("popup.delete")
            foreground: popup.fg
            hoverColor: popup.widget.urgent
            // Show the delete button only when the pointer is on the alarm.
            visible: !alarmRow.fromCalendar
            opacity: rowHover.hovered || alarmRow.current ? 0.9 : 0
            Behavior on opacity { NumberAnimation { duration: Commons.Style.duration(120) } }
            onClicked: {
              var id = alarmRow.modelData.id
              if (popup.widget.service) popup.widget.service.remove(id)
              // The row also gets the click. Stop an edit of the deleted alarm.
              Qt.callLater(function() { if (popup.widget.editingId === id) popup.widget.cancelEdit() })
            }
          }
        }
      }
    }

    // Tell the user when a calendar did not load.
    Label {
      width: parent.width
      readonly property var service: popup.widget.service
      visible: !!service && service.calendarFailed > 0
      text: service ? strings.t("popup.calendarError").arg(service.calendarFailed).arg(service.calendarSources.length) : ""
      color: popup.widget.urgent
      wrapMode: Text.WordWrap
      font.pixelSize: Commons.Style.font.caption
    }

    Label {
      text: strings.t(popup.editing ? "popup.edit" : "popup.new").toUpperCase()
      opacity: 0.45
      font.pixelSize: Commons.Style.font.caption
      font.letterSpacing: 1
    }

    // The big clock. Scroll on a part, or select it and push the arrow keys.
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Commons.Style.space(2)
      opacity: popup.widget.typed ? 0.7 : 1

      Digit {
        part: "hour"
        text: {
          var h = popup.formDate.getHours()
          return popup.widget.use12h ? String(h % 12 === 0 ? 12 : h % 12) : popup.two(h)
        }
      }
      Label {
        anchors.verticalCenter: parent.verticalCenter
        text: ":"
        opacity: 0.4
        font.pixelSize: Math.round(Commons.Style.font.display * 1.7)
        font.bold: true
      }
      Digit {
        part: "minute"
        text: popup.two(popup.formDate.getMinutes())
      }
      Ui.Button {
        anchors.bottom: parent.bottom
        visible: popup.widget.use12h
        text: popup.formDate.getHours() >= 12 ? popup.locale.pmText : popup.locale.amText
        foreground: popup.fg
        fontSize: Commons.Style.font.caption
        onClicked: {
          if (popup.widget.typed) return
          popup.widget.pickHour = (popup.widget.pickHour + 12) % 24
          popup.widget.presetMinutes = 0
        }
      }
    }

    Label {
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      opacity: 0.5
      font.pixelSize: Commons.Style.font.caption
      text: {
        var at = popup.formAt
        var offset = popup.widget.dayOffset(at)
        var day = offset <= 0 ? strings.t("popup.today")
          : offset === 1 ? strings.t("popup.tomorrow")
          : popup.locale.dayName(new Date(at).getDay(), Locale.LongFormat)
        var line = day + " · " + popup.widget.timeLeft(at)
        return popup.widget.typed ? strings.t("popup.fromText").arg(line) : strings.t("popup.scrollHint").arg(line)
      }
    }

    // Delays from now.
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Commons.Style.space(6)
      Repeater {
        model: popup.widget.presets
        Ui.Button {
          required property int modelData
          text: modelData < 60 || modelData % 60 !== 0
            ? strings.t("preset.min").arg(Commons.I18n.formatNumber(modelData))
            : strings.t("preset.hour").arg(Commons.I18n.formatNumber(modelData / 60))
          bordered: true
          selected: popup.widget.presetMinutes === modelData && !popup.widget.typed
          foreground: popup.fg
          fontSize: Commons.Style.font.caption
          onClicked: popup.widget.usePreset(modelData)
        }
      }
    }

    // Repeat days. No selected day means one time.
    Row {
      id: dayRow
      width: parent.width
      spacing: Commons.Style.space(4)
      Repeater {
        model: 7
        Ui.Button {
          required property int index
          readonly property int day: (popup.locale.firstDayOfWeek + index) % 7
          width: (dayRow.width - dayRow.spacing * 6) / 7
          text: popup.locale.dayName(day, Locale.NarrowFormat)
          tooltipText: popup.locale.dayName(day, Locale.LongFormat)
          bordered: popup.widget.repeatDays.indexOf(day) !== -1
          selected: popup.widget.repeatDays.indexOf(day) !== -1
          foreground: popup.fg
          fontSize: Commons.Style.font.caption
          onClicked: popup.widget.toggleDay(day)
        }
      }
    }

    Ui.TextField {
      id: noteField
      width: parent.width
      placeholderText: strings.t("popup.name")
      foreground: popup.fg
      font.family: Commons.Style.font.family
      maximumLength: 300
      onTextChanged: popup.widget.noteChanged(text)
      onAccepted: popup.widget.submit(text)
      Keys.onUpPressed: popup.bump(popup.widget.selectedPart, 1)
      Keys.onDownPressed: popup.bump(popup.widget.selectedPart, -1)
    }

    Row {
      width: parent.width
      spacing: Commons.Style.space(6)

      Ui.Button {
        visible: popup.editing
        width: (parent.width - parent.spacing) / 2
        text: strings.t("popup.cancel")
        bordered: true
        foreground: popup.fg
        onClicked: popup.widget.cancelEdit()
      }
      Ui.Button {
        width: popup.editing ? (parent.width - parent.spacing) / 2 : parent.width
        text: strings.t(popup.editing ? "popup.save" : "popup.add")
        background: popup.accent
        foreground: Commons.Util.luminance(popup.accent) > 0.23 ? "#000000" : "#ffffff"
        verticalPadding: Commons.Style.space(8)
        onClicked: popup.widget.submit(noteField.text)
      }
    }
  }
}
