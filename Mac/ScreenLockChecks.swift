import AppKit

@MainActor
func screenLockChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let noon = Int(workCalendar.startOfDay(for: Date()).timeIntervalSince1970 + 43200) * 1000
  func fresh(_ minutes: Int = 60) -> Files {
    let db = Files(parent.path(UUID().uuidString))
    try! FileManager.default.createDirectory(at: db.root, withIntermediateDirectories: true)
    db.write("rhythm.json", Rhythm(minutes: minutes))
    db.write("next-mode.txt", "auto")
    return db
  }
  func sample(_ c: Controller, _ time: Double, lit: Bool = true, on: Bool = true, key: Bool? = nil) {
    c.acceptSample(time, lid: false, lit: lit, asleep: !lit, accessible: on,
                   builtin: true, userActive: true, lockReading: key)
  }
  func advance(_ m: Model, _ delta: Int, _ seconds: Int) {
    m.step(m.last + Double(delta), wall: noon + seconds * 1000)
  }
  func open(_ db: Files) -> Controller {
    let m = Model(db)
    m.silent = true
    let c = Controller(m)
    sample(c, 1)
    if m.phase == .welcome { advance(m, 5, 0) }
    return c
  }
  func earn(_ m: Model) {
    advance(m, 600, 600)
    advance(m, 20, 620)
    advance(m, 600, 1220)
  }
  // Replay the two lock sources independently. A dark display or transient
  // console loss can arrive before com.apple.screenIsLocked on a real Mac.
  for path in ["notification", "dictionary", "display-first", "lock-first", "minimized"] {
    let db = fresh()
    let c = open(db)
    let m = c.m
    earn(m)
    advance(m, 10, 1230)
    advance(m, 7, 1237)
    check(m.guidedShort && m.left == 23 && m.cycleTitle == "Sau phiên 4/6"
          && m.title == "Chớp mắt nhẹ nhàng", "\(path) · Bước 1 của lượt nghỉ sau 4/6")
    let rows = m.rows.count, total = m.currentTotal, sounds = m.sounds
    let breaks = m.breaks.days
    if path == "minimized" { m.hidden = true; m.showTime = true }
    if path == "display-first" { sample(c, 2, lit: false, on: false) }
    c.locked = path != "dictionary"
    c.lockTime = 3
    sample(c, 3, lit: path != "display-first", key: path == "dictionary" ? true : false)
    check(!m.online && m.normal && m.pendingMinutes == nil && m.cycle?.ratio == "1/6"
      && m.cueTime == "10:00" && !m.hidden && !m.showTime && m.lastReset?.1 == "Khóa màn hình",
      "\(path) · Khóa hủy lời nhắc và đặt 1/6 ngay cả khi màn hình sáng")
    sample(c, 4, lit: path != "lock-first", key: true)
    advance(m, 900, 2137)
    check(m.left == 1200 && m.currentTotal == total && m.rows.count == rows && m.sounds == sounds
      && m.breaks.days == breaks && m.actions.days[day()]?.interrupted == 1,
      "\(path) · Không tính giờ vắng, phát chuông hay cộng lượt nghỉ sai")
    c.locked = false
    sample(c, 5, key: false)
    check(!m.online, "\(path) · Chờ màn hình và phiên sẵn sàng")
    sample(c, 5.5, key: false)
    check(m.online && m.label == " 1/6 · 10:00" && m.currentTotal.1 == 1
      && m.events.filter { $0.event == "cycle-reset" }.count == 1,
      "\(path) · Mở khóa không hiện lại lượt nghỉ 4/6 hoặc đặt lại trùng")
    let copy = open(db).m
    check(copy.normal && copy.cycle?.number == 1 && copy.left == 1200 && copy.automatic
      && copy.currentTotal == total && copy.breaks.days == breaks && copy.actions.days == m.actions.days,
      "\(path) · Khởi động lại giữ lịch sử và mốc 1/6")
  }

  for phase in ["work","midpoint","notice","snooze","paused","timed","preview","long","eyes","wait","lunch"] {
    let db = fresh(phase == "long" ? 100 : 60)
    if phase == "eyes" { db.write("durations.json", Schedule(far: 20, closed: 10, midpoint: 20)) }
    if phase == "wait" { db.write("next-mode.txt", "manual") }
    let c = open(db), m = c.m
    switch phase {
    case "work": advance(m, 120, 120)
    case "midpoint": advance(m, 600, 600)
    case "timed": m.pauseFor(15)
    case "preview": m.pause(); m.test(false)
    case "lunch": m.rest(.lunch)
    default:
      earn(m)
      if phase == "snooze" || phase == "paused" {
        m.snooze(); advance(m, 121, 1341)
        if phase == "paused" { m.pause() }
      } else if phase != "notice" {
        m.rest()
        if phase == "wait" { advance(m, 30, 1250) }
        if phase == "eyes" { advance(m, 20, 1240) }
      }
    }
    let pause = ["paused","timed","preview"].contains(phase)
    let deadline = m.pauseUntil, breaks = m.breaks.days, total = m.currentTotal.1
    sample(c, 2, key: true)
    sample(c, 2.1, lit: false, key: true)
    m.availability(false, hard: true)
    sample(c, 3, key: false)
    sample(c, 3.5, key: false)
    if !pause {
      check(m.online && m.phase == .welcome && m.left == 3 && m.cycle?.number == 1,
            "Khóa rồi ngủ · \(phase) · Chào một lần sau khi thức")
      advance(m, 3, 1344)
    }
    check(m.online && m.normal && m.cycle?.number == 1 && m.cueTime == "10:00"
        && m.paused == pause && m.pauseUntil == deadline && m.pendingMinutes == nil
        && m.automatic == (phase != "wait") && !db.exists("manual-wait.json")
        && m.currentTotal.1 == total && m.breaks.days == breaks
        && m.events.filter { $0.event == "cycle-reset" }.count == 1,
        "Khóa rồi tắt màn hình và ngủ · \(phase) · Về phiên đầu đúng một lần")
  }

  let db = fresh()
  let c = open(db)
  earn(c.m); c.m.rest()
  sample(c, 2, on: false)
  sample(c, 3); sample(c, 3.5)
  check(c.m.resting && c.m.cycle?.number == 4, "Mất tín hiệu phiên thoáng qua không phải khóa")
  c.m.pref(\.resetOnDarkLock).wrappedValue = false
  sample(c, 4, key: true); sample(c, 4.5, lit: false, key: true)
  sample(c, 5); sample(c, 5.5)
  check(c.m.resting && c.m.left == 30 && c.m.cycle?.number == 4 && !Model(db).prefs.resetOnDarkLock,
        "Tắt tùy chọn khóa giữ nguyên giờ nghỉ và lưu lựa chọn")
  c.m.pref(\.resetOnDarkLock).wrappedValue = true
  sample(c, 6, key: true)
  c.m.flush(true)
  let restarted = Controller(Model(db))
  restarted.m.silent = true
  sample(restarted, 7, key: true)
  sample(restarted, 8); sample(restarted, 8.5)
  check(restarted.m.events.filter { $0.event == "cycle-reset" }.count == 1
        && restarted.m.normal && restarted.m.cycle?.number == 1,
        "Khởi động lại khi vẫn đang khóa không ghi thêm lần đặt lại")
  sample(restarted, 9, key: true)
  check(restarted.m.events.filter { $0.event == "cycle-reset" }.count == 2,
        "Nhận được lần khóa độc lập tiếp theo")

  for legacy in [false, true] {
    let held = fresh(80)
    if legacy {
      held.write("upgrade-session.json", Transfer(at: millis() - 60000, remaining: 23000,
        phase: .rest, kind: .short, pendingMinutes: 80))
    } else {
      let m = open(held).m
      m.pendingMinutes = 80
      m.kind = .short
      m.set(.rest, 23)
      m.flush(true)
      var prior: SavedSession = held.read("session-v5.json")!
      prior.countdown.at -= 60000
      held.write("session-v5.json", prior)
    }
    let start = Controller(Model(held, screenLocked: true))
    sample(start, 1, key: true)
    check(!start.m.online && start.m.normal && start.m.cycle?.ratio == "1/6"
      && start.m.breaks.days.isEmpty && start.m.actions.days[day()]?.interrupted == 1,
      "Bật ứng dụng khi khóa không cộng lượt nghỉ đã quá giờ · dữ liệu cũ \(legacy)")
    let reopened = Controller(Model(held, screenLocked: true))
    sample(reopened, 2, key: true); sample(reopened, 3); sample(reopened, 3.5)
    check(reopened.m.events.filter { $0.event == "cycle-reset" }.count == 1
      && reopened.m.label == " 1/6 · 10:00" && reopened.m.actions.days[day()]?.interrupted == 1,
      "Mở lại trong cùng lần khóa không xử lý hai lần · dữ liệu cũ \(legacy)")
  }

  for scenario in ["rest", "pause", "work", "prior", "opt-out", "reset"] {
    let old = fresh(80)
    let stamp = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) - 5)
    try! FileManager.default.setAttributes([.modificationDate: stamp],
      ofItemAtPath: old.path("rhythm.json").path)
    let lock = stamp.addingTimeInterval(scenario == "prior" ? -5 : 5)
    let iso = ISO8601DateFormatter()
    var events = [Event(at: iso.string(from: lock), event: "com.apple.screenIsLocked", detail: "")]
    if scenario == "reset" {
      events.append(Event(at: iso.string(from: lock.addingTimeInterval(1)), event: "cycle-reset", detail: ""))
    }
    old.write("detection-log.json", events)
    if scenario == "opt-out" { old.write("comfort.json", #"{"resetOnDarkLock":false}"#) }
    let deadline = millis() + 60000
    if scenario == "pause" {
      old.write("pause.txt", "179000")
      old.write("pause-until.txt", String(deadline))
    } else {
      old.write("upgrade-session.json", Transfer(at: millis() - (scenario == "rest" ? 60000 : 0), remaining: 23000,
        phase: scenario == "rest" ? .rest : .work, kind: .short))
    }
    let model = open(old).m
    let repair = ["rest","pause","work"].contains(scenario)
    check(model.cycle?.number == (repair ? 1 : 5) && model.left == (repair ? 1200 : 23)
          && model.paused == (scenario == "pause") && model.breaks.days.isEmpty
          && model.pauseUntil == (scenario == "pause" ? deadline : nil)
          && model.automatic && open(old).m.cycle?.number == model.cycle?.number,
          "Nâng cấp phiên cũ · \(scenario) · Chỉ sửa khi lần khóa sau mốc vừa hoàn thành")
  }
}
