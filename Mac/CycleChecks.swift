import Foundation

func cycleChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let db = Files(parent.path("cycle-checks"))
  try! FileManager.default.createDirectory(at: db.root, withIntermediateDirectories: true)
  db.write("wake-hint.txt", "off")
  db.write("durations.json", Schedule.standard)
  db.write("rhythm.json", Rhythm(minutes: 15))
  db.write("comfort.json", #"{"label":true,"sound":false}"#)
  func openModel() -> Model {
    let model = Model(db)
    model.silent = true
    model.availability(true)
    return model
  }
  var m = openModel()
  func finishPhase() { m.step(m.last + m.left + 0.001) }
  func transfer() {
    m.flush(true)
    m = openModel()
  }

  let standard: [Kind] = [.short, .short, .medium, .short, .short, .long]
  check(m.rhythm.minutes == 0 && m.cycle?.ratio == "1/6", "Bỏ tiến độ không chia hết cho phiên")
  check(
    m.cycle?.number == 1 && m.cycle?.count == 6 && m.cycle?.kinds == standard,
    "Chu kỳ mặc định có sáu phiên, nghỉ vừa ở phiên ba và nghỉ dài ở phiên sáu")
  check(m.prefs.showCycle && m.label.contains("1/6"), "Cấu hình cũ mặc định hiện số phiên")
  m.prefs.showCycle = false
  check(!m.label.contains("1/6") && m.cycle?.ratio == "1/6", "Ẩn số phiên không đổi tiến độ")
  m.prefs.showCycle = true

  for (index, expected) in standard.enumerated() {
    let ratio = "\(index + 1)/6"
    check(m.normal && m.cycle?.ratio == ratio && m.next == expected, "Đang làm phiên \(ratio)")
    finishPhase()
    check(
      m.phase == .notice && m.kind == expected && m.cycle?.ratio == ratio
        && m.rhythm.minutes == (index + 1) * 20, "Báo trước giữ phiên \(ratio)")
    if expected == .medium {
      m.snooze()
      m.step(m.last + 30)
      transfer()
      check(
        m.delayed && m.cycle?.ratio == "3/6" && m.kind == .medium && m.left == 270,
        "Hoãn qua cập nhật vẫn ở phiên 3/6")
      finishPhase()
      check(m.phase == .notice && m.rhythm.minutes == 60, "Hết hoãn không tăng số phiên")
    }
    finishPhase()
    if expected == .long { transfer() }
    check(
      m.phase == .rest && m.cycle?.ratio == ratio && m.kind == expected,
      "Nghỉ đúng mốc \(ratio)")
    finishPhase()
  }
  check(
    m.normal && m.cycle?.ratio == "1/6" && m.rhythm.minutes == 120,
    "Qua nghỉ dài chỉ lặp số phiên, vẫn giữ phút tích lũy trong ngày")

  m.step(m.last + 80)
  m.availability(false)
  m.step(m.last + 5)
  m.availability(true)
  check(
    m.normal && m.left == 1120 && m.cycle?.ratio == "1/6",
    "Mất tín hiệu ngắn giữ số dư và không tính thời gian vắng")
  m.availability(false, hard: true)
  m.availability(true)
  check(
    m.normal && m.left == 1200 && m.rhythm.minutes == 0 && m.currentTotal.1 == 6,
    "Gập nắp đặt lại chu kỳ, giữ đủ sáu phiên trong ngày")

  finishPhase()
  finishPhase()
  finishPhase()
  m.rest()
  check(m.resting && m.cycle == nil, "Nghỉ sớm không gắn nhãn phiên vừa hoàn tất")
  finishPhase()
  m.rest(.lunch)
  check(m.cycle == nil && m.kind == .lunch, "Nghỉ trưa nằm ngoài chu kỳ")
  finishPhase()
  m.test(false)
  for phase in [Phase.work, .notice, .rest] {
    check(m.phase == phase && m.cycle == nil, "Lượt thử ẩn số phiên ở pha \(phase)")
    finishPhase()
  }
  check(
    m.normal && m.cycle?.ratio == "2/6" && m.rhythm.minutes == 20,
    "Nghỉ sớm, nghỉ trưa và thử đều không tăng số phiên")
  m.rhythm.date = "2000-01-01"
  m.step(m.last + 1)
  check(m.rhythm.minutes == 0 && m.cycle?.ratio == "1/6", "Sang ngày quay về 1/6")

  m.toggleAuto()
  check(m.apply(Schedule(far: 20, closed: 10)), "Áp dụng lịch nghỉ hai bước")
  finishPhase()
  finishPhase()
  check(m.phase == .rest && m.cycle?.ratio == "1/6", "Nhìn xa giữ số phiên")
  finishPhase()
  check(m.phase == .eyes && m.cycle?.ratio == "1/6", "Nhắm mắt giữ cùng số phiên")
  finishPhase()
  m = openModel()
  check(m.phase == .wait && m.cycle?.ratio == "2/6", "Mở lại khi chờ hiển thị phiên tiếp theo")
  m.startNext()
  check(m.normal && m.cycle?.ratio == "2/6", "Bắt đầu thủ công không nhảy thêm một phiên")

  // The medium interval is not a divisor of the long interval. Its position
  // moves from slot three to slot two in the second block, then to slot one.
  m.toggleAuto()
  check(
    m.apply(Schedule(work: 15, medium: 45, longer: 60)) && m.cycle?.ratio == "1/4",
    "Đổi lịch đặt lại cả tử số và mẫu số")
  let blocks: [[Kind]] = [
    [.short, .short, .medium, .long], [.short, .medium, .short, .long],
    [.medium, .short, .short, .long],
  ]
  for (block, kinds) in blocks.enumerated() {
    check(m.cycle?.kinds == kinds, "Bản đồ nghỉ đúng ở chu kỳ tùy chỉnh thứ \(block + 1)")
    for (index, kind) in kinds.enumerated() {
      finishPhase()
      check(
        m.phase == .notice && m.kind == kind && m.cycle?.number == index + 1
          && m.cycle?.kinds == kinds, "Đúng mốc tùy chỉnh \((block * 4 + index + 1) * 15) phút")
      finishPhase()
      finishPhase()
    }
  }
}

// The menu, panel and history all reflect the same active model.
func presentationChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let db = Files(parent.path("presentation-checks"))
  try! FileManager.default.createDirectory(at: db.root, withIntermediateDirectories: true)
  db.write("durations.json", Schedule.standard)
  let m = Model(db)
  m.silent = true
  m.availability(true)
  m.beginFreshWork()
  m.rhythm.minutes = 40
  m.left = 1178
  check(
    m.label == " 3/6 · 19:38" && m.slotName == "Phiên 3/6", "Thanh menu khớp bảng nhanh lúc 19:38")
  check(
    m.horizon == "Nghỉ dài sau 80 phút làm việc" && m.nextCaption.contains("Nghỉ vừa 5 phút"),
    "Phân biệt nghỉ kế tiếp và mốc dài")
  check(m.spokenTime == "Còn 19 phút 38 giây", "VoiceOver đọc cả phút lẫn giây")
  m.byDay[day()] = (2_400_000, 2)
  m.segment = 99
  check(m.todayBrief == "41 phút  ·  2 phiên", "Hôm nay tính cả đoạn đang chạy, chỉ đếm phiên đủ")
  m.segment = 0
  m.pauseFor(15)
  check(m.paused && m.slotName == "Phiên 3/6" && m.resumeTime != nil, "Hẹn giờ giữ số phiên")
  m.pause()
  m.left = 59
  check(m.horizon.contains("61 phút"), "Làm tròn phần còn lại của phiên")
  m.pendingMinutes = 60
  m.rhythm.minutes = 60
  m.kind = .medium
  m.set(.notice, 10)
  check(
    m.slotName == "Sau phiên 3/6" && m.horizon.contains("60 phút"),
    "Không tính báo trước vào phút làm việc")
  m.snooze()
  check(
    m.slotName == "Sau phiên 3/6" && m.horizon.contains("60 phút"),
    "Hoãn không cộng thêm vào mốc dài")
  m.delayed = false
  m.pendingMinutes = nil
  m.automatic = false
  m.set(.wait, 0)
  check(
    m.slotName == "Phiên 4/6" && m.horizon.contains("60 phút"),
    "Chờ thủ công hiển thị đúng phiên tiếp theo")
  m.startNext()
  m.rhythm.minutes = 100
  check(
    m.slotName == "Phiên 6/6" && m.horizon == "Nghỉ dài sau phiên này", "Vạch cuối báo nghỉ dài")
  m.rest(.lunch)
  check(m.cycle == nil && m.slotName == "Nghỉ chủ động", "Nghỉ trưa không hiện vạch sáu phiên")
  m.hidden = true
  m.pause()
  m.revealRest()
  check(m.hidden, "Không mở lại cửa sổ nghỉ khi tạm dừng")
  m.pause()
  m.revealRest()
  check(!m.hidden, "Mở lại cửa sổ sau khi tiếp tục")
  m.prefs.label = false
  check(m.label.isEmpty, "Ẩn nhãn cũng ẩn dấu phân cách")
  let frame = Layout.quick(CGRect(x: 0, y: 0, width: 1440, height: 800), anchor: .zero)
  check(
    frame.width == Layout.width && frame.height == Layout.height && frame.height < 510,
    "Bảng khớp kích thước thiết kế")
}

func designChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let db = Files(parent.path("design-checks"))
  try! FileManager.default.createDirectory(at: db.root, withIntermediateDirectories: true)
  db.write("comfort.json", #"{"theme":2,"volume":70,"label":true,"resetOnDarkLock":false}"#)
  db.write("durations.json", Schedule.recovery)
  let m = Model(db)
  m.silent = true
  m.availability(true)
  m.beginFreshWork()
  check(
    !m.prefs.compactPanel && !m.prefs.resetOnDarkLock && m.prefs.theme == 2,
    "Nâng cấp cài đặt cũ giữ nguyên chủ đề và tùy chọn khóa")
  var toggles = [Bool]()
  m.resizeQuick = { toggles.append($0) }
  m.rhythm.minutes = 40
  m.left = 900
  let soundsBefore = m.sounds
  check(!m.prefs.numbersOnly, "Nâng cấp giữ vòng đếm mảnh làm mặc định")
  m.pref(\.numbersOnly).wrappedValue.toggle()
  let changed: Comfort? = db.read("comfort.json")
  check(changed?.numbersOnly == true && m.left == 900 && m.cycle?.ratio == "3/6",
        "Chỉ hiện số được lưu mà không khởi động lại đồng hồ")
  m.pref(\.numbersOnly).wrappedValue.toggle()
  check(!m.prefs.numbersOnly && toggles.isEmpty, "Hiện lại vòng đếm không đổi kích thước bảng")
  for size in [Landscape.Size.sample, .panel, .reminder] {
    for night in [false, true] {
      autoreleasepool {
        let a = Landscape.image(night: night, size: size)
        let b = Landscape.image(night: night, size: size)
        check(a?.width == size.rawValue && a === b,
              "Ảnh \(night ? "đêm" : "ngày") \(size.rawValue) px đúng cỡ và dùng chung khi hiển thị")
      }
    }
  }
  m.pref(\.compactPanel).wrappedValue = true
  m.pref(\.volume).wrappedValue = 80
  let saved: Comfort? = db.read("comfort.json")
  check(
    saved?.compactPanel == true && saved?.volume == 80 && saved?.resetOnDarkLock == false,
    "Ghi và đọc lại chế độ thu gọn cùng cài đặt hiện tại")
  check(
    toggles == [true] && m.cycle?.ratio == "3/6" && m.left == 900,
    "Đổi kích thước giữ nguyên phiên và không phát lại khi đổi âm lượng")
  m.pref(\.compactPanel).wrappedValue = false
  check(m.sounds == soundsBefore, "Đổi giao diện không tự phát thử âm báo")
  check(toggles == [true, false], "Khôi phục bảng đầy đủ")
  check(m.nextEventDelay == 300 && m.timerHelp.hasPrefix("Nghỉ lúc "),
        "Giờ nhắc trỏ đúng lượt nghỉ giữa phiên")
  m.left = 525
  check(m.nextEventDelay == 525 && m.timerHelp.hasPrefix("Báo trước lúc "),
        "Cuối phiên dự báo giờ báo trước, không gộp thời gian nghỉ")
  m.left = 900
  check(
    m.cueFraction == 0.5 && m.slotFraction == 0.25 && m.cueTime == "05:00",
    "Vòng đo tới mốc nghỉ và vạch đo cả phiên 20 phút")
  check(
    m.dialHeading == "Nửa đầu phiên" && m.dialCaption.contains("20 giây"),
    "Nửa đầu nhắc đúng nghỉ giữa phiên")
  m.pause()
  check(m.nextEventDelay == nil && m.timerHelp == m.nextCaption,
        "Khi tạm dừng không dự đoán giờ nhắc")
  check(
    m.cueFraction == 0.5 && m.dialHeading == m.title && m.paused,
    "Tạm dừng giữ kim tại mốc hiện tại")
  m.pause()
  m.set(.midpoint, 20)
  m.left = 5
  check(
    m.slotFraction == 0.5 && m.cueFraction == 0.25, "Nghỉ giữa phiên không tăng tiến độ làm việc")
  m.resumeMidpoint(completed: true)
  check(
    m.slotFraction == 0.5 && m.cueFraction == 1 && m.dialCaption.contains("5 phút"),
    "Sang nửa sau, vòng mới hiển thị mốc nghỉ vừa")
  m.left = 120
  check(
    abs(m.cueFraction - 0.2) < 0.001 && abs(m.slotFraction - 0.9) < 0.001,
    "Nửa sau còn hai phút, phiên đã xong 90%")
  m.pendingMinutes = 60
  m.kind = .medium
  m.set(.notice, 10)
  check(
    m.slotFraction == 1 && m.cueFraction == 1 && m.dialHeading == m.title,
    "Báo trước có vòng riêng, vạch làm việc đầy")
  m.snooze()
  m.left = 75
  check(
    m.slotFraction == 1 && m.cueFraction == 0.25 && m.slotName == "Sau phiên 3/6",
    "Hoãn giữ đúng phiên đã xong")
  m.rest()
  m.left = 150
  check(m.cueFraction == 0.5 && m.slotFraction == 1, "Vạch giữ nguyên trong khi nghỉ vừa")
  m.pendingMinutes = nil
  m.set(.wait, 0)
  check(m.cueFraction == 0 && m.slotFraction == 0, "Chờ thủ công không vẽ phiên kế tiếp đã đầy")
  for compact in [true, false] {
    for screen in [
      CGRect(x: -1366, y: 0, width: 1366, height: 700), CGRect(x: 0, y: 0, width: 800, height: 460),
      CGRect(x: 1500, y: 300, width: 1024, height: 615),
    ] {
      let right = Layout.quick(
        screen, anchor: CGRect(x: screen.maxX - 1, y: screen.maxY, width: 1, height: 1),
        compact: compact)
      let left = Layout.quick(
        screen, anchor: CGRect(x: screen.minX, y: screen.maxY, width: 1, height: 1),
        compact: compact)
      check(
        screen.contains(right) && screen.contains(left) && right.maxY == screen.maxY - 8
          && left.width == (compact ? Layout.compactWidth : Layout.width),
        "Hai mép màn hình \(Int(screen.width)) pt · \(compact ? "thu gọn" : "đầy đủ")")
    }
  }
  for (i, values) in ChimeEnvelope.samples.enumerated() {
    check(
      values.count == ChimeEnvelope.bins && values.max() == 1
        && values.allSatisfy { $0 >= 0 && $0 <= 1 }, "Dạng sóng \(tones[i]) lấy từ tệp âm thực tế")
  }
}
