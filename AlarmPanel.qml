pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import qs.Commons as Commons
import qs.Ui as Ui

Ui.KeyboardPanel {
  id: popup
  required property BarWidget widget
  anchorItem: widget
  bar: widget.bar
  owner: widget
  open: widget.popupOpen
  onOpenChanged: {
    if (open) noteField.text = ""
    else repeatChoice.close()
  }
  focusTarget: noteField
  contentWidth: popup.fittedContentWidth(Commons.Style.space(340))
  contentHeight: popup.fittedContentHeight(column.implicitHeight)

  // The panel can only hold visual items, so the strings are a property.
  readonly property Commons.Translations strings: Commons.Translations { directory: Qt.resolvedUrl("i18n") }

  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
  readonly property bool editing: widget.editingId !== ""
  readonly property color fg: widget.fg
  readonly property color accent: widget.accent
  readonly property int captionSize: Commons.Style.font.caption
  readonly property int headingSize: Commons.Style.font.heading

  // The time that the form makes now. The big clock shows it.
  readonly property real formAt: widget.formEpoch()
  readonly property date formDate: new Date(formAt)

  readonly property var service: widget.service
  readonly property var meetings: service ? service.calendarMeetings.filter(function(m) {
    return m.start >= popup.widget.now
  }) : []

  function dateLabel(ms) {
    return new Date(ms).toLocaleDateString(popup.locale, popup.strings.t("meetings.dateFormat"))
  }

  function meetingDay(ms) {
    var day = popup.widget.dayOffset(ms)
    if (day === 0) return popup.strings.t("popup.today")
    if (day === 1) return popup.strings.t("popup.tomorrow")
    return popup.dateLabel(ms)
  }

  function chooseMeeting(meeting, bell) {
    if (!meeting.recurring) {
      if (popup.service) popup.service.setMeeting(meeting.key, !meeting.enabled, false)
      return
    }
    repeatChoice.meeting = meeting
    repeatChoice.rowY = bell.mapToItem(column, 0, 0).y
    repeatChoice.open()
  }

  readonly property Controls.Popup repeatPopup: Controls.Popup {
    id: repeatChoice
    parent: column
    property var meeting: null
    property real rowY: 0
    readonly property string meetingName: meeting && meeting.note ? meeting.note : popup.strings.t("meetings.noName")
    x: Math.max(0, column.width - width)
    y: Math.max(0, Math.min(rowY, column.height - height))
    width: Math.min(column.width, Commons.Style.space(250))
    padding: Commons.Style.space(12)
    modal: true
    dim: false
    focus: true
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    onOpened: oneChoice.forceActiveFocus()

    function applyChoice(entireSeries) {
      if (popup.service && meeting) popup.service.setMeeting(meeting.key, !meeting.enabled, entireSeries)
      close()
    }

    background: Rectangle {
      color: Commons.Color.composed("popups.background", "popups.background-alpha", Commons.Color.background, 1)
      border.color: Commons.Color.composed("popups.border", "popups.border-alpha", popup.accent, 1)
      radius: Commons.Style.cornerRadius
    }

    contentItem: Column {
      spacing: Commons.Style.space(6)

      Label {
        width: parent.width
        text: popup.strings.t(repeatChoice.meeting && repeatChoice.meeting.enabled ? "meetings.repeatOff" : "meetings.repeatOn")
          .arg(repeatChoice.meetingName)
        wrapMode: Text.Wrap
        maximumLineCount: 4
        elide: Text.ElideRight
      }
      MeetingChoice {
        id: oneChoice
        title: popup.strings.t("meetings.thisOne")
        detail: repeatChoice.meeting ? popup.strings.t("meetings.dateTime").arg(popup.dateLabel(repeatChoice.meeting.start))
          .arg(popup.widget.hhmm(repeatChoice.meeting.start)) : ""
        selected: true
        onClicked: repeatChoice.applyChoice(false)
      }
      MeetingChoice {
        title: popup.strings.t("meetings.every").arg(repeatChoice.meetingName)
        detail: popup.strings.t("meetings.future")
        onClicked: repeatChoice.applyChoice(true)
      }
      Label {
        width: parent.width
        text: popup.strings.t("meetings.cancelHint")
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: popup.captionSize
        opacity: 0.6
      }
    }
  }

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

  component MeetingChoice: Ui.Button {
    id: choice
    property string title: ""
    property string detail: ""
    width: parent.width
    implicitHeight: choiceLabels.implicitHeight + verticalPadding * 2
    bordered: true
    focusable: true
    foreground: popup.fg
    accent: popup.accent

    Column {
      id: choiceLabels
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.margins: choice.horizontalPadding
      anchors.verticalCenter: parent.verticalCenter
      Label {
        width: parent.width
        text: choice.title
        elide: Text.ElideRight
      }
      Label {
        width: parent.width
        text: choice.detail
        elide: Text.ElideRight
        font.pixelSize: popup.captionSize
        opacity: 0.65
      }
    }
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
      enabled: popup.widget.popupOpen && !repeatChoice.visible
      // Esc stops the edit first. Then Esc closes the panel.
      onActivated: popup.editing ? popup.widget.cancelEdit() : popup.widget.close()
    }

    Label {
      id: alarmHeading
      text: popup.strings.t("popup.yourAlarms").toUpperCase()
      opacity: 0.55
      font.pixelSize: popup.captionSize
      font.letterSpacing: 1
    }

    Label {
      id: emptyAlarms
      width: parent.width
      visible: popup.widget.alarms.length === 0
      text: popup.strings.t("popup.empty")
      opacity: 0.5
      wrapMode: Text.WordWrap
    }

    // The alarm list. Click an alarm to change it.
    Column {
      id: personalAlarms
      width: parent.width
      visible: popup.widget.alarms.length > 0

      Repeater {
        model: popup.widget.alarms
        Rectangle {
          id: alarmRow
          required property var modelData
          required property int index
          readonly property bool current: popup.widget.editingId === alarmRow.modelData.id
          width: parent.width
          height: rowContent.implicitHeight + Commons.Style.space(16)
          radius: Commons.Style.cornerRadius
          color: alarmRow.current ? Qt.rgba(popup.accent.r, popup.accent.g, popup.accent.b, 0.18)
            : rowHover.hovered ? Qt.rgba(popup.fg.r, popup.fg.g, popup.fg.b, 0.05) : "transparent"

          HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
          TapHandler { onTapped: popup.widget.edit(alarmRow.modelData) }

          // A thin line between the alarms.
          Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            visible: alarmRow.index < popup.widget.alarms.length - 1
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
              text: popup.widget.hhmm(alarmRow.modelData.at)
              font.pixelSize: popup.headingSize
              font.bold: true
            }

            Column {
              anchors.verticalCenter: parent.verticalCenter
              width: rowContent.width - timeLabel.width - rowContent.spacing
              spacing: Commons.Style.space(1)
              Label {
                width: parent.width
                text: alarmRow.modelData.note || popup.strings.t("popup.noName")
                opacity: alarmRow.modelData.note ? 1 : 0.5
                elide: Text.ElideRight
              }
              Label {
                width: parent.width
                text: (popup.widget.daysLabel(alarmRow.modelData.days) || popup.strings.t("repeat.once"))
                    + " · " + popup.widget.timeLeft(alarmRow.modelData.at)
                opacity: 0.5
                elide: Text.ElideRight
                font.pixelSize: popup.captionSize
              }
            }
          }

          Ui.PanelActionButton {
            id: deleteButton
            anchors.right: parent.right
            anchors.rightMargin: Commons.Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            iconText: "\u{F0156}"
            tooltipText: popup.strings.t("popup.delete")
            foreground: popup.fg
            hoverColor: popup.widget.urgent
            // Show the delete button only when the pointer is on the alarm.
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

    Column {
      id: meetingSection
      width: parent.width
      spacing: Commons.Style.space(4)
      visible: popup.meetings.length > 0 || (popup.service && popup.service.calendarSources.length > 0)

      Item {
        id: meetingHeading
        width: parent.width
        height: meetingsTitle.implicitHeight

        Label {
          id: meetingsTitle
          text: popup.strings.t("meetings.title").toUpperCase()
          opacity: 0.55
          font.pixelSize: popup.captionSize
          font.letterSpacing: 1
        }
        Label {
          anchors.right: parent.right
          text: popup.strings.t("meetings.window")
          opacity: 0.6
          font.pixelSize: popup.captionSize
        }
      }

      Label {
        id: calendarStatus
        width: parent.width
        visible: text !== ""
        text: {
          var service = popup.service
          if (!service) return ""
          if (service.calendarFailed > 0)
            return popup.strings.t("popup.calendarError").arg(service.calendarFailed).arg(service.calendarSources.length)
          if (popup.meetings.length > 0) return ""
          return popup.strings.t(service.calendarLoading ? "meetings.loading" : "meetings.empty")
        }
        color: popup.service && popup.service.calendarFailed > 0 ? popup.widget.urgent : popup.fg
        wrapMode: Text.WordWrap
        font.pixelSize: popup.captionSize
      }

      ListView {
        id: meetingList
        width: parent.width
        height: {
          var statusHeight = calendarStatus.visible ? calendarStatus.height + meetingSection.spacing : 0
          var alarmHeight = emptyAlarms.visible ? emptyAlarms.height : personalAlarms.implicitHeight
          var space = popup.availableCardHeight - popup.verticalContentInset - alarmHeading.height
            - alarmHeight - meetingHeading.height - statusHeight - form.implicitHeight
            - column.spacing * 3 - meetingSection.spacing
          var limit = space > 0 ? Math.min(space, Commons.Style.space(224)) : 0
          return Math.min(contentHeight, limit)
        }
        visible: count > 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: popup.meetings
        Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }

        delegate: Column {
          id: meetingEntry
          required property var modelData
          required property int index
          readonly property int day: popup.widget.dayOffset(modelData.start)
          width: meetingList.width - Commons.Style.space(10)

          Label {
            width: parent.width
            visible: meetingEntry.index === 0
              || meetingEntry.day !== popup.widget.dayOffset(popup.meetings[meetingEntry.index - 1].start)
            text: popup.meetingDay(meetingEntry.modelData.start)
            topPadding: Commons.Style.space(5)
            opacity: 0.75
            font.pixelSize: popup.captionSize
            font.bold: true
          }

          Rectangle {
            width: parent.width
            height: Math.max(meetingText.implicitHeight, bell.implicitHeight) + Commons.Style.space(12)
            radius: Commons.Style.cornerRadius
            color: meetingHover.hovered ? Qt.rgba(popup.fg.r, popup.fg.g, popup.fg.b, 0.05) : "transparent"

            HoverHandler { id: meetingHover }

            Rectangle {
              anchors.bottom: parent.bottom
              width: parent.width
              height: 1
              color: Qt.rgba(popup.fg.r, popup.fg.g, popup.fg.b, 0.1)
            }

            Row {
              id: meetingText
              anchors.left: parent.left
              anchors.right: bell.left
              anchors.leftMargin: Commons.Style.space(4)
              anchors.rightMargin: Commons.Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Commons.Style.space(12)
              opacity: meetingEntry.modelData.enabled ? 1 : 0.55

              Label {
                id: meetingTime
                width: Commons.Style.space(popup.widget.use12h ? 84 : 58)
                anchors.verticalCenter: parent.verticalCenter
                text: popup.widget.hhmm(meetingEntry.modelData.start)
                font.pixelSize: popup.headingSize
                font.bold: true
                font.strikeout: !meetingEntry.modelData.enabled
              }

              Column {
                width: meetingText.width - meetingTime.width - meetingText.spacing
                anchors.verticalCenter: parent.verticalCenter
                Label {
                  width: parent.width
                  text: meetingEntry.modelData.note || popup.strings.t("meetings.noName")
                  elide: Text.ElideRight
                }
                Label {
                  width: parent.width
                  text: {
                    var meeting = meetingEntry.modelData
                    var status = meeting.enabled ? popup.strings.t("meetings.rings").arg(popup.widget.hhmm(meeting.at))
                      : popup.strings.t("meetings.noAlarm")
                    return meeting.label ? popup.strings.t("meetings.withLabel").arg(status).arg(meeting.label) : status
                  }
                  opacity: 0.7
                  elide: Text.ElideRight
                  font.pixelSize: popup.captionSize
                }
              }
            }

            Ui.PanelActionButton {
              id: bell
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              size: Commons.Style.space(30)
              bordered: true
              focusable: true
              iconText: meetingEntry.modelData.enabled ? "\u{F009A}" : "\u{F009B}"
              foreground: meetingEntry.modelData.enabled ? popup.accent : popup.fg
              opacity: meetingEntry.modelData.enabled || meetingHover.hovered || activeFocus ? 1 : 0.6
              tooltipText: popup.strings.t(meetingEntry.modelData.enabled ? "meetings.turnOff" : "meetings.turnOn")
              onClicked: popup.chooseMeeting(meetingEntry.modelData, bell)
            }
          }
        }
      }
    }

    Column {
      id: form
      width: parent.width
      spacing: Commons.Style.space(12)

      Label {
        text: popup.strings.t(popup.editing ? "popup.edit" : "popup.new").toUpperCase()
        opacity: 0.45
        font.pixelSize: popup.captionSize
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
          fontSize: popup.captionSize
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
        font.pixelSize: popup.captionSize
        text: {
          var at = popup.formAt
          var offset = popup.widget.dayOffset(at)
          var day = offset <= 0 ? popup.strings.t("popup.today")
            : offset === 1 ? popup.strings.t("popup.tomorrow")
            : popup.locale.dayName(new Date(at).getDay(), Locale.LongFormat)
          var line = day + " · " + popup.widget.timeLeft(at)
          return popup.widget.typed ? popup.strings.t("popup.fromText").arg(line) : popup.strings.t("popup.scrollHint").arg(line)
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
              ? popup.strings.t("preset.min").arg(Commons.I18n.formatNumber(modelData))
              : popup.strings.t("preset.hour").arg(Commons.I18n.formatNumber(modelData / 60))
            bordered: true
            selected: popup.widget.presetMinutes === modelData && !popup.widget.typed
            foreground: popup.fg
            fontSize: popup.captionSize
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
            fontSize: popup.captionSize
            onClicked: popup.widget.toggleDay(day)
          }
        }
      }

      Ui.TextField {
        id: noteField
        width: parent.width
        placeholderText: popup.strings.t("popup.name")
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
          text: popup.strings.t("popup.cancel")
          bordered: true
          foreground: popup.fg
          onClicked: popup.widget.cancelEdit()
        }
        Ui.Button {
          width: popup.editing ? (parent.width - parent.spacing) / 2 : parent.width
          text: popup.strings.t(popup.editing ? "popup.save" : "popup.add")
          background: popup.accent
          foreground: Commons.Util.luminance(popup.accent) > 0.23 ? "#000000" : "#ffffff"
          verticalPadding: Commons.Style.space(8)
          onClicked: popup.widget.submit(noteField.text)
        }
      }
    }
  }
}
