.pragma library

// Pure alarm logic. This file has no QML types, so node can test it.

var MAX_DURATION_MIN = 7 * 24 * 60

function sortedDays(days) {
  var seen = {}
  var out = []
  // A QML list (for example from a Repeater modelData) is not an Array,
  // but it has a length and indexes. Accept both.
  var src = days && typeof days === "object" && typeof days.length === "number" ? days : []
  for (var i = 0; i < src.length; i++) {
    var d = Math.floor(Number(src[i]))
    if (d >= 0 && d <= 6 && !seen[d]) { seen[d] = true; out.push(d) }
  }
  return out.sort(function(a, b) { return a - b })
}

// Find the next time after afterMs at hour:minute local time.
// days holds weekday numbers (0 is Sunday). An empty list means "any day".
function nextOccurrence(hour, minute, days, afterMs) {
  var list = sortedDays(days)
  for (var i = 0; i <= 8; i++) {
    var d = new Date(afterMs)
    d.setHours(0, 0, 0, 0)
    d.setDate(d.getDate() + i)
    d.setHours(hour, minute, 0, 0)
    if (d.getTime() <= afterMs) continue
    if (list.length === 0 || list.indexOf(d.getDay()) !== -1) return d.getTime()
  }
  return 0
}

// Read a time at the start of text. Return null if text has no time there.
// Clock times: 14:30, 2:30pm, 2:30 pm, 7am. Delays: 20m, 20min, 1h, 1h30, 1h30m.
// The result: { at, hour, minute, delay, rest }. delay is in minutes, or 0.
function parseWhen(text, nowMs) {
  var s = String(text || "")
  var lead = s.match(/^\s*/)[0].length
  var t = s.substring(lead)
  var m

  m = t.match(/^(\d{1,2}):(\d{2})(?:\s*([ap])\.?m?\.?)?(?=\s|$)/i)
  if (!m) {
    var m2 = t.match(/^(\d{1,2})\s*([ap])\.?m\.?(?=\s|$)/i)
    if (m2) m = [m2[0], m2[1], "00", m2[2]]
  }
  if (m) {
    var h = Number(m[1]), min = Number(m[2])
    if (min > 59) return null
    if (m[3]) {
      if (h < 1 || h > 12) return null
      var pm = m[3].toLowerCase() === "p"
      h = (h % 12) + (pm ? 12 : 0)
    } else if (h > 23) {
      return null
    }
    return {
      at: nextOccurrence(h, min, [], nowMs),
      hour: h, minute: min, delay: 0,
      rest: t.substring(m[0].length).trim()
    }
  }

  m = t.match(/^(\d{1,3})h(?:(\d{1,2})(?:m|min)?)?(?=\s|$)/i)
  var delay = -1
  if (m) {
    if (m[2] && Number(m[2]) > 59) return null
    delay = Number(m[1]) * 60 + Number(m[2] || 0)
  } else {
    m = t.match(/^(\d{1,5})(?:m|min|mins)(?=\s|$)/i)
    if (m) delay = Number(m[1])
  }
  if (m && delay > 0 && delay <= MAX_DURATION_MIN) {
    var at = nowMs + delay * 60000
    var d = new Date(at)
    return {
      at: at, hour: d.getHours(), minute: d.getMinutes(), delay: delay,
      rest: t.substring(m[0].length).trim()
    }
  }
  return null
}

function cleanNote(text, maxLength) {
  return String(text || "").replace(/\s+/g, " ").trim().substring(0, maxLength)
}

function cleanAlarm(src, index, maxLength) {
  var t = Math.floor(Number(src && src.at) || 0)
  if (t <= 0) return null
  var a = {
    id: String(src.id || (t + "-" + index)),
    at: t,
    note: cleanNote(src.note, maxLength),
    days: sortedDays(src.days)
  }
  if (src.calendar === true) a.calendar = true
  return a
}

function choiceMap(value) {
  return value && typeof value === "object" && !Array.isArray(value) ? value : {}
}

function cleanCalendarChoices(value, nowMs) {
  var src = choiceMap(value)
  var series = choiceMap(src.series), one = choiceMap(src.one)
  var out = { series: {}, one: {} }
  // From the most recent edit to the oldest. Keep the newest choices at the cap.
  var ids = Object.keys(series)
  var kept = []
  for (var i = ids.length - 1; i >= 0 && kept.length < 300; i--) {
    var uid = ids[i]
    if (uid && typeof series[uid] === "boolean") kept.push(uid)
  }
  kept.reverse().forEach(function(key) {
    Object.defineProperty(out.series, key, { value: series[key], enumerable: true, writable: true, configurable: true })
  })
  ids = Object.keys(one)
  kept = []
  for (var j = ids.length - 1; j >= 0 && kept.length < 500; j--) {
    var id = ids[j]
    var entry = choiceMap(one[id])
    if (id && typeof entry.on === "boolean" && Number.isFinite(entry.start)
        && entry.start > 0 && entry.start >= nowMs - 2 * 86400000) kept.push(id)
  }
  kept.reverse().forEach(function(key) {
    Object.defineProperty(out.one, key, {
      value: { on: one[key].on, start: one[key].start }, enumerable: true, writable: true, configurable: true
    })
  })
  return out
}

// Read the alarm file. The result: { alarms, ringing, fired, calendarChoices }.
// fired lists the calendar alarms that rang already: [{ id, at }].
// A missed one-time alarm rings if it is newer than graceMs. Older ones go away.
// A missed repeating alarm moves to its next time.
function parseState(raw, nowMs, graceMs, maxAlarms, maxLength) {
  var data = JSON.parse(raw)
  if (!data || typeof data !== "object") data = {}
  // An old file can contain one alarm with no list.
  var src = Array.isArray(data.alarms) ? data.alarms : (data.at ? [data] : [])
  var ringSrc = Array.isArray(data.ringing) ? data.ringing : []
  var alarms = [], ringing = []
  for (var i = 0; i < src.length && alarms.length < maxAlarms; i++) {
    var a = cleanAlarm(src[i], i, maxLength)
    if (!a) continue
    if (a.at < nowMs - graceMs) {
      if (a.days.length === 0) continue
      var d = new Date(a.at)
      a.at = nextOccurrence(d.getHours(), d.getMinutes(), a.days, nowMs)
      if (!a.at) continue
    }
    alarms.push(a)
  }
  for (var j = 0; j < ringSrc.length && ringing.length < maxAlarms; j++) {
    var r = cleanAlarm(ringSrc[j], "r" + j, maxLength)
    if (r && r.at >= nowMs - graceMs) ringing.push(r)
  }
  var fired = []
  var firedSrc = Array.isArray(data.calendarFired) ? data.calendarFired : []
  for (var k = 0; k < firedSrc.length && fired.length < 500; k++) {
    var f = firedSrc[k]
    var fat = Math.floor(Number(f && f.at) || 0)
    if (f && typeof f.id === "string" && fat >= nowMs - 2 * 86400000) fired.push({ id: f.id, at: fat })
  }
  return { alarms: sortAlarms(alarms), ringing: ringing, fired: fired, calendarChoices: cleanCalendarChoices(data.calendarChoices, nowMs) }
}

function sortAlarms(list) {
  return list.slice().sort(function(a, b) { return a.at - b.at })
}

// Move the alarms that are due into the ringing list.
// A repeating alarm stays in the list at its next time.
// The result: { alarms, due }, or null if no alarm is due.
function takeDue(alarms, nowMs) {
  var due = [], keep = []
  for (var i = 0; i < alarms.length; i++) {
    var a = alarms[i]
    if (a.at > nowMs) { keep.push(a); continue }
    due.push({ id: a.id + "@" + a.at, at: a.at, note: a.note, days: [] })
    if (a.days && a.days.length > 0) {
      var d = new Date(a.at)
      var next = nextOccurrence(d.getHours(), d.getMinutes(), a.days, Math.max(nowMs, a.at))
      if (next) keep.push({ id: a.id, at: next, note: a.note, days: a.days.slice() })
    }
  }
  if (due.length === 0) return null
  return { alarms: sortAlarms(keep), due: due }
}

function serialize(alarms, ringing, fired, calendarChoices, nowMs) {
  var data = { alarms: alarms, ringing: ringing }
  if (fired && fired.length > 0) data.calendarFired = fired
  if (calendarChoices) data.calendarChoices = cleanCalendarChoices(calendarChoices, nowMs === undefined ? Date.now() : nowMs)
  return JSON.stringify(data, null, 2) + "\n"
}

function sameDays(a, b) {
  var x = sortedDays(a), y = sortedDays(b)
  if (x.length !== y.length) return false
  for (var i = 0; i < x.length; i++) if (x[i] !== y[i]) return false
  return true
}

// For node tests. QML ignores this line.
if (typeof module !== "undefined") module.exports = {
  nextOccurrence: nextOccurrence, parseWhen: parseWhen, parseState: parseState,
  takeDue: takeDue, serialize: serialize, sortedDays: sortedDays, sameDays: sameDays,
  cleanCalendarChoices: cleanCalendarChoices, cleanNote: cleanNote, sortAlarms: sortAlarms
}
