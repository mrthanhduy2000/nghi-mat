import SwiftUI

func checks(_ db: Files) {
  var count = 0
  func check(_ ok: Bool, _ label: String) {
    guard ok else {
      print("FAIL " + label)
      exit(1)
    }
    count += 1
    print("PASS " + label)
  }
  let s = Schedule.standard
  db.write("durations.json", s)
  check(Schedule.parse(s.values.map(String.init)) == s, "Lịch bình thường")
  for i in 0..<8 {
    var fields = s.values.map(String.init)
    fields[i] = String(Schedule.bounds[i].upperBound + 1)
    check(Schedule.parse(fields) == nil, Schedule.names[i])
  }
  for (i, val) in [
    (0, "+2"), (1, "1.5"), (2, "61"), (4, "60"), (3, "15"), (7, "30"), (0, "0001"), (6, ""),
  ] {
    var fields = s.values.map(String.init)
    fields[i] = val
    check(Schedule.parse(fields) == nil, "Từ chối ô \(i+1) = \(val)")
  }
  check(
    Schedule.load(["work": 20, "far": 20, "closed": 20]).values == [20, 40, 60, 5, 120, 15, 3, 20],
    "Lịch Mac cũ")
  check(
    Schedule.load(["work": 113, "far": 300, "closed": 300]).values == [
      113, 600, 226, 11, 339, 15, 3, 300,
    ], "Lịch cũ tùy chỉnh")
  let m = Model(db)
  m.silent = true
  m.availability(true)
  m.beginFreshWork()
  func advance(_ seconds: Double) { m.step(m.last + seconds) }
  for (i, seconds) in [30, 30, 300, 30, 30, 900, 30].enumerated() {
    advance(1200)
    check(m.phase == .notice && m.left == 10 && m.rhythm.minutes == (i + 1) * 20, "Mốc \((i+1)*20)")
    if i == 2 || i == 5 {
      m.snooze()
      advance(300)
      check(m.phase == .notice && m.rhythm.minutes == (i + 1) * 20, "Hoãn giữ mốc")
    }
    advance(10)
    check(m.phase == .rest && m.left == Double(seconds), "Nghỉ \(seconds) giây")
    m.hidden = true
    advance(Double(seconds))
    check(m.sounds == i + 1 && m.normal, "Một chuông khi thu gọn")
  }
  check(
    m.rows.filter { $0.complete }.count == 7 && m.rows.count == 9,
    "Bảy phiên đủ, hai đoạn hoãn chỉ tính thời gian")
  advance(17)
  m.rest(.lunch)
  check(
    m.left == 1500 && m.rhythm.minutes == 140 && !m.rows.last!.complete, "Nghỉ trưa và chốt đoạn")
  m.beginFreshWork()
  m.rest()
  check(m.left == 30 && m.rhythm.minutes == 140, "Nghỉ ngay")
  m.beginFreshWork()
  advance(62)
  m.pause()
  advance(99)
  check(m.left == 1138 && Model(db).left == 1138, "Tạm dừng và mở lại")
  m.test(true)
  for _ in 0..<2 {
    advance(5)
    advance(3)
    advance(3)
  }
  check(m.paused && m.left == 1138 && m.rhythm.minutes == 140, "Thử hai vòng khi dừng")
  m.availability(false, hard: true)
  check(m.paused && m.left == 1200, "Ngủ khi dừng")
  m.availability(true)
  m.pause()
  m.toggleAuto()
  check(m.apply(Schedule(far: 20, closed: 10)) && m.rhythm.minutes == 0, "Đổi lịch")
  let before = m.sounds
  m.rest()
  advance(20)
  check(m.phase == .eyes && m.sounds == before, "Không phát giữa hai pha")
  advance(10)
  m.availability(false)
  m.availability(true)
  check(
    m.phase == .wait && m.sounds == before + 1 && Model(db).phase == .wait,
    "Chờ thủ công sau mất tín hiệu và mở lại")
  m.availability(false, hard: true)
  check(m.phase != .wait, "Ngủ xóa chờ cũ")
  m.rhythm = Rhythm(date: "2000-01-01", minutes: 60)
  advance(1)
  check(m.rhythm.minutes == 0, "Đổi ngày")
  let midnight = Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 * 1000)
  let split = totals([Row(start: midnight - 8000, end: midnight + 5000, reason: "Đủ phiên")])
  check(
    split.count == 2 && split[day()]?.0 == 5000 && split[day()]?.1 == 1,
    "Chia thời gian qua nửa đêm")
  m.export(true)
  let data = try! Data(contentsOf: db.path("Tong-ket-nghi-mat-theo-ngay.csv"))
  check(data.starts(with: [239, 187, 191]) && data.suffix(2) == Data([13, 10]), "CSV BOM CRLF")
  let custom = Schedule(work: 15, medium: 45, longer: 60)
  check(
    custom.due(60) == .long && custom.due(90) == .medium && custom.due(180) == .long,
    "Mốc dài không xóa tiến độ")
  m.availability(true)
  m.beginFreshWork()
  m.prefs.sound = false
  let n = m.sounds
  m.rest()
  advance(20)
  advance(10)
  check(m.sounds == n, "Tắt chuông")
  m.beginFreshWork()
  advance(1200)
  m.snooze()
  advance(120)
  m.pause()
  let pausedDelay = Model(db)
  check(pausedDelay.delayed && pausedDelay.left == 180 && pausedDelay.paused,
        "Khôi phục hoãn đang dừng, không chuyển thành phiên làm việc")
  let t = Transfer(at: 100000, remaining: 1000, phase: .rest, kind: .short)
  check(t.restore(m.settings, now: 102000)?.1 == 9, "Cập nhật qua pha nhắm mắt")
  check(
    t.restore(s, now: 99999) == nil && t.restore(s, now: 86_500_000) == nil,
    "Từ chối phiên tương lai hoặc hết hạn")
  m.beginFreshWork()
  m.availability(true)
  advance(42)
  m.flush(true)
  check(Model(db).left == 1158 && !db.exists("upgrade-session.json"), "Chuyển phiên đúng một lần")
  db.write("active-checkpoint.json", m.rows[0])
  check(Model(db).rows.count == m.rows.count, "Không ghi trùng checkpoint")
  let bad = Model(Files(db.path("missing")))
  check(!bad.apply(Schedule(work: 10)) && bad.settings == .recovery, "Ghi lỗi giữ nguyên lịch")
  db.write("durations.json", "{")
  check(db.schedule() == .recovery && !db.problem.isEmpty, "Giữ dữ liệu hỏng")
  var g = Gate()
  g.sample(true, at: 0, builtin: false)
  g.sample(false, at: 1, builtin: true)
  check(g.closed == true, "Chờ xác minh mở")
  g.sample(nil, at: 1.21, builtin: true)
  check(g.closed == false, "Một mẫu mở ổn định")
  g.sample(true, at: 2, builtin: false)
  g.sample(false, at: 3, builtin: true)
  g.sample(true, at: 3.1, builtin: false)
  g.sample(nil, at: 4, builtin: false)
  check(g.closed == true, "Gập ngay hủy mở")
  g.woke = 5
  g.sample(nil, at: 18, builtin: false)
  check(g.closed == true, "Màn ngoài không chứng minh mở")
  g.sample(nil, at: 18, builtin: true)
  check(g.closed == nil, "Dự phòng sau 12 giây")
  var wg = WakeGuard()
  func canRun(
    _ t: Double, _ lid: Bool? = false, lit: Bool = true, unlocked: Bool = true,
    builtin: Bool = true, user: Bool? = true
  ) -> Bool {
    wg.evaluate(at: t, lid: lid, screen: lit, session: unlocked, builtin: builtin, userActive: user)
  }
  check(canRun(0), "Phiên ban đầu sẵn sàng")
  wg.sleep()
  check(!canRun(1), "Bỏ qua tín hiệu mở trong khi ngủ")
  check(wg.wake(2, offset: 100), "Nhận tín hiệu thức")
  check(!canRun(2.5, nil) && !canRun(13.9, nil), "Loại mẫu mở cũ và chờ đủ 12 giây")
  check(!canRun(14, nil, builtin: false), "Không suy đoán mở từ màn hình ngoài")
  check(!canRun(14.2, nil) && canRun(14.5, nil), "Dự phòng bằng màn hình tích hợp ổn định")
  check(
    !canRun(15, true) && !canRun(15.1, false) && !canRun(15.2, true), "Gập lại khi đang xác minh")
  check(
    !canRun(16, false) && !canRun(16.3, nil) && canRun(16.6, nil),
    "Một tín hiệu mở, sau đó chờ màn hình ổn định")
  wg.sleep()
  wg.wake(20, offset: 150)
  check(!canRun(20.5, user: false) && !canRun(23, user: false), "Thức nền chưa được đếm")
  check(!canRun(24, lit: false) && !canRun(25, unlocked: false), "Màn hình tối hoặc phiên khóa")
  check(!canRun(26) && canRun(26.3), "Mở khóa xong mới bắt đầu")
  check(!wg.wake(26.5, offset: 150) && canRun(26.6), "Không lặp báo thức")
  wg.sleep()
  wg.wake(30, offset: 200)
  check(
    !canRun(31, true) && !canRun(44, nil) && !canRun(45, nil),
    "Không dùng dự phòng sau tín hiệu đóng mới")
  m.beginFreshWork()
  m.prefs.sound = true
  m.wake = true
  advance(300)
  let previousSessions = m.currentTotal.1
  let previousSounds = m.sounds
  m.availability(false, hard: true)
  advance(7200)
  check(
    !m.online && m.phase == .welcome && m.left == 3
      && m.rows.last.map { $0.end - $0.start } == 300000, "Hai giờ ngủ không cộng vào lịch sử")
  m.availability(true)
  advance(1)
  m.availability(true)
  check(m.left == 2, "Tín hiệu trùng không đặt lại báo 3 giây")
  advance(2)
  check(
    m.normal && m.left == 1200 && m.rhythm.minutes == 0 && m.currentTotal.1 == previousSessions,
    "Sau khi thức trở về 1/6 và giữ lịch sử ngày")
  m.rest()
  advance(19)
  m.availability(false, hard: true)
  advance(500)
  check(m.sounds == previousSounds && !m.resting, "Ngủ sát cuối lượt nghỉ không phát âm")
  m.wake = false
  m.availability(false, hard: true)
  m.availability(true)
  check(m.normal && m.left == 1200, "Tắt báo mở máy vẫn đếm đủ phiên")
  let rects = [
    CGRect(x: 0, y: 101, width: 1470, height: 822),
    CGRect(x: -1920, y: 40, width: 1920, height: 1040), CGRect(x: 0, y: 0, width: 800, height: 490),
  ]
  m.diagnose()
  check(db.string("Kiem-tra-nhan-dien.txt")?.contains("Vị trí thông báo · Giữa màn hình") == true,
        "Báo cáo nêu đúng vị trí mặc định")
  let legacyStyle = try! JSONDecoder().decode(Comfort.self, from: Data(#"{"label":false}"#.utf8))
  check(legacyStyle.reminderPlacement == .center && !legacyStyle.label, "Mặc định giữa màn hình, giữ tùy chọn cũ")
  let unknownStyle = try! JSONDecoder().decode(Comfort.self, from: Data(#"{"label":false,"reminderPlacement":"unknown"}"#.utf8))
  check(unknownStyle.reminderPlacement == .center && !unknownStyle.label, "Vị trí không hợp lệ không làm mất cài đặt")
  for placement in ReminderPlacement.allCases {
    var prefs = legacyStyle
    prefs.reminderPlacement = placement
    let copy = try! JSONDecoder().decode(Comfort.self, from: JSONEncoder().encode(prefs))
    check(copy.reminderPlacement == placement, "Lưu vị trí " + placement.label)
  }
  for r in rects {
    let safe = r.insetBy(dx: 16, dy: 16)
    for place in ReminderPlacement.allCases where place != .center {
      let f = Layout.midpoint(r, placement: place)
      check(safe.contains(f) && (place.left ? f.minX == safe.minX : f.maxX == safe.maxX)
        && (place.bottom ? f.minY == safe.minY : f.maxY == safe.maxY), "Thanh nhỏ · " + place.label)
    }
    let frames = [r.minX, r.midX, r.maxX].map {
      Layout.quick(r, anchor: CGRect(x: $0, y: r.maxY, width: 24, height: 33))
    }
    check(
      frames.allSatisfy { r.contains($0) && $0.maxY <= r.maxY - 8 },
      "Bảng nhanh nằm dưới menu và trong màn hình \(r.width)")
    check(r.contains(Layout.midpoint(r)), "Bảng nghỉ giữa phiên nằm trong vùng làm việc")
    for welcome in [true, false] {
      let f = Layout.alert(r, welcome: welcome)
      check(
        r.contains(f) && abs(f.midX - r.midX) < 1 && abs(f.midY - r.midY) < 1
          && f.width > r.width * 0.6,
        "Căn giữa \(welcome ? "báo mở máy" : "nhắc nghỉ") trên màn hình \(r.width)")
    }
  }
  check([6, 7, 8, 17, 18, 19].map { shade($0) } == [1, 0.5, 0, 0, 0.5, 1], "Pha màu theo giờ")
  check(
    shade(12, brightness: 10) > 0.5 && shade(12, brightness: 55) == 0
      && shade(12, brightness: 100) == 0, "Pha màu 10/55/100")
  for name in ["Mist", "Wood", "Bell", "Start"] {
    check((try? Chime(name).frames) ?? 0 > 30000, name + " WAV mono PCM 16 bit 44.1 kHz")
  }
  lowMemoryChecks(db, check: check)
  upgradeChecks(db, check: check)
  cycleChecks(db, check: check)
  presentationChecks(db, check: check)
  designChecks(db, check: check)
  blockChecks(db, check: check)
  MainActor.assumeIsolated {
    displaySleepChecks(db, check: check)
    screenLockChecks(db, check: check)
  }
  everydayChecks(db, check: check)
  loginChecks(db, check: check)
  sessionChecks(db, check: check)
  recoveryChecks(db, check: check)
  print("\(count) kiểm tra đạt. Không phát âm thanh. Mẫu nắp thực = \(String(describing:lid()))")
}
@MainActor func previews(_ db: Files, _ output: URL) throws {
  let m = Model(db)
  m.silent = true
  m.availability(true)
  m.beginFreshWork()
  m.sensor = "Nắp mở  ·  Màn hình sáng  ·  Phiên khả dụng"
  func render<V: View>(_ name: String, _ view: V, _ w: CGFloat = 1147, _ h: CGFloat = 690) throws {
    let host = NSHostingView(
      rootView: view.frame(width: w, height: h).background(Color(nsColor: .windowBackgroundColor)))
    host.frame = NSRect(x: 0, y: 0, width: w, height: h)
    let win = NSWindow(
      contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    win.contentView = host
    host.layoutSubtreeIfNeeded()
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(
      to: output.appendingPathComponent(name + ".png"))
  }
  func snapshot<V: View>(
    _ name: String, _ view: V, _ w: CGFloat = 1147, _ h: CGFloat = 690,
    scheme: ColorScheme = .dark
  ) throws {
    let renderer = ImageRenderer(
      content: view.frame(width: w, height: h).padding(26)
        .background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme))
    renderer.scale = 2
    guard let image = renderer.cgImage,
      let file = CGImageDestinationCreateWithURL(
        output.appendingPathComponent(name + ".png") as CFURL, "public.png" as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { throw CocoaError(.fileWriteUnknown) }
  }
  let week = m.history(days: 365)
  m.breaks.since = week[0].id
  m.actions.since = week[0].id
  for (index, date) in week.enumerated() {
    let minutes = [75, 124, 89, 0, 165, 58, 105, 22][index % 8] * (8 + (index / 30 * 7) % 9) / 12
    m.byDay[date.id] = (minutes * 60_000, minutes / 20)
    m.breaks.days[date.id] = BreakCounts(
      short: minutes / 20 - minutes / 60, medium: minutes / 60 - minutes / 120,
      long: minutes / 120, midway: minutes / 20)
    m.actions.days[date.id] = ActionCounts(
      snoozed: index % 5 == 0 ? 1 : 0, skipped: index % 9 == 0 ? 1 : 0,
      interrupted: index % 6 == 0 ? 1 : 0, completed: m.breaks.days[date.id]?.total)
  }
  m.step(m.last + 200)
  try snapshot("History", HistoryView(m: m), 632, 510)
  try snapshot("History-Year", HistoryView(m: m, count: 12), 632, 510)
  try snapshot("History-30", HistoryView(m: m, count: 30), 632, 510, scheme: .light)
  for i in tabs.indices {
    try snapshot(
      "Settings-\(i+1)", SettingsView(m: m, page: i) {}, Layout.settingsWidth,
      i == 2 ? 920 : i == 1 ? 970 : Layout.settingsHeight - 32, scheme: i == 1 || i == 4 ? .light : .dark)
  }
  try snapshot("Settings-Narrow", SettingsView(m:m, page:0) {}, 685,655,scheme:.light)
  m.rhythm.minutes = 40
  m.prefs.theme = 2
  m.automatic = false
  m.left = 1178
  m.byDay[day()] = (2_400_000, 2)
  m.segment = 22
  func quick(_ name: String) throws {
    try snapshot(name, QuickContainer(m: m), Layout.width, Layout.height)
  }
  try quick("Quick")
  m.left = 1132
  try quick("Dial")
  m.prefs.numbersOnly = true
  try quick("Digits")
  m.prefs.numbersOnly = false
  m.left = 1178
  m.prefs.theme = 3
  try quick("Quick-Solid")
  m.prefs.theme = 2
  m.prefs.compactPanel = true
  try snapshot("Compact", QuickContainer(m: m), Layout.compactWidth, Layout.compactHeight)
  m.prefs.compactPanel = false
  m.left = 600
  m.set(.midpoint, 20)
  // A bundled executable can only construct native text fields when it
  // can register with WindowServer. The standalone test binary can render
  // the same control offscreen without registering a bundle.
  if args.contains("--history-only") && Bundle.main.bundleURL.pathExtension == "app"
     && CGSessionCopyCurrentDictionary() == nil {
    print("Không có phiên đồ họa. Dùng bản thử độc lập để xuất Midpoint.png.")
  } else {
    let toast = MidpointView(m: m)
    guard let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(toast.bounds.width * 2),
      pixelsHigh: Int(toast.bounds.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { throw CocoaError(.fileWriteUnknown) }
    bitmap.size = toast.bounds.size
    toast.layoutSubtreeIfNeeded()
    toast.cacheDisplay(in: toast.bounds, to: bitmap)
    guard let image = bitmap.cgImage else { throw CocoaError(.fileWriteUnknown) }
    try snapshot("Midpoint", Image(decorative: image, scale: 2), toast.bounds.width, toast.bounds.height)
  }
  try snapshot("Midpoint-Large", RestView(m: m), 1000, 620)
  try quick("During-Midpoint")
  m.resumeMidpoint(completed: true)
  try quick("Second-Half")
  try snapshot("DryEyes", RhythmPreview(schedule: .dryEyes), 646, 224, scheme: .light)
  try snapshot("Standard", RhythmPreview(schedule: .standard), 646, 224)
  m.prefs.theme = 1
  m.automatic = true
  m.left = 916
  try quick("Day")
  m.pauseFor(30)
  try quick("Pause")
  m.pause()
  m.prefs.theme = 2
  m.set(.welcome, Model.welcomeDuration)
  try snapshot("Welcome", Welcome(m: m), 840, 420)
  m.prefs.reminderPlacement = .topRight
  try snapshot("Corner-Welcome", Welcome(m: m), 366, 112)
  m.prefs.reminderPlacement = .center
  m.kind = .medium
  m.pendingMinutes = 60
  m.set(.notice, 10)
  try snapshot("Notice", RestView(m: m), 960, 560)
  m.prefs.reminderPlacement = .bottomLeft
  try snapshot("Corner-Notice", RestView(m: m), 366, 112)
  m.prefs.reminderPlacement = .center
  try quick("Quick-Notice")
  m.pendingMinutes = 80
  m.kind = .short
  m.snooze()
  m.left = 179
  m.byDay[day()] = (4_921_000, 4)
  m.pause()
  try quick("Paused-Snooze")
  m.pause()
  m.delayed = false
  m.set(.notice, 10)
  m.pendingMinutes = 40
  m.kind = .short
  m.rest()
  try snapshot("Rest", RestView(m: m), 960, 560)
  m.prefs.reminderPlacement = .bottomRight
  try snapshot("Corner-Rest", RestView(m: m), 366, 112)
  m.prefs.reminderPlacement = .center
  m.pendingMinutes = 80
  m.rhythm.minutes = 80
  m.left = 23
  try snapshot("After-Four", RestView(m:m), 1080,648)
  try quick("Quick-Rest")
  m.showTime = true
  try snapshot("Rest-Clock", RestView(m:m), 740,440)
  m.showTime = false
  m.left = 18
  try snapshot("Distance", RestView(m: m), 960, 560)
  m.pendingMinutes = nil
  m.set(.wait, 0)
  m.automatic = false
  try quick("Wait")
  try snapshot("Ready", RestView(m: m), 960, 560)
  m.prefs.theme = 3
  m.settings = Schedule(work: 1, medium: 20, longer: 960)
  m.rhythm.minutes = 958
  m.work()
  try quick("LargeCycle")
  m.settings = Schedule()
  m.prefs.theme = 0
  m.beginFreshWork()
  try snapshot("Schedule", RhythmPreview(schedule: .recovery), 646, 224, scheme: .light)
  m.rhythm.minutes = 0
  if args.contains("--history-only") { return }
  try render("Quick", QuickContainer(m: m), Layout.width, Layout.height)
  m.pauseFor(30)
  try render("Quick-Pause", QuickContainer(m: m), Layout.width, Layout.height)
  m.pause()
  for i in tabs.indices {
    try render(
      "Settings-\(i+1)", SettingsView(m: m, page: i) {}, Layout.settingsWidth,
      i == 1 ? 970 : Layout.settingsHeight - 32)
  }
  m.set(.welcome, Model.welcomeDuration)
  try render("Welcome", Welcome(m: m), 956, 460)
  m.prefs.theme = 1
  m.set(.notice, 10)
  try render("Notice", RestView(m: m))
  for k in [Kind.short, .medium, .long, .lunch] {
    m.rest(k)
    try render("Rest-\(k.rawValue)", RestView(m: m))
  }
  m.prefs.theme = 2
  m.rest(.short)
  m.showTime = true
  try render("Night", RestView(m: m))
  m.settings.closed = 10
  m.set(.eyes, 10)
  try render("Eyes", RestView(m: m))
  m.prefs.theme = 3
  m.set(.wait, 0)
  try render("Wait", RestView(m: m))
  try render("Quick-Wait", QuickContainer(m: m), Layout.width, Layout.height)
}

// Exercise the real NSPanel implementations using isolated files, without
// sending input to other apps or changing the user's running countdown.
@MainActor func windowChecks(_ db: Files) {
  let m = Model(db)
  m.silent = true
  m.availability(true)
  m.beginFreshWork()
  let c = Controller(m)
  let p = QuickPanel(m)
  c.quick = p
  c.panel = c.reminder(RestView(m: m))
  let toast = c.midpointReminder()
  c.midpointPanel = toast
  toast.alphaValue = 0
  c.welcome = c.reminder(Welcome(m: m))
  c.welcome.ignoresMouseEvents = true
  c.settings = NSWindow()
  c.item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  c.item.button?.title = "◷"
  defer { NSStatusBar.system.removeStatusItem(c.item) }
  for w in [p, c.panel!, c.welcome!] as [NSPanel] { w.alphaValue = 0 }
  let screen =
    NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main!
  let r = screen.visibleFrame
  func verify(_ ok: Bool, _ label: String) {
    print((ok ? "PASS " : "FAIL ") + label)
    if !ok { exit(1) }
  }
  verify(!(p.contentView is NSHostingView<QuickContainer>) &&
         !(c.panel.contentView is NSHostingView<RestView>), "Không dựng giao diện ẩn khi khởi động")
  print("Vùng hiển thị", r)
  m.set(.midpoint, 20)
  c.render()
  verify(c.panel.isVisible && !toast.isVisible && abs(c.panel.frame.midX - r.midX) < 1
    && abs(c.panel.frame.midY - r.midY) < 1, "Giữa phiên mặc định mở cửa sổ lớn")
  m.pref(\.reminderPlacement).wrappedValue = .topRight
  c.render()
  verify(!c.panel.isVisible && m.left == 20, "Đổi vị trí không đếm lại lượt nghỉ")
  verify(toast.isVisible && toast.frame == Layout.midpoint(r) && !toast.canBecomeKey,
         "Nhắc giữa phiên đúng vị trí và không chiếm bàn phím")
  func button(_ title: String) -> NSButton {
    toast.contentView!.subviews.compactMap { $0 as? NSButton }.first { $0.title == title }!
  }
  func labels() -> [String] {
    toast.contentView!.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
  }
  m.step(m.last + 1)
  c.render()
  verify(labels().contains("Tự tiếp tục sau 19 giây") && labels().contains("1/6"),
         "Cập nhật số giây trên bảng nghỉ giữa phiên")
  let fold = button("Thu gọn")
  fold.performClick(nil)
  c.render()
  verify(m.hidden && m.left == 19 && !toast.isVisible && toast.contentView == nil && fold.target == nil,
         "Thu gọn giữ lại thời gian và tháo nút")
  m.hidden = false
  c.render()
  let skip = button("Bỏ qua")
  skip.performClick(nil)
  c.render()
  verify(m.normal && m.left == 600 && !toast.isVisible && skip.target == nil,
         "Bỏ qua tiếp tục nửa sau của phiên")
  m.set(.midpoint, 20)
  c.render()
  m.step(m.last + 20)
  c.render()
  verify(m.normal && m.left == 600 && !toast.isVisible && toast.contentView == nil,
         "Hết giờ tự tiếp tục và tháo bảng")
  m.set(.midpoint, 20)
  c.render()
  m.previousDayMidpoint = true
  c.render()
  verify(labels().contains("Sắp sang phiên mới") && !labels().contains("1/6"),
         "Đổi ngày trong khi nghỉ không hiện số phiên cũ")
  button("Bỏ qua").performClick(nil)
  c.render()
  verify(m.normal && m.left == 1200 && !toast.isVisible, "Qua ngày bắt đầu phiên đầy đủ")
  m.pref(\.reminderPlacement).wrappedValue = .center
  c.click()
  verify(
    p.isVisible && r.contains(p.frame) && abs(p.frame.maxY - (r.maxY - 8)) < 1,
    "Bảng nhanh dưới menu \(p.frame)")
  m.pref(\.compactPanel).wrappedValue = true
  verify(p.frame.size == Layout.quick(r, anchor:.zero, compact:true).size, "Đổi sang bảng thu gọn ngay khi đang mở")
  m.pref(\.compactPanel).wrappedValue = false
  verify(p.frame.size == Layout.quick(r, anchor:.zero).size, "Mở rộng về đúng kích thước")
  c.click()
  verify(!p.isVisible && p.local == nil && p.outside == nil, "Nhấn lại biểu tượng mắt đóng bảng")
  c.click()
  m.closeQuick()
  verify(!p.isVisible, "Đóng qua hàm của nút ×")
  verify(!(p.contentView is NSHostingView<QuickContainer>), "Tháo bảng nhanh khi đóng")
  c.click()
  let escape = NSEvent.keyEvent(
    with: .keyDown, location: .zero, modifierFlags: [], timestamp: uptime(),
    windowNumber: p.windowNumber, context: nil, characters: "\u{1b}",
    charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
  NSApp.sendEvent(escape)
  verify(!p.isVisible, "Phím Esc đóng bảng")
  c.click()
  m.set(.notice, 10)
  c.render()
  func centered(_ w: NSWindow) -> Bool {
    w.isVisible && r.contains(w.frame) && abs(w.frame.midX - r.midX) < 1
      && abs(w.frame.midY - r.midY) < 1
  }
  verify(!p.isVisible && centered(c.panel), "Báo trước ở giữa \(c.panel.frame)")
  m.rest()
  c.render()
  verify(centered(c.panel), "Nghỉ ngay ở giữa")
  for place in ReminderPlacement.allCases where place != .center {
    m.pref(\.reminderPlacement).wrappedValue = place
    c.render()
    verify(c.panel.isVisible && c.panel.frame == Layout.midpoint(r, placement: place)
      && !c.panel.canBecomeKey && !toast.isVisible, "Nghỉ cuối phiên · " + place.label)
  }
  m.pref(\.reminderPlacement).wrappedValue = .center
  c.render()
  m.hidden = true
  c.render()
  verify(!c.panel.isVisible, "Thu gọn cửa sổ")
  verify(!(c.panel.contentView is NSHostingView<RestView>), "Tháo giao diện nghỉ khi thu gọn")
  m.hidden = false
  c.render()
  verify(centered(c.panel), "Hiện lại đúng giữa")
  c.event(Notification(name: NSWorkspace.willSleepNotification))
  verify(!m.online && !c.panel.isVisible && !c.welcome.isVisible, "Khi ngủ đóng tất cả cửa sổ nhắc")
  c.event(Notification(name: NSWorkspace.didWakeNotification))
  verify(!m.online && !c.welcome.isVisible, "Tín hiệu thức không tự khởi động đếm ngay")
  m.availability(true)
  c.render()
  verify(
    centered(c.welcome) && c.welcome.ignoresMouseEvents, "Báo mở máy ở giữa \(c.welcome.frame)")
  m.step(m.last + 1)
  m.pref(\.reminderPlacement).wrappedValue = .bottomLeft
  c.render()
  verify(c.welcome.isVisible && !c.welcome.canBecomeKey && c.welcome.ignoresMouseEvents
    && c.welcome.frame == Layout.midpoint(r, placement: .bottomLeft) && m.left == 2,
    "Đổi vị trí giữa lời chào vẫn còn đúng hai giây và không giữ chuột")
  m.step(m.last + 2)
  c.render()
  verify(!c.welcome.isVisible && m.normal && m.left == 1200, "Ẩn sau 3 giây và đếm mới")
}

private func upgradeChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let db = Files(parent.path("upgrade-checks"))
  try! FileManager.default.createDirectory(at: db.root, withIntermediateDirectories: true)
  let start = millis()
  func model() -> Model {
    let value = Model(db)
    value.silent = true
    value.availability(true)
    return value
  }
  db.write("comfort.json", #"{"theme":2,"tone":1,"volume":40,"blink":false}"#)
  let oldPrefs = model().prefs
  check(
    oldPrefs.theme == 2 && oldPrefs.volume == 40 && oldPrefs.tone == 1
      && !oldPrefs.blink && oldPrefs.sound, "Tùy chọn cũ thiếu trường vẫn giữ giá trị riêng")
  db.write("upgrade-session.json", #"{"at":\#(start),"remaining":321000,"phase":3,"kind":0}"#)
  let migrated = model()
  check(
    migrated.normal && migrated.left == 321 && !db.exists("upgrade-session.json"),
    "Nhận số dư phiên từ JSON bản 3.1.1 không có trường hoãn")
  db.write("comfort.json", Comfort())
  let m = model()
  m.beginFreshWork()
  check(
    Schedule.error([]) != nil && Schedule.error(Array(repeating: "1", count: 9)) != nil,
    "Kiểm tra đúng số trường khi nhập lịch")
  check(m.history(days: 7).count == 7 && m.history(days: 30).count == 30, "Hai khoảng lịch sử")
  let lastWeek = m.history(days: 7)
  check(
    lastWeek.last?.id == day() && lastWeek.dropLast().allSatisfy { $0.breaks == nil }
      && lastWeek.last?.breaks?.total == 0, "Phân biệt ngày chưa đo với ngày chưa có lượt nghỉ")
  check(
    m.history(days: 30).map(\.id) == m.history(days: 30).map(\.id).sorted(),
    "Ngày sắp từ cũ đến mới")
  let noon = Int(lastWeek.last!.date.timeIntervalSince1970 * 1000) + 43_200_000
  m.step(m.last + 50, wall: noon)
  check(m.history(days: 7).last?.workMS == 50000, "Biểu đồ có phần đang đếm")
  m.snooze()
  check(m.left == 1150 && m.normal && m.rows.isEmpty, "Hoãn không cắt ngắn phiên làm việc")
  m.pauseFor(0, now: start)
  check(!m.paused && m.pauseUntil == nil, "Từ chối hẹn giờ ngoài danh sách")
  m.pauseFor(15, now: start)
  check(
    m.paused && m.pauseUntil == start + 900_000 && m.resumeTime != nil,
    "Dừng 15 phút, hiện giờ tiếp tục")
  check(m.history(days: 7).last?.workMS == 50000 && m.rows.count == 1, "Chốt đoạn không cộng trùng")
  let copy = model()
  check(
    copy.paused && copy.left == 1150 && copy.pauseUntil == m.pauseUntil,
    "Mở lại còn đúng hẹn giờ và số dư")
  m.step(m.last + 899, wall: start + 899_999)
  check(m.paused && m.left == 1150, "Không chạy sớm")
  m.step(m.last + 1, wall: start + 900_000)
  check(
    !m.paused && m.left == 1150 && !db.exists("pause-until.txt") && !db.exists("pause.txt"),
    "Đúng hạn xóa hẹn giờ, không tính thời gian dừng")
  m.step(m.last + 1)
  check(m.left == 1149 && m.history(days: 7).last?.workMS == 51000, "Tiếp tục đúng số dư")
  m.pauseFor(60)
  m.pauseFor(30, now: start)
  check(m.pauseUntil == start + 1_800_000, "Đổi hạn đang dừng")
  m.cancelDeadline()
  check(m.paused && model().paused && !db.exists("pause-until.txt"), "Chuyển sang dừng vô thời hạn")
  m.pauseFor(30)
  m.pause()
  check(!m.paused && m.pauseUntil == nil && m.left == 1149, "Tiếp tục sớm hủy hẹn")
  m.pauseFor(60, now: start)
  m.availability(false, hard: true)
  m.step(m.last + 7200, wall: start + 7_200_000)
  check(m.paused && m.left == 1200 && m.pauseUntil != nil, "Quá hạn khi ngủ vẫn chờ màn hình")
  m.availability(true)
  m.step(m.last + 1, wall: start + 7_200_000)
  check(!m.paused && m.left == 1200 && m.sounds == 0, "Thức sau hạn bắt đầu đủ phiên, không báo bù")
  m.pauseFor(15)
  db.write("pause-until.txt", String(start - 1))
  check(!model().paused && !db.exists("pause.txt"), "Mở lại sau hạn tự thoát tạm dừng")
  m.beginFreshWork()
  m.pauseFor(15)
  m.beginFreshWork()
  check(!m.paused && m.pauseUntil == nil && !db.exists("pause-until.txt"), "Đếm lại xóa hẹn giờ")
  m.toggleAuto()
  _ = m.apply(Schedule(far: 20, closed: 10))
  m.rest()
  m.pauseFor(15)
  check(!m.paused && m.resting, "Không hẹn giờ trong lúc nghỉ")
  m.step(m.last + 20)
  check(m.breaks.days.isEmpty && m.phase == .eyes, "Chưa ghi khi chuyển bước")
  m.step(m.last + 10)
  let today = day()
  check(
    m.phase == .wait && m.breaks.days[today]?.short == 1 && model().breaks.days[today]?.short == 1,
    "Ghi một lần sau cả hai bước và giữ qua lần mở")
  m.step(m.last + 60)
  check(m.breaks.days[today]?.total == 1, "Không ghi thêm trong lúc chờ")
  m.startNext()
  check(
    m.normal && m.left == 1200 && !db.exists("manual-wait.json"), "Bắt đầu trực tiếp từ bảng nhanh")
  m.step(m.last + 5)
  m.startNext()
  check(m.left == 1195, "Bấm lần nữa không đặt lại phiên")
  m.rest(.long)
  m.beginFreshWork()
  m.rest(.lunch)
  m.availability(false, hard: true)
  m.availability(true)
  check(m.breaks.days[today]?.total == 1, "Không tính lượt bị hủy hoặc ngủ giữa chừng")
  m.test(false)
  for n in [5.0, 3, 3] { m.step(m.last + n) }
  check(m.breaks.days[today]?.total == 1, "Không tính lượt thử")
  m.toggleAuto()
  m.beginFreshWork()
  for k in [Kind.medium, .long, .lunch] {
    m.rest(k)
    m.hidden = true
    m.step(m.last + m.left)
  }
  check(
    m.breaks.days[today] == BreakCounts(short: 1, medium: 1, long: 1, lunch: 1),
    "Phân loại bốn kiểu nghỉ cả khi thu gọn")
  m.export(true)
  let csv = db.string("Tong-ket-nghi-mat-theo-ngay.csv") ?? ""
  check(
    csv.contains(",4,1,1,1,1") && csv.contains("Số phiên đủ"), "CSV bổ sung số lượt và từng loại")
  let previousDay = lastWeek[5].id
  let ms = Int(lastWeek[5].date.timeIntervalSince1970 * 1000)
  m.rows.append(Row(start: ms, end: ms + 2000, reason: "Đủ phiên 20 phút"))
  m.export(true)
  check(
    db.string("Tong-ket-nghi-mat-theo-ngay.csv")?.contains(previousDay + ",00:00:02,1,,,,,")
      == true,
    "CSV để trống lượt nghỉ chưa được ghi ở bản cũ")
  m.toggleAuto()
  db.write(
    "upgrade-session.json",
    Transfer(at: millis() - 2000, remaining: 1000, phase: .eyes, kind: .short))
  let ready = model()
  check(
    ready.phase == .wait && ready.breaks.days[today]?.short == 2
      && model().breaks.days[today]?.short == 2,
    "Hết nghỉ lúc cập nhật vẫn chờ thủ công và chỉ tính một lần")
  ready.startNext()
  ready.kind = .long
  ready.set(.notice, 7)
  ready.flush(true)
  let notice = model()
  check(
    notice.phase == .notice && notice.kind == .long && notice.left == 7,
    "Giữ báo trước qua nâng cấp")
  notice.snooze()
  notice.step(notice.last + 33)
  notice.flush(true)
  let delayed = model()
  check(
    delayed.delayed && delayed.kind == .long && delayed.left == 267,
    "Giữ số dư và loại nghỉ khi hoãn qua nâng cấp")
  delayed.step(delayed.last + 267)
  check(
    delayed.phase == .notice && delayed.rhythm.minutes == 0 && delayed.kind == .long,
    "Kết thúc hoãn đã khôi phục không cộng phiên đủ")
  check(
    duration(0) == "0 giây" && duration(3_599_000) == "59 phút"
      && duration(90_000_000) == "25 giờ 0 phút",
    "Hiển thị tổng nhiều ngày không quay về 0 sau 24 giờ")
}

private func everydayChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let db = Files(parent.path("everyday"))
  try! FileManager.default.createDirectory(at: db.root, withIntermediateDirectories: true)
  db.write("durations.json", Schedule.standard)
  let m = Model(db)
  m.silent = true
  m.availability(true)
  m.beginFreshWork()
  func advance(_ n: Double) { m.step(m.last + n) }
  advance(300)
  check(!m.blinkDue, "Mặc định chỉ nhắc giữa phiên")
  m.prefs.blinkEvery = 5
  check(m.blinkDue && m.label.contains("1/6"), "Nhắc sau 5 phút và giữ số phiên")
  advance(7)
  check(!m.blinkDue, "Hết nhắc sau 7 giây")
  m.prefs.blinkEvery = 10
  advance(293)
  check(m.blinkDue, "Nhắc mỗi 10 phút")
  m.prefs.blink = false
  check(!m.blinkDue, "Tắt nhắc không ảnh hưởng đồng hồ")
  m.prefs.blink = true
  db.write("comfort.json", m.prefs)
  check(Model(db).prefs.blinkEvery == 10, "Lưu tùy chọn nhắc chớp mắt")
  advance(599)
  m.availability(false, now: 1)
  m.availability(true, now: 180)
  check(m.left == 1 && m.rhythm.minutes == 0, "Mất tín hiệu 179 giây giữ phiên 19 phút 59 giây")
  advance(1)
  check(
    m.phase == .notice && m.cycle?.ratio == "1/6" && m.rhythm.minutes == 20,
    "Hoàn tất đúng một lần khi kết nối lại")
  m.snooze()
  advance(90)
  m.availability(false, now: 200)
  m.availability(true, now: 205)
  check(m.delayed && m.left == 210 && m.cycle?.ratio == "1/6", "Mất tín hiệu ngắn giữ số dư hoãn")
  m.rest()
  advance(9)
  m.availability(false, now: 210)
  m.availability(true, now: 220)
  check(m.resting && m.left == 21 && m.cycle?.ratio == "1/6", "Mất tín hiệu ngắn giữ cả bước nghỉ")
  m.availability(false, now: 230)
  m.availability(true, now: 410)
  check(
    m.phase == .rest && m.left == 21 && m.breaks.days.isEmpty && m.cycle?.ratio == "1/6",
    "Sau 3 phút mất tín hiệu không bỏ phần nghỉ còn lại hoặc ghi lượt giả")
  m.beginFreshWork()
  m.rhythm.minutes = 100
  advance(1200)
  m.rhythm.date = "2001-01-01"
  advance(1)
  check(
    m.cycle?.ratio == "6/6" && m.rhythm.minutes == 0,
    "Nghỉ qua ngày vẫn chỉ đúng phiên của hôm trước")
  m.rest()
  advance(900)
  check(m.cycle?.ratio == "1/6", "Phiên đầu ngày mới về 1/6")
  let early = Schedule(work: 15, medium: 45, longer: 90)
  check(
    Schedule.parse(early.values.map(String.init)) == early && m.apply(early) && m.cycle?.count == 6
      && m.cycle?.kinds[2] == .medium,
    "Mẫu 15 phút vẫn có 6 phiên")
  check(
    m.apply(Schedule(work: 1, medium: 30, longer: 960)) && m.cycle?.ratio == "1/960"
      && m.cycle?.kinds.last == .long,
    "Lịch lớn nhất dùng thanh liền và mẫu số chính xác")
}
