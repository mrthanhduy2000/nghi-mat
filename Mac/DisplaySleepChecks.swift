import AppKit

// Replay the sensor sequence, not an assumed lid closure. 4.1.0 never
// received a closed sample or system sleep in this case.
@MainActor
func displaySleepChecks(_ parent: Files, check: (Bool, String) -> Void) {
  func fresh() -> Files {
    let db = Files(parent.path(UUID().uuidString))
    try! FileManager.default.createDirectory(at: db.root, withIntermediateDirectories: true)
    db.write("rhythm.json", Rhythm(minutes: 60))
    db.write("next-mode.txt", "manual")
    db.write("wake-hint.txt", "off")
    return db
  }
  let noon = Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 + 43200) * 1000
  for path in ["workspace", "away-first", "hardware"] {
    let db = fresh()
    let m = Model(db)
    m.silent = true
    let c = Controller(m)
    func sample(_ time: Double, away: Bool = false, off: Bool = false, active: Bool = true) {
      c.dark = off && path != "hardware"
      c.acceptSample(
        time, lid: false, lit: active, asleep: off && path == "hardware",
        accessible: !away, builtin: false, userActive: !away)
    }
    sample(1)
    m.step(m.last + 600, wall: noon)
    m.step(m.last + 20, wall: noon + 20000)
    m.step(m.last + 600, wall: noon + 620000)
    m.snooze()
    m.step(m.last + 121, wall: noon + 741000)
    m.pause()
    let rows = db.string("history.json")
    let counts = db.string("break-counts.json")
    check(
      m.delayed && m.label == " 4/6 · Ⅱ Hoãn 02:59" && m.currentTotal.1 == 1,
      "\(path) tái hiện đúng 4/6 · Ⅱ Hoãn 02:59")
    sample(2, active: false)
    sample(3, away: true)
    check(m.label == " 4/6 · Ⅱ Hoãn 02:59", "Đổi màn hình và mất tín hiệu phiên không xóa tiến độ")
    sample(4)
    sample(4.5)
    if path == "away-first" { sample(5, away: true) }
    sample(5.5, away: path == "away-first", off: true)
    sample(6, away: true, off: true)
    check(
      !m.online && m.paused && m.normal && m.pendingMinutes == nil
        && m.events.filter({ $0.event == "cycle-reset" }).count == 1,
      "\(path) nhận màn hình tắt đúng một lần, xóa lượt hoãn")
    sample(7, away: true)
    sample(7.1)
    sample(7.5)
    m.step(8)
    let loaded = Model(db)
    check(
      m.online && m.label == " 1/6 · Ⅱ 10:00" && m.left == 1200 && loaded.label == m.label
        && !loaded.automatic && loaded.rhythm.minutes == 0,
      "\(path) mở lại và khởi động lại đều là 1/6 · Ⅱ 10:00")
    check(
      rows == db.string("history.json") && counts == db.string("break-counts.json"),
      "\(path) không thay đổi lịch sử làm và nghỉ")
    m.pause()
    m.step(m.last + 1)
    check(m.label == " 1/6 · 09:59" && m.left == 1199, "\(path) tiếp tục từ đầu nửa phiên thứ nhất")
  }

  let db = fresh()
  let timed = Model(db)
  timed.silent = true
  timed.availability(true)
  timed.step(timed.last + 80)
  timed.pauseFor(15)
  let deadline = timed.pauseUntil!
  timed.availability(false, displayAsleep: true)
  timed.step(timed.last + 900, wall: deadline)
  check(
    !timed.online && timed.paused && Model(db).pauseUntil == deadline && timed.left == 1200,
    "Giữ hẹn giờ khi tắt màn hình và không đếm khi màn hình tắt")
  timed.availability(true)
  timed.step(timed.last + 1, wall: deadline + 1)
  check(
    !timed.paused && timed.left == 1200 && timed.cycle?.ratio == "1/6",
    "Mở sau giờ hẹn bắt đầu đúng 1/6")
  timed.rhythm.minutes = 40
  timed.step(timed.last + 20)
  timed.availability(false, displayAsleep: true, now: 100)
  timed.availability(true, now: 103)
  check(
    timed.left == 1180 && timed.cycle?.ratio == "3/6",
    "Đang làm việc và chỉ tắt màn hình ngắn vẫn giữ số phiên")
  timed.pause()
  timed.restartCycle()
  check(Model(db).label == " 1/6 · Ⅱ 10:00", "Lệnh về phiên 1 giữ trạng thái dừng")

  for awayFirst in [true, false] {
    for enabled in [true, false] {
      let model = Model(fresh())
      model.silent = true
      model.prefs.resetOnDarkLock = enabled
      let controller = Controller(model)
      func send(_ t: Double, off: Bool = false, away: Bool = false) {
        controller.acceptSample(t, lid: false, lit: !off, asleep: off, accessible: !away,
                                builtin: true, userActive: !away)
      }
      send(1)
      model.step(model.last + 80, wall: noon)
      send(2, off: !awayFirst, away: awayFirst)
      check(model.cycle?.number == 4 && model.cueTime == "08:40", "Một tín hiệu đơn lẻ khi làm giữ tiến độ")
      send(2.2, off: true, away: true)
      send(2.5, off: true, away: true)
      send(3)
      send(3.5)
      check(model.online && model.cycle?.number == (enabled ? 1 : 4)
        && model.cueTime == (enabled ? "10:00" : "08:40")
        && model.events.filter({ $0.event == "cycle-reset" }).count == (enabled ? 1 : 0)
        && model.currentTotal.0 == 80_000,
        "Gập nhanh khi làm · vắng trước \(awayFirst) · đặt lại \(enabled)")
    }
  }
  for missed in [true, false] {
    let old = fresh()
    old.write("rhythm.json", Rhythm(minutes: 80))
    old.write("pause.txt", "1200000")
    let date = Date(timeIntervalSinceNow: -60)
    try! FileManager.default.setAttributes(
      [.modificationDate: date], ofItemAtPath: old.path("pause.txt").path)
    let iso = ISO8601DateFormatter()
    old.write(
      "detection-log.json",
      [
        Event(
          at: iso.string(from: date.addingTimeInterval(-30)), event: "start",
          detail: "4.1.0 · 20/30"),
        Event(
          at: iso.string(from: date.addingTimeInterval(missed ? 2 : -2)),
          event: NSWorkspace.screensDidSleepNotification.rawValue, detail: ""),
      ])
    let repaired = Model(old)
    let expected = missed ? "1/6" : "5/6"
    check(
      repaired.paused && repaired.cycle?.ratio == expected && Model(old).cycle?.ratio == expected,
      "Nâng cấp 4.1.0 chỉ sửa lượt tắt màn hình sau thời điểm tạm dừng · \(expected)")
  }
}
