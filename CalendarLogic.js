.pragma library

// Read iCalendar (.ics) text and find the meetings in a time window.
// This file has no QML types, so node can test it.
//
// Supported: VEVENT with DTSTART (UTC, TZID, or floating), RRULE (DAILY,
// WEEKLY, MONTHLY, YEARLY with INTERVAL, COUNT, UNTIL, BYDAY, BYMONTHDAY,
// BYMONTH), EXDATE, RECURRENCE-ID, STATUS:CANCELLED, and VTIMEZONE.
// All-day events are ignored: they do not get an alarm.

var DAY = 86400000
var WEEKDAYS = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
var MAX_PERIODS = 20000
// The most steps of repeat expansion for one calendar. A calendar that
// needs more steps gives its meetings up to that point, and "truncated".
var EXPANSION_BUDGET = 200000

function unescapeText(v) {
  return String(v).replace(/\\([\\;,nN])/g, function(m, c) {
    return c === "n" || c === "N" ? " " : c
  }).replace(/\s+/g, " ").trim()
}

// Split "NAME;P=1;Q="a:b":value" into name, params and value.
function splitLine(line) {
  var inQuote = false
  for (var i = 0; i < line.length; i++) {
    var c = line[i]
    if (c === '"') inQuote = !inQuote
    else if (c === ":" && !inQuote) break
  }
  if (i >= line.length) return null
  var head = line.substring(0, i), value = line.substring(i + 1)
  var parts = head.split(";")
  var params = {}
  for (var j = 1; j < parts.length; j++) {
    var eq = parts[j].indexOf("=")
    if (eq > 0) params[parts[j].substring(0, eq).toUpperCase()] = parts[j].substring(eq + 1).replace(/^"|"$/g, "")
  }
  return { name: parts[0].toUpperCase(), params: params, value: value }
}

// Wall time: local clock values, kept as a UTC number so that the math
// does not depend on the timezone of this computer.
function wall(y, mo, d, h, mi, s) { return Date.UTC(y, mo, d, h || 0, mi || 0, s || 0) }

function parseDateTime(value, params) {
  var m = String(value).trim().match(/^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$/)
  if (!m) return null
  var isDate = !m[4] || (params && params.VALUE === "DATE")
  return {
    wall: wall(+m[1], +m[2] - 1, +m[3], isDate ? 0 : +m[4], isDate ? 0 : +m[5], isDate ? 0 : +(m[6] || 0)),
    utc: !!m[7],
    date: isDate,
    tzid: params && params.TZID ? params.TZID : ""
  }
}

function parseOffset(v) {
  var m = String(v).trim().match(/^([+-])(\d{2})(\d{2})(\d{2})?$/)
  if (!m) return 0
  var ms = ((+m[2]) * 3600 + (+m[3]) * 60 + (+(m[4] || 0))) * 1000
  return m[1] === "-" ? -ms : ms
}

function parseRule(v) {
  var out = {}
  String(v).split(";").forEach(function(p) {
    var eq = p.indexOf("=")
    if (eq > 0) out[p.substring(0, eq).toUpperCase()] = p.substring(eq + 1)
  })
  var rule = {
    freq: (out.FREQ || "").toUpperCase(),
    interval: Math.max(1, parseInt(out.INTERVAL || "1", 10) || 1),
    count: out.COUNT ? parseInt(out.COUNT, 10) : 0,
    until: out.UNTIL ? parseDateTime(out.UNTIL, {}) : null,
    byday: [], bymonthday: [], bymonth: []
  }
  if (out.BYDAY) out.BYDAY.split(",").forEach(function(d) {
    var m = d.trim().toUpperCase().match(/^([+-]?\d{1,2})?(SU|MO|TU|WE|TH|FR|SA)$/)
    if (m) rule.byday.push({ n: m[1] ? parseInt(m[1], 10) : 0, wd: WEEKDAYS.indexOf(m[2]) })
  })
  if (out.BYMONTHDAY) out.BYMONTHDAY.split(",").forEach(function(d) {
    var n = parseInt(d, 10); if (n) rule.bymonthday.push(n)
  })
  if (out.BYMONTH) out.BYMONTH.split(",").forEach(function(d) {
    var n = parseInt(d, 10); if (n >= 1 && n <= 12) rule.bymonth.push(n - 1)
  })
  return rule
}

function parse(text) {
  var lines = String(text || "").replace(/\r\n?/g, "\n").replace(/\n[ \t]/g, "").split("\n")
  var events = [], zones = {}
  var stack = [], cur = null, zone = null, sub = null
  for (var i = 0; i < lines.length; i++) {
    var p = splitLine(lines[i])
    if (!p) continue
    if (p.name === "BEGIN") {
      var kind = p.value.trim().toUpperCase()
      stack.push(kind)
      if (kind === "VEVENT") cur = { uid: "", summary: "", start: null, rule: null, exdates: [], recurrenceId: null, cancelled: false }
      else if (kind === "VTIMEZONE") zone = { tzid: "", rules: [] }
      else if (zone && (kind === "STANDARD" || kind === "DAYLIGHT")) sub = { start: null, from: 0, to: 0, rule: null }
      continue
    }
    if (p.name === "END") {
      var done = stack.pop()
      if (done === "VEVENT" && cur) { if (cur.start) events.push(cur); cur = null }
      else if (done === "VTIMEZONE" && zone) { if (zone.tzid) zones[zone.tzid] = zone.rules; zone = null }
      else if ((done === "STANDARD" || done === "DAYLIGHT") && zone && sub) { if (sub.start) zone.rules.push(sub); sub = null }
      continue
    }
    var top = stack[stack.length - 1]
    if (top === "VEVENT" && cur) {
      if (p.name === "UID") cur.uid = p.value.trim()
      else if (p.name === "SUMMARY") cur.summary = unescapeText(p.value)
      else if (p.name === "DTSTART") cur.start = parseDateTime(p.value, p.params)
      else if (p.name === "RRULE") cur.rule = parseRule(p.value)
      else if (p.name === "EXDATE") p.value.split(",").forEach(function(v) {
        var d = parseDateTime(v, p.params); if (d) cur.exdates.push(d)
      })
      else if (p.name === "RECURRENCE-ID") cur.recurrenceId = parseDateTime(p.value, p.params)
      else if (p.name === "STATUS") cur.cancelled = p.value.trim().toUpperCase() === "CANCELLED"
    } else if (top === "VTIMEZONE" && zone) {
      if (p.name === "TZID") zone.tzid = p.value.trim()
    } else if ((top === "STANDARD" || top === "DAYLIGHT") && sub) {
      if (p.name === "DTSTART") sub.start = parseDateTime(p.value, p.params)
      else if (p.name === "TZOFFSETFROM") sub.from = parseOffset(p.value)
      else if (p.name === "TZOFFSETTO") sub.to = parseOffset(p.value)
      else if (p.name === "RRULE") sub.rule = parseRule(p.value)
    }
  }
  return { events: events, zones: zones }
}

// Weekday n of a month (n = 1 is the first, n = -1 is the last). Return the day, or 0.
function nthWeekday(y, mo, wd, n) {
  var days = new Date(Date.UTC(y, mo + 1, 0)).getUTCDate()
  var list = []
  for (var d = 1; d <= days; d++) if (new Date(Date.UTC(y, mo, d)).getUTCDay() === wd) list.push(d)
  var i = n > 0 ? n - 1 : list.length + n
  return i >= 0 && i < list.length ? list[i] : 0
}

// The days of one month that match the rule. The result is a sorted list.
function monthDays(y, mo, rule, baseDay) {
  var days = new Date(Date.UTC(y, mo + 1, 0)).getUTCDate()
  var out = []
  if (rule.byday.length > 0) {
    rule.byday.forEach(function(b) {
      if (b.n) { var d = nthWeekday(y, mo, b.wd, b.n); if (d) out.push(d) }
      else for (var d2 = 1; d2 <= days; d2++) if (new Date(Date.UTC(y, mo, d2)).getUTCDay() === b.wd) out.push(d2)
    })
    if (rule.bymonthday.length > 0) out = out.filter(function(d) {
      return rule.bymonthday.some(function(n) { return (n > 0 ? n : days + n + 1) === d })
    })
  } else if (rule.bymonthday.length > 0) {
    rule.bymonthday.forEach(function(n) { var d = n > 0 ? n : days + n + 1; if (d >= 1 && d <= days) out.push(d) })
  } else if (baseDay <= days) {
    out.push(baseDay)
  }
  return out.sort(function(a, b) { return a - b }).filter(function(d, i, a) { return i === 0 || a[i - 1] !== d })
}

// Make the wall times of a rule. stopFn(wallMs) returns true to stop.
// emit(wallMs) gets each time in order. The base time is the first time.
function expandRule(baseWall, rule, emit, stopFn) {
  var b = new Date(baseWall)
  var by = b.getUTCFullYear(), bmo = b.getUTCMonth(), bd = b.getUTCDate()
  var tod = baseWall - wall(by, bmo, bd)
  var count = 0
  function out(w) {
    if (w < baseWall) return false
    if (rule.until) {
      // A UTC end needs the timezone of the event: untilCheck has it.
      if (rule.until.utc && rule.untilCheck) { if (rule.untilCheck(w)) return true }
      else if (w > rule.until.wall + (rule.until.date ? DAY - 1 : 0)) return true
    }
    if (stopFn(w)) return true
    count++
    emit(w)
    return rule.count > 0 && count >= rule.count
  }
  for (var k = 0; k < MAX_PERIODS; k++) {
    var cands = []
    if (rule.freq === "DAILY") {
      var dw = wall(by, bmo, bd + k * rule.interval)
      var dd = new Date(dw)
      var ok = (rule.bymonth.length === 0 || rule.bymonth.indexOf(dd.getUTCMonth()) !== -1)
        && (rule.byday.length === 0 || rule.byday.some(function(x) { return x.wd === dd.getUTCDay() }))
        && (rule.bymonthday.length === 0 || monthDays(dd.getUTCFullYear(), dd.getUTCMonth(), { byday: [], bymonthday: rule.bymonthday }, 0).indexOf(dd.getUTCDate()) !== -1)
      if (ok) cands.push(dw + tod)
    } else if (rule.freq === "WEEKLY") {
      // Weeks start on Monday.
      var mondayOffset = (b.getUTCDay() + 6) % 7
      var weekStart = wall(by, bmo, bd - mondayOffset + k * 7 * rule.interval)
      var wds = rule.byday.length > 0 ? rule.byday.map(function(x) { return x.wd }) : [b.getUTCDay()]
      for (var i = 0; i < 7; i++) {
        var w = weekStart + i * DAY
        var wd = new Date(w).getUTCDay()
        if (wds.indexOf(wd) !== -1 && (rule.bymonth.length === 0 || rule.bymonth.indexOf(new Date(w).getUTCMonth()) !== -1))
          cands.push(wall(new Date(w).getUTCFullYear(), new Date(w).getUTCMonth(), new Date(w).getUTCDate()) + tod)
      }
    } else if (rule.freq === "MONTHLY") {
      var mIndex = bmo + k * rule.interval
      var my = by + Math.floor(mIndex / 12), mm = ((mIndex % 12) + 12) % 12
      if (rule.bymonth.length === 0 || rule.bymonth.indexOf(mm) !== -1)
        monthDays(my, mm, rule, bd).forEach(function(d) { cands.push(wall(my, mm, d) + tod) })
    } else if (rule.freq === "YEARLY") {
      var yy = by + k * rule.interval
      var months = rule.bymonth.length > 0 ? rule.bymonth : [bmo]
      months.forEach(function(mo) {
        monthDays(yy, mo, rule, bd).forEach(function(d) { cands.push(wall(yy, mo, d) + tod) })
      })
    } else {
      return
    }
    cands.sort(function(a, c) { return a - c })
    for (var j = 0; j < cands.length; j++) if (out(cands[j])) return
    // Stop when the next period starts after the window, also when this
    // period had no match.
    var nextStart = rule.freq === "DAILY" ? wall(by, bmo, bd + (k + 1) * rule.interval)
      : rule.freq === "WEEKLY" ? wall(by, bmo, bd - (b.getUTCDay() + 6) % 7 + (k + 1) * 7 * rule.interval)
      : rule.freq === "MONTHLY" ? wall(by, bmo + (k + 1) * rule.interval, 1)
      : wall(by + (k + 1) * rule.interval, 0, 1)
    if (stopFn(nextStart)) return
  }
}

// The UTC offset of a VTIMEZONE at a wall time.
function zoneOffset(rules, w) {
  var y = new Date(w).getUTCFullYear()
  var best = null, bestAt = -Infinity, first = null
  rules.forEach(function(r) {
    if (!first || r.start.wall < first.start.wall) first = r
    var onsets = []
    if (!r.rule) onsets.push(r.start.wall)
    else {
      var rule = r.rule
      expandRule(r.start.wall, rule, function(t) { onsets.push(t) }, function(t) { return new Date(t).getUTCFullYear() > y })
    }
    onsets.forEach(function(t) {
      if (t <= w && t > bestAt) { bestAt = t; best = r }
    })
  })
  if (best) return best.to
  return first ? first.from : 0
}

// The UTC offset of an IANA timezone, if this JavaScript engine has Intl.
function intlOffset(tzid, w) {
  try {
    if (typeof Intl === "undefined" || !Intl.DateTimeFormat) return null
    var f = new Intl.DateTimeFormat("en-US", { timeZone: tzid, hourCycle: "h23",
      year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit" })
    // Two passes, so that the result is correct near a clock change.
    var guess = w
    for (var i = 0; i < 2; i++) {
      var parts = {}
      f.formatToParts(new Date(guess)).forEach(function(p) { parts[p.type] = p.value })
      var asWall = wall(+parts.year, +parts.month - 1, +parts.day, +parts.hour % 24, +parts.minute, +parts.second)
      var off = asWall - guess
      guess = w - off
    }
    return w - guess
  } catch (e) {
    return null
  }
}

function toUtc(dt, zones) {
  if (dt.utc) return dt.wall
  if (dt.tzid) {
    if (zones[dt.tzid] && zones[dt.tzid].length > 0) return dt.wall - zoneOffset(zones[dt.tzid], dt.wall)
    var off = intlOffset(dt.tzid, dt.wall)
    if (off !== null) return dt.wall - off
  }
  // Floating time, or an unknown timezone: use the local time of this computer.
  var d = new Date(dt.wall)
  return new Date(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate(), d.getUTCHours(), d.getUTCMinutes(), d.getUTCSeconds()).getTime()
}

// Find the meetings that start between fromMs and toMs.
// The result is sorted by start. The choice key uses the original start for repeats.
// budget is the most expansion steps for all events together (default
// EXPANSION_BUDGET). The result has truncated: true when the budget ran out.
function occurrences(cal, fromMs, toMs, budget) {
  var zones = cal.zones || {}
  var left = budget > 0 ? budget : EXPANSION_BUDGET
  var truncated = false
  var overrides = {}
  cal.events.forEach(function(e) {
    if (e.recurrenceId) overrides[e.uid + "@" + toUtc(e.recurrenceId, zones)] = e
  })
  var out = []
  function add(e, start, originalStart) {
    var recurring = originalStart !== undefined || !!(e.rule && e.rule.freq)
    var uid = e.uid || e.summary
    var key = recurring ? uid + "@" + (originalStart === undefined ? start : originalStart) : uid
    if (start >= fromMs && start <= toMs)
      out.push({ id: "cal:" + uid + "@" + start, uid: uid, recurring: recurring, key: key, start: start, note: e.summary })
  }
  cal.events.forEach(function(e) {
    if (truncated || e.start.date) return
    if (--left < 0) { truncated = true; return }
    if (e.recurrenceId) {
      if (!e.cancelled) add(e, toUtc(e.start, zones), toUtc(e.recurrenceId, zones))
      return
    }
    if (e.cancelled) return
    var ex = {}
    e.exdates.forEach(function(d) { ex[d.date ? "d" + d.wall : toUtc({ wall: d.wall, utc: d.utc, tzid: d.tzid || e.start.tzid }, zones)] = true })
    function emit(w) {
      var start = toUtc({ wall: w, utc: e.start.utc, tzid: e.start.tzid }, zones)
      if (ex[start] || ex["d" + (w - (w % DAY))]) return
      if (overrides[e.uid + "@" + start]) return
      add(e, start)
    }
    if (!e.rule || !e.rule.freq) { emit(e.start.wall); return }
    var rule = e.rule
    if (rule.until && rule.until.utc) {
      rule.untilCheck = function(w) { return toUtc({ wall: w, utc: e.start.utc, tzid: e.start.tzid }, zones) > rule.until.wall }
    }
    // Stop a little after the window, in wall time. 2 days is more than any UTC offset.
    expandRule(e.start.wall, rule, emit, function(w) {
      if (--left < 0) { truncated = true; return true }
      return w > toMs + 2 * DAY
    })
  })
  out.sort(function(a, b) { return a.start - b.start })
  out.truncated = truncated
  return out
}

// Read the "calendar" setting: one link or path, a list, or a JSON list.
// webcal:// becomes https://. A path that starts with / or ~/ becomes file://.
// The result: a list of unique links, 10 at most. Bad values are ignored.
function normalizeSources(value, home) {
  var list = []
  if (Array.isArray(value)) list = value
  else if (typeof value === "string") {
    var text = value.trim()
    if (text.charAt(0) === "[") {
      try { var parsed = JSON.parse(text); if (Array.isArray(parsed)) list = parsed } catch (e) { list = [] }
    } else list = text.split(/\s+/)
  }
  var out = []
  list.forEach(function(v) {
    if (typeof v !== "string") return
    var s = v.trim()
    if (s === "") return
    if (/^webcals?:\/\//i.test(s)) s = "https://" + s.replace(/^webcals?:\/\//i, "")
    else if (s.indexOf("~/") === 0 && home) s = "file://" + home + s.substring(1)
    else if (s.charAt(0) === "/") s = "file://" + s
    // Private links hold a token: plain http is refused.
    if (!/^(https|file):\/\/\S+$/i.test(s)) return
    if (out.indexOf(s) === -1 && out.length < 10) out.push(s)
  })
  return out
}

// A curl config line for one link. The link goes to curl on stdin, so it is
// not in the process arguments. A link with a line break is refused ("").
function curlConfig(url) {
  if (typeof url !== "string" || url === "" || /[\r\n]/.test(url)) return ""
  return 'url = "' + url.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"\n'
}

// Read the private calendars file: one link or path on each line.
// A "#" at the start of a line, or after a space, starts a comment.
function sourceEntries(text) {
  if (typeof text !== "string") return []
  var out = []
  text.split(/\r?\n/).forEach(function(line) {
    var comment = line.search(/(^|\s)#/)
    var src = (comment < 0 ? line : line.substring(0, comment)).trim()
    var label = comment < 0 ? "" : line.substring(line.indexOf("#", comment) + 1).trim()
    if (src !== "") out.push({ src: src, label: label })
  })
  return out
}

function sourceLines(text) {
  return sourceEntries(text).map(function(entry) { return entry.src })
}

function meetingEnabled(meeting, choices, calendarDefault) {
  var one = choices && choices.one
  if (one && Object.prototype.hasOwnProperty.call(one, meeting.key)) return one[meeting.key].on
  var series = choices && choices.series
  if (series && Object.prototype.hasOwnProperty.call(series, meeting.uid)) return series[meeting.uid]
  return calendarDefault === true
}

// Make alarms from meetings. Each alarm rings leadMs before its meeting.
// Leave out the alarms that rang already, and meetings that started more
// than graceMs ago. The result is sorted by alarm time.
function alarmsFrom(meetings, leadMs, fired, nowMs, graceMs) {
  var done = {}
  ;(fired || []).forEach(function(f) { done[f.id] = true })
  var seen = {}
  var out = []
  meetings.forEach(function(m) {
    if (m.enabled === false || done[m.id] || seen[m.id] || m.start <= nowMs - graceMs) return
    seen[m.id] = true
    out.push({ id: m.id, at: m.start - leadMs, start: m.start, note: m.note || "", days: [], calendar: true })
  })
  return out.sort(function(a, b) { return a.at - b.at })
}

// For node tests. QML ignores this line.
if (typeof module !== "undefined") module.exports = {
  sourceEntries: sourceEntries, curlConfig: curlConfig, sourceLines: sourceLines, meetingEnabled: meetingEnabled,
  parse: parse, occurrences: occurrences, normalizeSources: normalizeSources, alarmsFrom: alarmsFrom, toUtc: toUtc, zoneOffset: zoneOffset, parseDateTime: parseDateTime
}
