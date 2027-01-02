// Reads one calendar on a worker thread, so a large calendar does not stop
// the shell. Service.qml sends { token, text, from, to } and gets
// { token, ok, meetings, truncated } back.
//
// A worker cannot use .import, so Qt.include loads the functions of
// CalendarLogic.js (parse, occurrences) into this file.
Qt.include("CalendarLogic.js")

WorkerScript.onMessage = function(msg) {
  var reply = { token: msg.token, ok: false, meetings: [], truncated: false }
  try {
    if (typeof msg.text === "string" && msg.text.indexOf("BEGIN:VCALENDAR") !== -1) {
      var found = occurrences(parse(msg.text), msg.from, msg.to)
      reply.truncated = found.truncated === true
      reply.meetings = found.slice()
      reply.ok = true
    }
  } catch (e) {
    reply.ok = false
  }
  WorkerScript.sendMessage(reply)
}
