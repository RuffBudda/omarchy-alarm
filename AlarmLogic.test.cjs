// Tests for AlarmLogic.js. Run: node AlarmLogic.test.cjs
const fs = require("fs"), assert = require("assert");
const src = fs.readFileSync(require("path").join(__dirname, "AlarmLogic.js"), "utf8").replace(/^\.pragma library\s*/, "");
const mod = { exports: {} };
new Function("module", src)(mod);
const L = mod.exports;
const at = (y,mo,d,h,mi) => new Date(y,mo-1,d,h,mi,0,0).getTime();
let n = 0; const t = (name, fn) => { fn(); n++; console.log("ok", name); };
// Wed 2026-12-30 23:50
const now = at(2026,12,30,23,50);
t("clock today", () => assert.equal(L.parseWhen("23:55 x", now).at, at(2026,12,30,23,55)));
t("clock midnight wrap", () => assert.equal(L.parseWhen("00:10", now).at, at(2026,12,31,0,10)));
t("clock past -> tomorrow", () => assert.equal(L.parseWhen("23:50", now).at, at(2026,12,31,23,50)));
t("12am", () => assert.equal(L.parseWhen("12:15am", now).hour, 0));
t("12pm", () => assert.equal(L.parseWhen("12:15 pm", now).hour, 12));
t("2:30pm", () => { const r = L.parseWhen("2:30pm call mum", now); assert.equal(r.hour, 14); assert.equal(r.rest, "call mum"); });
t("7am", () => assert.equal(L.parseWhen("7am", now).hour, 7));
t("7 a.m.", () => assert.equal(L.parseWhen("7 a.m. x", now).hour, 7));
t("20m", () => { const r = L.parseWhen("20m tea", now); assert.equal(r.delay, 20); assert.equal(r.at, now+20*60000); assert.equal(r.rest,"tea"); });
t("20min", () => assert.equal(L.parseWhen("20min", now).delay, 20));
t("1h", () => assert.equal(L.parseWhen("1h", now).delay, 60));
t("1h30", () => assert.equal(L.parseWhen("1h30", now).delay, 90));
t("1h30m", () => assert.equal(L.parseWhen("1h30m go", now).delay, 90));
t("leading space", () => assert.equal(L.parseWhen("  20m", now).delay, 20));
t("garbage null", () => { for (const s of ["", null, undefined, "hello", "25:00", "12:60", "13pm", "0am", "1h75", "0m", "20", "20mx", "99999m", "14:30x"]) assert.equal(L.parseWhen(s, now), null, String(s)); });
t("note only text", () => assert.equal(L.parseWhen("buy milk at 5", now), null));
// Repeats. 2026-12-31 is Thursday (4). 2027-01-03 is Sunday (0).
t("weekday next", () => assert.equal(L.nextOccurrence(9,0,[1,2,3,4,5], at(2026,12,31,10,0)), at(2027,1,1,9,0)));
t("sun->mon wrap", () => assert.equal(L.nextOccurrence(9,0,[1], at(2027,1,3,10,0)), at(2027,1,4,9,0)));
t("today passed -> next week", () => assert.equal(L.nextOccurrence(9,0,[4], at(2026,12,31,10,0)), at(2027,1,7,9,0)));
t("today later", () => assert.equal(L.nextOccurrence(11,0,[4], at(2026,12,31,10,0)), at(2026,12,31,11,0)));
t("exact time is not next", () => assert.equal(L.nextOccurrence(10,0,[], at(2026,12,31,10,0)), at(2027,1,1,10,0)));
t("days clean", () => assert.deepEqual(L.sortedDays([5,1,1,9,-1,"3"]), [1,3,5]));
// takeDue
t("takeDue one-time", () => {
  const r = L.takeDue([{id:"a",at:now-1,note:"n",days:[]},{id:"b",at:now+1000,note:"",days:[]}], now);
  assert.equal(r.due.length,1); assert.equal(r.alarms.length,1); assert.equal(r.alarms[0].id,"b"); });
t("takeDue repeat stays", () => {
  const r = L.takeDue([{id:"a",at:at(2026,12,30,23,0),note:"n",days:[3,4]}], now);
  assert.equal(r.due.length,1); assert.equal(r.alarms[0].id,"a"); assert.equal(r.alarms[0].at, at(2026,12,31,23,0)); });
t("takeDue none", () => assert.equal(L.takeDue([{id:"a",at:now+5,note:"",days:[]}], now), null));
// parseState round trip
const G = 6*3600*1000;
t("round trip with ringing", () => {
  const alarms=[{id:"a",at:now+60000,note:"x",days:[1]}], ringing=[{id:"r",at:now-60000,note:"y",days:[]}];
  const s = L.parseState(L.serialize(alarms, ringing), now, G, 50, 300);
  assert.deepEqual(s.alarms, alarms); assert.deepEqual(s.ringing, ringing); });
t("old ringing dropped", () => assert.equal(L.parseState(L.serialize([],[{id:"r",at:now-G-1,note:""}]),now,G,50,300).ringing.length,0));
t("old one-time dropped, old repeat moved", () => {
  const s = L.parseState(L.serialize([{id:"a",at:now-G-1,note:""},{id:"b",at:at(2026,12,20,8,0),note:"",days:[4]}],[]), now, G, 50, 300);
  assert.equal(s.alarms.length,1); assert.equal(s.alarms[0].at, at(2026,12,31,8,0)); });
t("legacy single alarm", () => assert.equal(L.parseState(JSON.stringify({at:now+5,note:"z"}),now,G,50,300).alarms[0].note,"z"));
t("bad json throws", () => assert.throws(() => L.parseState("{", now, G, 50, 300)));
t("null json ok", () => assert.equal(L.parseState("null", now, G, 50, 300).alarms.length, 0));
t("garbage entries", () => assert.equal(L.parseState(JSON.stringify({alarms:[null,{at:"x"},{at:-5},5]}),now,G,50,300).alarms.length,0));
t("calendar flag survives parseState, others do not get it", () => {
  const now = Date.now();
  const raw = JSON.stringify({ alarms: [{ id: "x", at: now + 60000, calendar: "yes" }], ringing: [{ id: "cal:u@1", at: now - 1000, note: "M", calendar: true }] });
  const st = L.parseState(raw, now, 6 * 3600000, 50, 300);
  assert.equal(st.ringing[0].calendar, true); assert.equal("calendar" in st.alarms[0], false); });
t("sortedDays accepts a list that is not an Array (QML sequence)", () => {
  const seq = { length: 3, 0: 5, 1: 1, 2: 5 };
  assert.deepEqual(L.sortedDays(seq), [1, 5]);
  assert.deepEqual(L.sortedDays("12"), []); assert.deepEqual(L.sortedDays(null), []); assert.deepEqual(L.sortedDays({}), []); });
console.log(n, "tests passed");
t("fired round trip + prune", () => {
  const s = L.parseState(L.serialize([], [], [{id:"cal:x@1",at:now-1000},{id:"cal:old",at:now-3*86400000},{bad:1}]), now, G, 50, 300);
  assert.deepEqual(s.fired, [{id:"cal:x@1",at:now-1000}]); });
t("no fired key when empty", () => assert.ok(!L.serialize([],[],[]).includes("calendarFired")));
console.log(n, "tests passed (with fired)");

t("calendar choices round trip, validate types, and prune expired instances", () => {
  const twoDays = 2 * 86400000;
  const choices = {
    series: { "series-on": true, "series-off": false, bad: "false", "": true },
    one: {
      recent: { on: true, start: now + 1 },
      boundary: { on: false, start: now - twoDays },
      expired: { on: false, start: now - twoDays - 1 },
      badOn: { on: 1, start: now },
      badStart: { on: true, start: String(now) },
      missing: { on: true },
      array: []
    }
  };
  const expected = {
    series: { "series-on": true, "series-off": false },
    one: { recent: choices.one.recent, boundary: choices.one.boundary }
  };
  const parse = raw => L.parseState(raw, now, G, 50, 300).calendarChoices;
  assert.deepEqual(parse(JSON.stringify({ calendarChoices: choices })), expected);
  const serialized = L.serialize([], [], [], choices, now);
  assert.deepEqual(JSON.parse(serialized).calendarChoices, expected);
  assert.deepEqual(parse(serialized), expected);
  assert.deepEqual(parse("{}"), { series: {}, one: {} });
  assert.deepEqual(parse('{"calendarChoices":{"series":[true],"one":null}}'), { series: {}, one: {} });
});
t("calendar choices keep the newest 300 series and 500 instances", () => {
  const series = Object.fromEntries(Array.from({ length: 310 }, (_, i) => ["s" + i, true]));
  const one = Object.fromEntries(Array.from({ length: 510 }, (_, i) => ["i" + i, { on: false, start: now }]));
  const choices = L.parseState(JSON.stringify({ calendarChoices: { series, one } }), now, G, 50, 300).calendarChoices;
  assert.deepEqual(Object.keys(choices.series), Object.keys(series).slice(-300));
  assert.deepEqual(Object.keys(choices.one), Object.keys(one).slice(-500));
});
t("calendar choices support UIDs that match Object property names", () => {
  const raw = '{"calendarChoices":{"series":{"__proto__":false,"constructor":true}}}';
  const choices = L.parseState(raw, now, G, 50, 300).calendarChoices;
  assert.deepEqual(JSON.parse(L.serialize([], [], [], choices, now)).calendarChoices.series,
    JSON.parse('{"__proto__":false,"constructor":true}'));
});
console.log(n, "tests passed (with calendar choices)");
