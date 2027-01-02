// Tests for CalendarLogic.js. Run: node CalendarLogic.test.cjs
const fs = require("fs"), assert = require("assert");
const src = fs.readFileSync(require("path").join(__dirname, "CalendarLogic.js"), "utf8").replace(/^\.pragma library\s*/, "");
const mod = { exports: {} }; new Function("module", src)(mod); const C = mod.exports;
let n = 0; const t = (name, fn) => { fn(); n++; console.log("ok", name); };
const Z = s => Date.parse(s);
const wrap = body => ["BEGIN:VCALENDAR","VERSION:2.0",
 "BEGIN:VTIMEZONE","TZID:Eastern Standard Time",
 "BEGIN:STANDARD","DTSTART:16011104T020000","RRULE:FREQ=YEARLY;BYDAY=1SU;BYMONTH=11","TZOFFSETFROM:-0400","TZOFFSETTO:-0500","END:STANDARD",
 "BEGIN:DAYLIGHT","DTSTART:16010311T020000","RRULE:FREQ=YEARLY;BYDAY=2SU;BYMONTH=3","TZOFFSETFROM:-0500","TZOFFSETTO:-0400","END:DAYLIGHT",
 "END:VTIMEZONE",
 "BEGIN:VTIMEZONE","TZID:Arabian Standard Time","BEGIN:STANDARD","DTSTART:16010101T000000","TZOFFSETFROM:+0400","TZOFFSETTO:+0400","END:STANDARD","END:VTIMEZONE",
 ...body, "END:VCALENDAR"].join("\r\n");
const ev = (lines) => ["BEGIN:VEVENT", ...lines, "END:VEVENT"];
const occ = (ics, a, b) => C.occurrences(C.parse(ics), Z(a), Z(b));

t("UTC+4 single (Outlook tz name)", () => {
  const r = occ(wrap(ev(["UID:a","SUMMARY:Standup","DTSTART;TZID=Arabian Standard Time:20261231T093000"])), "2026-12-31T00:00Z", "2027-01-01T00:00Z");
  assert.equal(r.length, 1); assert.equal(r[0].start, Z("2026-12-31T05:30Z")); assert.equal(r[0].note, "Standup"); });
t("Eastern weekly across DST start", () => {
  const r = occ(wrap(ev(["UID:b","SUMMARY:Weekly","DTSTART;TZID=Eastern Standard Time:20260302T090000","RRULE:FREQ=WEEKLY;BYDAY=MO"])), "2026-03-01T00:00Z", "2026-03-10T00:00Z");
  assert.deepEqual(r.map(x => x.start), [Z("2026-03-02T14:00Z"), Z("2026-03-09T13:00Z")]); });
t("Eastern across DST end", () => {
  const r = occ(wrap(ev(["UID:b2","SUMMARY:W","DTSTART;TZID=Eastern Standard Time:20261026T090000","RRULE:FREQ=WEEKLY"])), "2026-10-25T00:00Z", "2026-11-03T00:00Z");
  assert.deepEqual(r.map(x => x.start), [Z("2026-10-26T13:00Z"), Z("2026-11-02T14:00Z")]); });
t("IANA tz via Intl fallback", () => {
  const r = occ(wrap(ev(["UID:c","SUMMARY:NY","DTSTART;TZID=America/New_York:20260709T100000"])), "2026-07-01T00:00Z", "2026-08-01T00:00Z");
  assert.equal(r[0].start, Z("2026-07-09T14:00Z")); });
t("UTC daily COUNT=3", () => {
  const r = occ(wrap(ev(["UID:d","SUMMARY:D","DTSTART:20261228T080000Z","RRULE:FREQ=DAILY;COUNT=3"])), "2026-12-01T00:00Z", "2027-02-01T00:00Z");
  assert.equal(r.length, 3); assert.equal(r[2].start, Z("2026-12-30T08:00Z")); });
t("EXDATE + moved + cancelled instance", () => {
  const ics = wrap([
    ...ev(["UID:e","SUMMARY:Sync","DTSTART:20270104T100000Z","RRULE:FREQ=DAILY;COUNT=5","EXDATE:20270105T100000Z"]),
    ...ev(["UID:e","SUMMARY:Sync moved","RECURRENCE-ID:20270106T100000Z","DTSTART:20270106T150000Z"]),
    ...ev(["UID:e","SUMMARY:Sync","RECURRENCE-ID:20270107T100000Z","DTSTART:20270107T100000Z","STATUS:CANCELLED"])]);
  const r = occ(ics, "2027-01-01T00:00Z", "2027-02-01T00:00Z");
  assert.deepEqual(r.map(x => [x.start, x.note]), [[Z("2027-01-04T10:00Z"),"Sync"],[Z("2027-01-06T15:00Z"),"Sync moved"],[Z("2027-01-08T10:00Z"),"Sync"]]); });
t("monthly last Friday", () => {
  const r = occ(wrap(ev(["UID:f","SUMMARY:Review","DTSTART:20260130T120000Z","RRULE:FREQ=MONTHLY;BYDAY=-1FR"])), "2026-12-01T00:00Z", "2027-02-01T00:00Z");
  assert.deepEqual(r.map(x => x.start), [Z("2026-12-25T12:00Z"), Z("2027-01-29T12:00Z")]); });
t("monthly by month day 31 skips short months", () => {
  const r = occ(wrap(ev(["UID:f2","SUMMARY:M","DTSTART:20270131T120000Z","RRULE:FREQ=MONTHLY"])), "2027-01-01T00:00Z", "2027-04-01T00:00Z");
  assert.deepEqual(r.map(x => x.start), [Z("2027-01-31T12:00Z"), Z("2027-03-31T12:00Z")]); });
t("yearly", () => assert.equal(occ(wrap(ev(["UID:y","SUMMARY:B","DTSTART:20200315T090000Z","RRULE:FREQ=YEARLY"])), "2027-01-01T00:00Z", "2027-12-31T00:00Z")[0].start, Z("2027-03-15T09:00Z")));
t("all-day and cancelled skipped", () => {
  const r = occ(wrap([...ev(["UID:g","SUMMARY:Holiday","DTSTART;VALUE=DATE:20261231"]), ...ev(["UID:h","SUMMARY:X","DTSTART:20261231T100000Z","STATUS:CANCELLED"])]), "2026-12-30T00:00Z", "2027-01-02T00:00Z");
  assert.equal(r.length, 0); });
t("folded + escaped summary", () => {
  const ics = wrap(ev(["UID:i","SUMMARY:Plan\\, review\\nnext", " step","DTSTART:20261231T100000Z"])).replace("next\r\n step", "next\r\n  step");
  assert.equal(occ(ics, "2026-12-31T00:00Z", "2027-01-01T00:00Z")[0].note, "Plan, review next step"); });
t("UNTIL utc on weekly", () => {
  const r = occ(wrap(ev(["UID:j","SUMMARY:U","DTSTART;TZID=Eastern Standard Time:20261201T090000","RRULE:FREQ=WEEKLY;UNTIL=20261215T140000Z"])), "2026-11-01T00:00Z", "2027-02-01T00:00Z");
  assert.equal(r.length, 3); });
t("biweekly TU,TH", () => {
  const r = occ(wrap(ev(["UID:k","SUMMARY:B","DTSTART:20270105T090000Z","RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,TH"])), "2027-01-01T00:00Z", "2027-01-31T00:00Z");
  assert.deepEqual(r.map(x => new Date(x.start).getUTCDate()), [5,7,19,21]); });
t("floating = local", () => {
  const r = occ(wrap(ev(["UID:l","SUMMARY:F","DTSTART:20261231T100000"])), "2026-12-29T00:00Z", "2027-01-02T00:00Z");
  assert.equal(r[0].start, new Date(2026,11,31,10,0,0).getTime()); });
t("old daily series is fast", () => {
  const t0 = Date.now();
  const r = occ(wrap(ev(["UID:m","SUMMARY:Old","DTSTART:20100101T070000Z","RRULE:FREQ=DAILY"])), "2026-12-31T00:00Z", "2027-01-01T00:00Z");
  assert.equal(r.length, 1); assert.ok(Date.now() - t0 < 500, "took " + (Date.now()-t0)); });
t("BYMONTH weekly with no match does not loop", () => {
  const r = occ(wrap(ev(["UID:n","SUMMARY:S","DTSTART:20260105T090000Z","RRULE:FREQ=WEEKLY;BYMONTH=6"])), "2026-12-01T00:00Z", "2027-01-01T00:00Z");
  assert.equal(r.length, 0); });
t("garbage input", () => { assert.equal(C.occurrences(C.parse(""), 0, 1e15).length, 0); assert.equal(C.occurrences(C.parse("<html>nope</html>"), 0, 1e15).length, 0); });
t("ids stable + unique", () => {
  const r = occ(wrap(ev(["UID:o","SUMMARY:S","DTSTART:20261231T080000Z","RRULE:FREQ=DAILY;COUNT=2"])), "2026-12-01T00:00Z", "2027-02-01T00:00Z");
  assert.notEqual(r[0].id, r[1].id); assert.ok(r[0].id.startsWith("cal:o@")); });
t("normalizeSources", () => {
  const N = v => C.normalizeSources(v, "/home/u");
  assert.deepEqual(N(""), []); assert.deepEqual(N(null), []); assert.deepEqual(N(42), []);
  assert.deepEqual(N("webcal://x.com/a.ics"), ["https://x.com/a.ics"]);
  assert.deepEqual(N("WEBCALS://x.com/a.ics"), ["https://x.com/a.ics"]);
  assert.deepEqual(N("~/cal.ics /tmp/b.ics"), ["file:///home/u/cal.ics", "file:///tmp/b.ics"]);
  assert.deepEqual(N('["https://a/x.ics", "https://a/x.ics", 5, "ftp://no", "javascript:alert(1)"]'), ["https://a/x.ics"]);
  assert.deepEqual(N(["https://a/1", " https://a/2 "]), ["https://a/1", "https://a/2"]);
  assert.deepEqual(N("[broken"), []);
  assert.equal(N(Array.from({length: 20}, (_, i) => "https://a/" + i)).length, 10);
  assert.deepEqual(N("-o /etc/passwd"), ["file:///etc/passwd"]); });
t("alarmsFrom", () => {
  const now = Z("2026-12-31T10:00Z"), lead = 5 * 60000, grace = 15 * 60000;
  const m = [{ id: "a", start: Z("2026-12-31T11:00Z"), note: "Later" }, { id: "b", start: Z("2026-12-31T10:30Z"), note: "Soon" },
    { id: "c", start: Z("2026-12-31T09:40Z"), note: "Old" }, { id: "d", start: Z("2026-12-31T09:50Z"), note: "Now" },
    { id: "b", start: Z("2026-12-31T10:30Z"), note: "Dup" }, { id: "e", start: Z("2026-12-31T12:00Z") }];
  const r = C.alarmsFrom(m, lead, [{ id: "a", at: 0 }], now, grace);
  assert.deepEqual(r.map(x => x.id), ["d", "b", "e"]);
  assert.equal(r[1].at, Z("2026-12-31T10:25Z")); assert.equal(r[1].calendar, true); assert.deepEqual(r[1].days, []);
  assert.equal(r[2].note, ""); });
t("sourceLines reads a private calendars file", () => {
  const txt = "# my calendars\r\nhttps://a.example/x.ics\n\n  webcal://b.example/y.ics  # work\n~/z.ics\n";
  assert.deepEqual(C.sourceLines(txt), ["https://a.example/x.ics", "webcal://b.example/y.ics", "~/z.ics"]);
  assert.deepEqual(C.normalizeSources(C.sourceLines(txt), "/home/u"), ["https://a.example/x.ics", "https://b.example/y.ics", "file:///home/u/z.ics"]);
  assert.deepEqual(C.sourceLines(""), []); assert.deepEqual(C.sourceLines(null), []); assert.deepEqual(C.sourceLines(undefined), []);
  assert.deepEqual(C.sourceLines("https://a.example/#frag"), ["https://a.example/#frag"]);
});
t("a moved single meeting keeps its UID key and gets a new fired ID", () => {
  const meeting = start => occ(wrap(ev(["UID:single", "DTSTART:" + start])),
    "2027-01-01T00:00Z", "2027-02-01T00:00Z")[0];
  const before = meeting("20270104T100000Z"), after = meeting("20270104T110000Z");
  assert.equal(before.uid, "single");
  assert.equal(before.recurring, false);
  assert.equal(before.key, "single");
  assert.equal(after.key, before.key);
  assert.notEqual(after.id, before.id);
});
t("repeating keys use the original start, including moved overrides", () => {
  const master = ev(["UID:repeat", "DTSTART:20270104T100000Z", "RRULE:FREQ=DAILY;COUNT=2"]);
  const moved = ev(["UID:repeat", "RECURRENCE-ID:20270105T100000Z", "DTSTART:20270105T150000Z"]);
  const expand = events => occ(wrap(events), "2027-01-01T00:00Z", "2027-02-01T00:00Z");
  const original = expand(master), updated = expand([...master, ...moved]);
  assert.deepEqual(updated.map(m => [m.uid, m.recurring, m.key]), [
    ["repeat", true, "repeat@" + Z("2027-01-04T10:00Z")],
    ["repeat", true, "repeat@" + Z("2027-01-05T10:00Z")]
  ]);
  assert.equal(updated[1].key, original[1].key);
  assert.equal(updated[1].id, "cal:repeat@" + Z("2027-01-05T15:00Z"));
});
t("meeting choice takes precedence over series and default", () => {
  const meeting = { uid: "repeat", key: "repeat@123" };
  assert.equal(C.meetingEnabled(meeting, {}, false), false);
  assert.equal(C.meetingEnabled(meeting, {}, true), true);
  assert.equal(C.meetingEnabled(meeting, { series: { repeat: true } }, false), true);
  assert.equal(C.meetingEnabled(meeting, { series: { repeat: false } }, true), false);
  assert.equal(C.meetingEnabled(meeting, { series: { repeat: true }, one: { "repeat@123": { on: false } } }, true), false);
  assert.equal(C.meetingEnabled(meeting, { series: { repeat: false }, one: { "repeat@123": { on: true } } }, false), true);
  assert.equal(C.meetingEnabled({ uid: "constructor", key: "__proto__" }, { series: {}, one: {} }, false), false);
});
t("sourceEntries reads labels and keeps URL fragments", () => {
  const entries = C.sourceEntries("# comment\r\n  https://example.org/#frag\t#  Work # 1  \r\n~/personal.ics\n");
  assert.deepEqual(entries, [
    { src: "https://example.org/#frag", label: "Work # 1" },
    { src: "~/personal.ics", label: "" }
  ]);
  assert.deepEqual(C.sourceEntries(undefined), []);
});
t("alarmsFrom schedules enabled meetings and skips disabled ones", () => {
  const now = Z("2027-01-04T09:00Z"), start = now + 3600000;
  const meetings = [{ id: "off", start, enabled: false }, { id: "on", start, enabled: true }];
  assert.deepEqual(C.alarmsFrom(meetings, 300000, [], now, 900000).map(a => a.id), ["on"]);
});
t("only https and file links pass; plain http is refused", () => {
  const N = v => C.normalizeSources(v, "/home/u");
  assert.deepEqual(N("http://x.com/a.ics"), []);
  assert.deepEqual(N("HTTP://x.com/a.ics https://x.com/b.ics"), ["https://x.com/b.ics"]);
  assert.deepEqual(N("file:///tmp/a.ics"), ["file:///tmp/a.ics"]);
});
t("curlConfig puts the link in a quoted config line", () => {
  assert.equal(C.curlConfig("https://a.example/x.ics?k=1&t=2"), 'url = "https://a.example/x.ics?k=1&t=2"\n');
  assert.equal(C.curlConfig('https://a/"q"\\b'), 'url = "https://a/\\"q\\"\\\\b"\n');
  assert.equal(C.curlConfig("https://a/x\nurl = \"https://evil\""), "");
  assert.equal(C.curlConfig(""), ""); assert.equal(C.curlConfig(null), "");
});
t("occurrences stops at a total work budget for one calendar", () => {
  let ics = "BEGIN:VCALENDAR\r\n";
  for (let i = 0; i < 400; i++)
    ics += "BEGIN:VEVENT\r\nUID:e" + i + "\r\nSUMMARY:E" + i + "\r\nDTSTART:20000101T090000Z\r\nRRULE:FREQ=DAILY\r\nEND:VEVENT\r\n";
  ics += "END:VCALENDAR\r\n";
  const cal = C.parse(ics);
  const from = Date.parse("2027-01-01T00:00:00Z"), to = from + 2 * 86400000;
  const t0 = Date.now();
  const small = C.occurrences(cal, from, to, 5000);
  assert.ok(Date.now() - t0 < 2000);
  assert.ok(small.truncated === true);
  assert.ok(small.length < 400 * 3);
  const full = C.occurrences(C.parse(ics.replace(/20000101/g, "20261230")), from, to);
  assert.equal(full.truncated, false);
  assert.equal(full.length, 400 * 2);
});
t("the worker loads CalendarLogic.js with Qt.include, not .import", () => {
  // A WorkerScript with .import crashed the shell (Qt 6.12), so keep Qt.include.
  const w = fs.readFileSync(require("path").join(__dirname, "CalendarWorker.js"), "utf8");
  assert.ok(!/^\s*\.import/m.test(w));
  assert.ok(/Qt\.include\("CalendarLogic\.js"\)/.test(w));
  for (const f of ["parse", "occurrences"]) {
    assert.ok(new RegExp("\\b" + f + "\\(").test(w));
    assert.equal(typeof C[f], "function");
  }
});
console.log(n, "tests passed");
