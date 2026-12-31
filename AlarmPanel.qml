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
  onOpenChanged: if (open) noteField.text = strings.t("overlay.title")
  focusTarget: noteField
  contentWidth: popup.fittedContentWidth(Commons.Style.space(340))
  contentHeight: popup.fittedContentHeight(column.implicitHeight)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  component Label: Text {
    textFormat: Text.PlainText
    color: popup.widget.fg
    font.family: Commons.Style.font.family
    font.pixelSize: Commons.Style.font.body
  }

  component Spinner: Column {
    id: spin
    property int value: 0
    property int modulo: 60
    property int step: 1
    signal picked(int value)
    function bump(delta) { spin.picked(((spin.value + delta) % spin.modulo + spin.modulo) % spin.modulo) }

    spacing: 0
    Ui.PanelActionButton {
      anchors.horizontalCenter: parent.horizontalCenter
      iconText: "\u{F0143}"
      foreground: popup.widget.fg
      onClicked: spin.bump(spin.step)
    }
    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: (spin.value < 10 ? "0" : "") + spin.value
      font.pixelSize: Commons.Style.font.display
      font.bold: true
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) { spin.bump(event.angleDelta.y > 0 ? 1 : -1) }
      }
    }
    Ui.PanelActionButton {
      anchors.horizontalCenter: parent.horizontalCenter
      iconText: "\u{F0140}"
      foreground: popup.widget.fg
      onClicked: spin.bump(-spin.step)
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
      onActivated: popup.widget.close()
    }

    Item {
      width: parent.width
      height: Math.max(titleRow.implicitHeight, countLabel.implicitHeight)
      Row {
        id: titleRow
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Commons.Style.space(8)
        Label {
          anchors.verticalCenter: parent.verticalCenter
          text: popup.widget.alarmIcon
          color: popup.widget.accent
          font.pixelSize: Commons.Style.font.heading
        }
        Label {
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("popup.title")
          font.pixelSize: Commons.Style.font.title
          font.bold: true
        }
      }
      Label {
        id: countLabel
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: popup.widget.alarms.length > 0
          ? strings.tn("popup.count", popup.widget.alarms.length).arg(Commons.I18n.formatNumber(popup.widget.alarms.length))
          : ""
        opacity: 0.55
        font.pixelSize: Commons.Style.font.caption
      }
    }

    Label {
      width: parent.width
      visible: popup.widget.alarms.length === 0
      text: strings.t("popup.empty")
      opacity: 0.55
      wrapMode: Text.WordWrap
    }

    Column {
      width: parent.width
      spacing: Commons.Style.space(6)
      visible: popup.widget.alarms.length > 0

      Repeater {
        model: popup.widget.alarms
        Rectangle {
          id: alarmRow
          required property var modelData
          width: parent.width
          height: rowContent.implicitHeight + Commons.Style.space(16)
          radius: Commons.Style.cornerRadius
          color: Qt.rgba(popup.widget.fg.r, popup.widget.fg.g, popup.widget.fg.b, rowHover.hovered ? 0.08 : 0.045)
          HoverHandler { id: rowHover }

          Row {
            id: rowContent
            anchors.left: parent.left
            anchors.right: deleteButton.left
            anchors.leftMargin: Commons.Style.space(12)
            anchors.rightMargin: Commons.Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Commons.Style.space(14)

            Column {
              id: timeCol
              width: Commons.Style.space(100)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Commons.Style.space(1)
              Label {
                text: popup.widget.hhmm(alarmRow.modelData.at)
                font.pixelSize: Commons.Style.font.heading
                font.bold: true
              }
              Label {
                text: popup.widget.timeLeft(alarmRow.modelData.at)
                opacity: 0.55
                font.pixelSize: Commons.Style.font.caption
              }
            }

            Label {
              anchors.verticalCenter: parent.verticalCenter
              width: rowContent.width - timeCol.width - rowContent.spacing
              text: alarmRow.modelData.note || strings.t("popup.noNote")
              opacity: alarmRow.modelData.note ? 0.9 : 0.4
              font.italic: !alarmRow.modelData.note
              wrapMode: Text.WordWrap
              maximumLineCount: 2
              elide: Text.ElideRight
            }
          }

          Ui.PanelActionButton {
            id: deleteButton
            anchors.right: parent.right
            anchors.rightMargin: Commons.Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            iconText: "\u{F0156}"
            tooltipText: strings.t("popup.delete")
            foreground: popup.widget.fg
            hoverColor: popup.widget.urgent
            opacity: rowHover.hovered ? 1 : 0.45
            onClicked: if (popup.widget.service) popup.widget.service.remove(alarmRow.modelData.id)
          }
        }
      }
    }

    Ui.PanelSeparator { width: parent.width; foreground: popup.widget.fg }

    Ui.PanelSectionHeader {
      text: strings.t("popup.new")
      foreground: popup.widget.fg
    }

    Ui.TextField {
      id: noteField
      width: parent.width
      placeholderText: strings.t("popup.note")
      foreground: popup.widget.fg
      font.family: Commons.Style.font.family
      maximumLength: 300
      onAccepted: popup.widget.addAlarm(text)
    }

    Item {
      width: parent.width
      height: Math.max(picker.implicitHeight, presets.implicitHeight)

      Row {
        id: picker
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Commons.Style.space(2)
        Spinner {
          value: popup.widget.pickHour
          modulo: 24
          onPicked: function(v) { popup.widget.pickHour = v; popup.widget.presetMinutes = 0 }
        }
        Label {
          anchors.verticalCenter: parent.verticalCenter
          text: ":"
          opacity: 0.5
          font.pixelSize: Commons.Style.font.display
          font.bold: true
        }
        Spinner {
          value: popup.widget.pickMinute
          step: 5
          onPicked: function(v) { popup.widget.pickMinute = v; popup.widget.presetMinutes = 0 }
        }
      }

      Grid {
        id: presets
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        columns: 2
        spacing: Commons.Style.space(6)
        Repeater {
          model: [15, 30, 60, 120]
          Ui.Button {
            required property int modelData
            width: Commons.Style.space(64)
            text: modelData < 60
              ? strings.t("preset.min").arg(Commons.I18n.formatNumber(modelData))
              : strings.t("preset.hour").arg(Commons.I18n.formatNumber(modelData / 60))
            bordered: true
            selected: popup.widget.presetMinutes === modelData
            foreground: popup.widget.fg
            fontSize: Commons.Style.font.caption
            onClicked: popup.widget.usePreset(modelData)
          }
        }
      }
    }

    Label {
      width: parent.width
      readonly property real at: popup.widget.presetMinutes > 0 ? popup.widget.now + popup.widget.presetMinutes * 60000 : popup.widget.pickedEpoch()
      text: strings.t(popup.widget.isTomorrow(at) ? "popup.ringsTomorrow" : "popup.rings")
        .arg(popup.widget.hhmm(at)).arg(popup.widget.timeLeft(at))
      opacity: 0.6
      font.pixelSize: Commons.Style.font.caption
      horizontalAlignment: Text.AlignHCenter
    }

    Ui.Button {
      width: parent.width
      text: strings.t("popup.add")
      iconText: "\u{F0415}"
      bordered: true
      selected: true
      foreground: popup.widget.fg
      onClicked: popup.widget.addAlarm(noteField.text)
    }
  }
}
