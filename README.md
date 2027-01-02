<p align="center"><img src="logo.svg" alt="Alarm logo" width="128"></p>

# Omarchy Alarm

Alarm is a silent alarm for the Omarchy bar. At the set time, all screens
show the alarm. The background uses the urgent color of your theme.

![The alarm panel with alarms and a calendar meeting, and the full-screen alarm](preview.png)

## Requirements

- Omarchy 4.6 with Quickshell and Hyprland.
- A Nerd Font for the bar icon. The default Omarchy font is correct.

## Dependencies

- None for the alarm.
- Optional: `pw-play` (PipeWire) plays the alarm sound. Omarchy has it.
- Optional: `notify-send` (libnotify) sends the notification. Omarchy has it.
- Optional: `curl` loads the calendar. Omarchy has it.

## Install

```sh
omarchy plugin add https://github.com/RuffBudda/omarchy-alarm.git --enable
```

The alarm icon shows in the center section of the bar.

## Use

1. Click the alarm icon to open the panel.
2. Set the time on the large clock. Turn the mouse wheel over the hours or
   the minutes. Or click the hours or the minutes, then push the up arrow or
   the down arrow. Or click a delay, for example **+15m**.
3. Optional: click the days on which the alarm repeats. If you click no day,
   the alarm rings one time.
4. Optional: type a name for the alarm.
5. Click **Set alarm**, or push Enter in the name field.

The bar shows the time of the next alarm. If more alarms are set, the bar
also shows how many more alarms are set. To close the panel, push Esc.

If the set time has passed today, the alarm rings tomorrow at that time.

### Type the time

You can type the time at the start of the name. The large clock shows the
time that the panel reads from your text.

| You type | The alarm rings |
|---|---|
| `14:30 Call Sam` | At 14:30. The name is "Call Sam". |
| `2:30pm Call Sam` | At 14:30. |
| `7am` | At 07:00. |
| `20m Tea` | In 20 minutes. The name is "Tea". |
| `1h` | In 1 hour. |
| `1h30` or `1h30m` | In 1 hour and 30 minutes. |

### Change or delete an alarm

1. Click the alarm in the list. The alarm goes into the form.
2. Change the time, the name, or the days.
3. Click **Save**. To stop without a change, click **Cancel** or push Esc.

To delete an alarm, put the pointer on the alarm. Then click the × button.

### When the alarm rings

At the set time, all screens become the urgent color of your theme. The
screens show the time of the alarm in very large text, and the alarm name
below it.

- To show the alarm again after five minutes, click **Snooze 5 min**, or
  push Esc.
- To close the alarm, click **Dismiss**.

Esc does not close the alarm. Thus, a key push by accident does not cause a
missed alarm.

A one-time alarm rings one time. A repeating alarm rings again on its next
day. If you restart the shell while an alarm shows, the alarm shows again
after the restart.

## Settings

Use `omarchy bar set` to change a setting. The bar reloads the setting
immediately.

| Setting | Default | Description |
|---|---|---|
| `snoozeMinutes` | `5` | The snooze time in minutes. |
| `minuteStep` | `5` | The minutes that one arrow click or one wheel turn adds. |
| `presets` | `15,30,60,120` | The delay buttons in minutes. Use up to six. |
| `clock` | `auto` | `12h`, `24h`, or `auto`. `auto` uses the clock of your language. |
| `sound` | (none) | The full path of a sound file. The alarm plays it one time. |
| `notify` | `false` | `true` sends a notification when the alarm rings. |
| `calendar` | (none) | More calendar links (`.ics`). Use the private file for secret links. Refer to "Calendar alarms". |
| `calendarLead` | `5` | The alarm rings this number of minutes before the meeting starts. |
| `calendarRefresh` | `5` | The minutes between two loads of the calendar. The minimum is 1. |
| `calendarDefault` | `off` | Set to `on` to turn on alarms for meetings that have no saved choice. |

Examples:

```sh
omarchy bar set io.github.ruffbudda.alarm snoozeMinutes 10
omarchy bar set io.github.ruffbudda.alarm clock 12h
omarchy bar set io.github.ruffbudda.alarm presets "10,20,45"
omarchy bar set io.github.ruffbudda.alarm sound /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga
omarchy bar set io.github.ruffbudda.alarm notify true
```

The alarm is silent when `sound` is empty and `notify` is `false`.

## Calendar alarms

You can set an alarm for a meeting in your calendar. It reads the
calendar from an iCalendar (`.ics`) link. You do not sign in, and the plugin
does not use an API. Thus, this also works when your organization does not
let you sign in to your calendar from other apps.

### Get the calendar link

Google Calendar:

1. Open Google Calendar in a web browser.
2. Go to **Settings**. Below **Settings for my calendars**, select your calendar.
3. Go to **Integrate calendar**.
4. Copy the link in **Secret address in iCal format**.

Outlook (Microsoft 365):

1. Open Outlook on the web.
2. Go to **Settings** > **Calendar** > **Shared calendars**.
3. In **Publish a calendar**, select your calendar and **Can view all details**.
4. Select **Publish**. Copy the **ICS** link.

If your organization does not let you publish a calendar, export the calendar
as an `.ics` file. Then use the path of that file.

**Warning:** A calendar link works as a password. A person who has the link can
read your calendar. Do not share it. If a person gets the link, make a new
link (Google: **Reset**; Outlook: **Reset links**).

### Set the calendar

Put the links in the private file `~/.config/omarchy-alarm/calendars`. Put one
link or file on each line. A line that starts with `#` is a comment.

```sh
mkdir -p -m 700 ~/.config/omarchy-alarm
echo "https://calendar.google.com/calendar/ical/.../basic.ics" >> ~/.config/omarchy-alarm/calendars
chmod 600 ~/.config/omarchy-alarm/calendars
```

The plugin reads the file again when you save it. Use this file for the
links, not the `calendar` setting. The shell keeps its settings in
`~/.config/omarchy/shell.json`, and that file is often in a dotfiles repo.

You can also use:

- A `webcal://` link. The plugin changes it to `https://`.
- The path of a file, for example `~/calendar.ics`.

The plugin loads links that start with `https://` only. It does not load
`http://` links, and it stops a load that moves to an `http://` address.
The plugin gives the link to `curl` on its input, not in its command, so
other programs on the computer do not see the link.

The `calendar` setting also accepts links, with a space between them or as a
JSON list. The plugin uses the links in the file and in the setting.

To show a name for a calendar, put a space and `#` after its link. Then add
the name. For example, put `# Work` after the link. The name shows below each
meeting from that calendar.

To remove a calendar, remove its link from the file or the setting.

### How calendar alarms work

- The panel shows the meetings that start in the next 2 days. It puts
  the meetings in groups by day.
- Meeting alarms are off by default. Select the bell next to a meeting
  to turn its alarm on or off.
- For a meeting that repeats, select **This one** or **Every** followed
  by the meeting name. Push Esc or click outside the box to cancel.
- If the alarm is on, it rings `calendarLead` minutes before the meeting
  starts. The full screen shows **CALENDAR**, the start time and the
  meeting name.
- Each meeting rings one time. Snooze makes a usual one-time alarm.
- All-day events and cancelled meetings do not ring.
- If you turn on an alarm after its set time, it rings immediately.
  If the shell starts less than 15 minutes after a meeting starts, an
  alarm that is on can still ring. Older meetings do not ring.
- The plugin loads the calendars again when you open the panel if the
  last successful load was more than 60 seconds ago.
- The plugin reads each calendar in a separate thread, so a large calendar
  does not stop the shell. For a very large calendar, the plugin stops after
  a limit and some meetings do not show. The log shows a warning.
- If a calendar does not load, the panel shows an error. The meetings from the
  last load stay. The log does not show the calendar link.
- Google and Outlook can take some hours to show a change in the link.

## Commands

You can use these commands in a script or in a key binding.

| Command | Result |
|---|---|
| `omarchy-shell shell toggle io.github.ruffbudda.alarm` | Opens or closes the panel. |
| `omarchy-shell alarm add "14:30" "Call Sam"` | Adds an alarm. Use the same time text as in the panel. |
| `omarchy-shell alarm list` | Shows the alarms and meetings as JSON. Each meeting has a `key` and an `enabled` value. |
| `omarchy-shell alarm setMeeting "<key>" true` | Turns on the alarm for one meeting. Use `false` to turn it off. |
| `omarchy-shell alarm snooze` | Snoozes the alarm that shows. |
| `omarchy-shell alarm dismiss` | Closes the alarm that shows. |

Example key binding for your Hyprland bindings file:

```
bindd = SUPER ALT, A, Alarm, exec, omarchy-shell shell toggle io.github.ruffbudda.alarm
```

## Alarm file

Alarm saves the set alarms in `~/.local/state/omarchy-alarm/alarm.json`.
The file also keeps the alarms that show on the screen until you close them.

A one-time alarm that was missed (for example, the computer was off) shows
if it is less than six hours late. Alarm deletes older missed one-time
alarms. A missed repeating alarm moves to its next day.

## Remove

```sh
omarchy plugin remove io.github.ruffbudda.alarm
```

The alarm file and the calendars file stay on your computer. To delete them, run:

```sh
rm -r ~/.local/state/omarchy-alarm ~/.config/omarchy-alarm
```

## Tests

The alarm rules are in `AlarmLogic.js` and the calendar rules are in
`CalendarLogic.js`. These files have no QML types. To run the tests, you need
Node.js:

```sh
node AlarmLogic.test.cjs
node CalendarLogic.test.cjs
```

A test that fails stops the run with an error.

## License

[MIT](LICENSE)
