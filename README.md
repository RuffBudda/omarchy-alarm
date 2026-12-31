<p align="center"><img src="logo.svg" alt="Alarm logo" width="128"></p>

# Omarchy Alarm

Alarm is a silent alarm for the Omarchy bar. At the set time, all screens
show the alarm. The background uses the urgent color of your theme.

![Alarm on the Omarchy bar with an alarm set](preview.png)

## Requirements

- Omarchy 4.6 with Quickshell and Hyprland.
- A Nerd Font for the bar icon. The default Omarchy font is correct.

## Dependencies

- `sh` and GNU Coreutils (`mktemp`, `ln`, `cat`, `mkdir`, `rm`). The script
  `prepare-state.sh` uses them to prepare the alarm file.

## Install

```sh
omarchy plugin add https://github.com/RuffBudda/omarchy-alarm.git --enable
```

The alarm icon shows in the center section of the bar.

## Use

1. Click the alarm icon to open the panel.
2. Optional: type a note in the note field.
3. Set the time. Click the arrows or turn the mouse wheel over the hours or
   the minutes. Or click a delay of 15 minutes, 30 minutes, 1 hour, or 2 hours.
4. Click **Add alarm**, or push Enter in the note field.

The bar shows the time of the next alarm. If more alarms are set, the bar
also shows how many more alarms are set. To delete an alarm, click its trash
icon in the panel. To close the panel, push Esc.

If the set time has passed today, the alarm rings tomorrow at that time.

At the set time, the screens show "I have things to do" and your note. To
close the alarm, click **Dismiss** or push Esc. To show the alarm again after
five minutes, click **Snooze 5 min**. An alarm rings one time unless you
click **Snooze 5 min**.

## Alarm file

Alarm saves the set alarms in `~/.local/state/omarchy-alarm/alarm.json`.
If this file is missing, Alarm copies the old alarm file from
`~/.local/state/abu-alarm/alarm.json`, when the old file is available.
The old file stays in its original location.

## Remove

```sh
omarchy plugin remove io.github.ruffbudda.alarm
```

The alarm files stay on your computer.

## License

[MIT](LICENSE)
