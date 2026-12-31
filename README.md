<p align="center"><img src="logo.svg" alt="Alarm logo" width="128"></p>

# Omarchy Alarm

Alarm is a silent alarm for the Omarchy bar. At the set time, all screens
show the alarm. The background uses the urgent color of your theme.

![Alarm on the Omarchy bar with an alarm set](preview.png)

## Requirements

- Omarchy 4.6 with Quickshell and Hyprland.
- A Nerd Font for the bar icon. You can use the default Omarchy font.
- The system shell and GNU Coreutils to prepare the alarm file.

## Install

```sh
omarchy plugin add https://github.com/RuffBudda/omarchy-alarm.git --enable
```

The alarm icon appears in the center section of the bar.

## Use

1. Click the alarm icon to open the panel.
2. The default note is “I have things to do.” You can change the note.
3. Use the arrows or the mouse wheel to set the time. You can also select
   a delay of 15 minutes, 30 minutes, one hour, or two hours.
4. Click **Add alarm** or press Enter in the note field.

The bar shows the time of the next alarm. If more alarms are set, the bar
also shows how many more alarms are set. To delete a set alarm, click its
trash icon in the panel. Press Esc to close the panel.

At the set time, click **Dismiss** or press Esc to close the alarm. Click
**Snooze 5 min** to show the alarm again after five minutes. Each alarm
occurs once unless you use **Snooze 5 min**.

## Alarm file

Alarm saves set alarms in `~/.local/state/omarchy-alarm/alarm.json`.
If this file is missing, Alarm copies the old alarm file from
`~/.local/state/abu-alarm/alarm.json` when the old file is available.
The old file stays in its original location.

## Remove

```sh
omarchy plugin remove io.github.ruffbudda.alarm
```

The alarm files stay on your computer.

## License

[MIT](LICENSE)
