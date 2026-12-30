import Foundation

func blockChecks(_ parent: Files, check: (Bool, String) -> Void) {
  func fresh() -> Files {
    let f = Files(parent.path(UUID().uuidString))
    try! FileManager.default.createDirectory(at: f.root, withIntermediateDirectories: true)
    f.write("wake-hint.txt", "off")
    return f
  }
  func start(_ files: Files) -> Model {
    let m = Model(files)
    m.silent = true
    m.availability(true)
    return m
  }
  let legacy = fresh()
  legacy.write(
    "durations.json",
    #"{"work":20,"far":30,"medium":60,"mediumMin":5,"longer":120,"longMin":15,"notice":10,"closed":0}"#
  )
  legacy.write("next-mode.txt", "manual")
  legacy.write("rhythm.json", Rhythm(minutes: 40))
  legacy.write(
    "upgrade-session.json", Transfer(at: millis(), remaining: 222000, phase: .work, kind: .short))
  let migrated = start(legacy)
  check(
    migrated.settings == .recovery && !migrated.automatic && migrated.left == 222
      && !migrated.firstHalf && migrated.cycle?.ratio == "3/6",
    "Di chuyển 4.0 không phát bù nhắc giữa phiên")
  check(
    migrated.apply(.standard) && start(legacy).settings == .standard,
    "Chế độ Bình thường tồn tại sau khi mở lại")
  legacy.write(
    "durations.json",
    #"{"work":15,"far":40,"medium":45,"mediumMin":5,"longer":90,"longMin":15,"notice":10,"closed":0}"#
  )
  check(
    start(legacy).settings == Schedule(work: 15, far: 40, medium: 45, longer: 90),
    "Giữ lịch tùy chỉnh của bản cũ")
  check(
    Schedule.parse(Schedule.recovery.values.map(String.init), midpoint: 20) == .recovery
      && Schedule.parse(Schedule.dryEyes.values.map(String.init), midpoint: 10) == nil,
    "Kiểm tra tham số giữa phiên")
  let noon = Int(
    Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600).timeIntervalSince1970
      * 1000)
  for schedule in [Schedule.recovery, .standard, .dryEyes] {
    let db = fresh()
    let m = start(db)
    check(
      m.settings == .recovery && m.cueTime == "10:00",
      "Cài mới bắt đầu 10 phút đầu, có nhắc giữa phiên")
    if schedule != .recovery { check(m.apply(schedule), "Đổi chế độ \(schedule.profile)") }
    m.automatic = false
    var wall = noon
    var rest = 0
    func tick(_ delta: Double) {
      wall += Int((delta * 1000).rounded())
      m.step(m.last + delta, wall: wall)
    }
    for i in 1...6 {
      let ratio = "\(i)/6"
      let label = "\(schedule.profile) · \(ratio)"
      let expected = i == 6 ? 900 : i == 3 ? 300 : schedule == .dryEyes ? 45 : 30
      check(
        m.normal && m.cycle?.ratio == ratio && m.left == Double(schedule.work * 60),
        label + " bắt đầu đúng số phiên")
      tick(schedule.halfWork)
      if schedule.midpoint == 20 {
        check(
          m.phase == .midpoint && m.cycle?.ratio == ratio && m.left == 20 && !m.blinkDue
            && m.currentTotal.1 == i - 1, label + " dừng ở nửa phiên")
        tick(20)
        rest += 20
        check(
          m.normal && !m.firstHalf && m.cycle?.ratio == ratio && !m.blinkDue
            && m.left == schedule.halfWork, label + " tự tiếp tục cùng phiên")
      } else {
        check(
          m.normal && m.cycle?.ratio == ratio && m.left == schedule.halfWork,
          label + " không ngắt giữa phiên")
      }
      tick(schedule.halfWork)
      check(
        m.phase == .notice && m.cycle?.ratio == ratio
          && m.currentTotal.0 == i * schedule.work * 60_000 && m.currentTotal.1 == i,
        label + " không tính giờ nghỉ vào thời gian làm việc")
      tick(m.left)
      check(m.phase == .rest && m.left == Double(expected), label + " chỉ một lượt nghỉ cuối phiên")
      rest += expected
      tick(m.left)
      check(m.phase == .wait && m.cycle?.number == i % 6 + 1, label + " vẫn chờ Enter cuối phiên")
      m.startNext()
    }
    let summary = start(db)
    let counts = summary.breaks.counts(on: day())
    check(
      counts?.midpoint == (schedule.midpoint == 0 ? 0 : 6) && counts?.short == 4
        && counts?.medium == 1 && counts?.long == 1 && summary.currentTotal.1 == 6
        && summary.currentTotal.0 == schedule.longer * 60_000
        && rest == (schedule == .dryEyes ? 1500 : schedule == .recovery ? 1440 : 1320),
      "\(schedule.profile) đúng tổng giờ làm, tổng nghỉ và lịch sử sau mở lại")
  }
  for phase in ["work", "wait", "pause", "midpoint", "notice", "rest", "delay", "lock"] {
    let db = fresh()
    db.write("rhythm.json", Rhythm(minutes: 40))
    db.write(
      "history.json",
      [
        Row(start: noon - 2_400_000, end: noon - 1_200_000, reason: "Đủ phiên"),
        Row(start: noon - 1_200_000, end: noon, reason: "Đủ phiên"),
      ])
    let m = start(db)
    m.step(m.last + 30, wall: noon + 30000)
    m.automatic = false
    if phase == "wait" { m.set(.wait, 0) }
    if phase == "pause" { m.pauseFor(15) }
    if phase == "midpoint" { m.step(m.last + 570, wall: noon + 600000) }
    if ["notice", "rest", "delay"].contains(phase) {
      m.pendingMinutes = 60
      m.rhythm.minutes = 60
      m.kind = .medium
      m.set(.notice, 10)
      if phase == "rest" { m.rest() }
      if phase == "delay" { m.snooze() }
    }
    if phase == "lock" { m.availability(false) }
    let work = m.history(days: 1)[0].workMS
    m.availability(false, hard: true)
    m.availability(false, hard: true)
    m.availability(true)
    let reloaded = start(db)
    check(
      m.cycle?.ratio == "1/6" && m.left == 1200 && m.cueTime == "10:00"
        && reloaded.cycle?.ratio == "1/6" && m.pendingMinutes == nil && !m.delayed
        && m.paused == (phase == "pause") && reloaded.currentTotal.0 == work
        && reloaded.currentTotal.1 == 2 && reloaded.breaks.days.isEmpty,
      "Gập/mở từ \(phase) đặt lại 1/6, giữ lịch sử, không cộng nghỉ giả")
  }
  let db = fresh()
  var m = start(db)
  m.rhythm.minutes = 40
  db.write("rhythm.json", m.rhythm)
  m.step(m.last + 600.25, wall: noon + 600250)
  check(m.phase == .midpoint && m.currentTotal.0 == 600000, "Nhịp trễ không tính lố thời gian làm")
  m.availability(false, now: 17)
  m.availability(true, now: 21)
  check(
    m.phase == .midpoint && m.left == 20 && m.cycle?.ratio == "3/6",
    "Mất tín hiệu ngắn giữ đúng điểm nghỉ giữa phiên")
  m.flush(true)
  m = start(db)
  check(
    m.phase == .midpoint && m.left > 0 && m.left <= 20 && m.cycle?.ratio == "3/6",
    "Chuyển phiên khi nâng cấp giữa lượt nghỉ")
  m.resumeMidpoint(completed: false)
  m.resumeMidpoint(completed: true)
  check(
    m.normal && m.left == 600 && m.cueTime == "10:00" && m.breaks.days.isEmpty,
    "Bỏ qua giữa phiên không cộng lượt nghỉ")
  m.pauseFor(15)
  m = start(db)
  m.pause()
  m.step(m.last + 1)
  check(m.normal && m.left == 599 && m.cycle?.ratio == "3/6", "Tiếp tục nửa sau không nhắc trùng")
  db.write(
    "upgrade-session.json",
    Transfer(at: millis() - 5000, remaining: 200, phase: .midpoint, kind: .short))
  m = start(db)
  check(
    m.left == 600 && m.normal && m.breaks.counts(on: day())?.midpoint == 1 && m.currentTotal.1 == 0,
    "Qua hết nghỉ giữa phiên khi cập nhật không hoàn thành nhầm phiên")
  db.write(
    "break-counts.json",
    "{\"since\":\"2021-01-01\",\"days\":{\"\(day())\":{\"short\":3,\"medium\":1,\"long\":1,\"lunch\":0}}}"
  )
  let old = start(db).breaks.counts(on: day())
  check(old?.total == 5 && old?.midpoint == 0, "Đọc số lượt nghỉ 4.0 chưa có mục nghỉ giữa phiên")
}
