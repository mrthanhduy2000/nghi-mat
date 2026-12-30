import AVFoundation
import Combine
import Foundation

private struct RhythmFixture: Decodable {
  var profile: String, work: Int, midpoint: Int, breaks: [Int], total: Int
}

func sessionChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let noon = Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 + 43200) * 1000
  func open(_ db: Files) -> Model {
    let model = Model(db)
    model.silent = true
    model.availability(true)
    return model
  }
  func make(_ minutes: Int = 60) -> Model {
    let db = Files(parent.path(UUID().uuidString))
    try! FileManager.default.createDirectory(at: db.root, withIntermediateDirectories: true)
    db.write("rhythm.json", Rhythm(minutes: minutes))
    db.write("next-mode.txt", "manual")
    db.write("wake-hint.txt", "off")
    return open(db)
  }
  func advance(_ m: Model, _ delta: Double, _ seconds: Int) {
    m.step(m.last + delta, wall: noon + seconds * 1000)
  }
  func earn(_ m: Model) {
    advance(m, 600, 600)
    advance(m, 20, 620)
    advance(m, 600, 1220)
  }
  guard let url = Bundle.main.url(forResource: "rhythms", withExtension: "json"),
        let data = try? Data(contentsOf: url),
        let tests = try? JSONDecoder().decode([RhythmFixture].self, from: data)
  else { check(false, "Thiếu bộ lịch chung"); return }
  let presets = [Schedule.recovery, .standard, .dryEyes]
  check(tests.count == presets.count, "Ba lịch dùng chung Mac và Windows")
  for (s,t) in zip(presets,tests) {
    let times = (1...6).map { s.seconds(s.due($0 * s.work)) }
    check(s.profile == t.profile && s.work == t.work && s.midpoint == t.midpoint
          && times == t.breaks && t.total == times.reduce(0,+) + 6*s.midpoint,
          "Lịch chung · " + s.profile)
  }

  for upgrade in [false,true] {
    for pause in [false,true] {
      let label = (upgrade ? "Cập nhật" : "Thoát và mở lại") + (pause ? " khi dừng" : "")
      for target in ["work","midpoint","second","notice","delay","long"] {
        let m = make(target == "delay" ? 60 : 100)
        switch target {
        case "work": advance(m,549,549)
        case "midpoint": advance(m,600,600); advance(m,5,605)
        case "second": advance(m,600,600); advance(m,20,620); advance(m,120,740)
        default:
          earn(m)
          if target == "delay" {
            m.snooze()
            advance(m,121,1341)
            check(!m.canResetSlot && m.delayed && m.left == 179 && m.cycle?.number == 4,
                  "Hoãn ở 4/6 còn 02:59")
            m.reset()
            check(m.delayed && m.pendingMinutes == 80, "Đếm lại không thể xóa lượt hoãn")
          } else if target == "long" {
            m.rest()
            advance(m,120,1340)
          }
        }
        if pause { m.pause() }
        let ratio = m.cycle?.ratio, remaining = m.left, count = m.rows.count + (m.active == nil ? 0 : 1)
        m.flush(upgrade)
        let copy = open(m.db)
        let tolerance = pause || !(m.resting || m.phase == .midpoint) ? 0.00101 : 3.0
        check(copy.phase == m.phase && copy.kind == m.kind && copy.paused == pause
          && copy.delayed == m.delayed && copy.pendingMinutes == m.pendingMinutes
          && abs(copy.left - remaining) <= tolerance && copy.cycle?.ratio == ratio
          && copy.rows.count == count && copy.span == m.span,
          label + " · " + target + " giữ trạng thái, tiến độ và số đoạn")
        if target == "delay" {
          if pause {
            check(copy.label.contains("Hoãn 02:59"), "Nhãn phân biệt hoãn và giờ làm")
            copy.pause()
          }
          advance(copy,179,1520)
          check(copy.phase == .notice && copy.cycle?.ratio == "4/6" && copy.currentTotal.1 == 1,
                "Hết hoãn giữ lượt nghỉ đang chờ, không cộng phiên")
        }
      }
    }
  }

  for duration in [61, 801] {
    let m = make(100)
    earn(m)
    m.rest()
    advance(m,120,1340)
    m.flush(true)
    var saved: SavedSession = m.db.read("session-v5.json")!
    saved.countdown.at -= duration * 1000
    m.db.write("session-v5.json", saved)
    let copy = open(m.db)
    if duration == 61 {
      check(copy.resting && copy.left <= 719 && copy.left > 715 && copy.cycle?.ratio == "6/6",
            "Cài 61 giây còn khoảng 11:59 nghỉ dài")
    } else {
      check(copy.phase == .wait && copy.breaks.counts(on: day())?.long == 1
            && open(m.db).breaks.counts(on: day())?.long == 1,
            "Nghỉ hết lúc đóng ứng dụng không cộng trùng hoặc bỏ chờ thủ công")
    }
  }
  let slow = make(120)
  slow.db.write("upgrade-session.json",
    Transfer(at: millis() - 61_000, remaining: 780_000, phase: .rest, kind: .long, pendingMinutes: 120))
  let legacy = open(slow.db)
  check(legacy.resting && legacy.left > 715 && legacy.cycle?.ratio == "6/6",
        "Tệp chuyển tiếp 4.1.1 quá một phút vẫn giữ thời gian nghỉ hợp lệ")

  let lock = make(100)
  earn(lock)
  lock.rest()
  advance(lock,120,1340)
  lock.availability(false, now: 10)
  lock.availability(true, now: 191)
  check(lock.resting && lock.left == 780 && lock.cycle?.ratio == "6/6",
        "Thiếu tín hiệu màn hình 181 giây không cắt lượt nghỉ dài")
  lock.reset()
  check(lock.resting && lock.left == 780, "Không đếm lại giữa nghỉ dài")
  advance(lock,780,2300)
  check(lock.phase == .wait && lock.breaks.counts(on: day())?.long == 1, "Chờ thủ công sau nghỉ dài")
  check(lock.statusCountdown == "Chờ bắt đầu phiên mới", "Chờ thủ công không báo còn 00:00")
  let stale = make(0)
  advance(stale,180,180)
  stale.pause()
  let key = stale.statusKey(stale.title)
  stale.restartCycle()
  check(key != stale.statusKey(stale.title) && stale.paused && stale.cueTime == "10:00",
        "Cập nhật trạng thái dù cùng nhãn tạm dừng")
  let test = make()
  test.feedback = "Âm báo"
  test.sensorFeedback = "Kiểm tra nắp"
  // Simulate completion without starting playback or requiring an output device.
  if let url = Bundle.main.url(forResource: "Start", withExtension: "wav"),
     let prior = try? AVAudioPlayer(contentsOf: url),
     let current = try? AVAudioPlayer(contentsOf: url) {
    let delegate = test.audioQueue.sync { () -> CueCompletion in
      test.player = current
      return test.cueCompletion
    }
    delegate.audioPlayerDidFinishPlaying(prior, successfully: true)
    check(test.audioQueue.sync { test.player === current },
          "Chuông trước kết thúc muộn không cắt chuông mới")
    delegate.audioPlayerDidFinishPlaying(current, successfully: true)
    check(test.audioQueue.sync { test.player == nil },
          "Giải phóng bộ phát ngay sau khi chuông kết thúc")
    test.audioQueue.sync { test.player = prior }
    delegate.audioPlayerDecodeErrorDidOccur(prior, error: nil)
    check(test.audioQueue.sync { test.player == nil },
          "Giải phóng bộ phát khi không giải mã được chuông")
  } else { check(false, "Không mở được tệp chuông thử") }
  for completed in [true, false] {
    let middle = make()
    advance(middle, 600, 600)
    var remainders = [Int]()
    let observer = middle.objectWillChange.sink {
      if let state: SavedSession = middle.db.read("session-v5.json") {
        remainders.append(state.countdown.remaining)
      }
    }
    middle.resumeMidpoint(completed: completed)
    observer.cancel()
    check(remainders == [600_000] && middle.span == 1200 && open(middle.db).left == 600,
          "Sau nghỉ giữa phiên, chỉ lưu và hiển thị nửa phiên còn lại · nghỉ đủ \(completed)")
  }
  test.rest()
  check(test.title == "Chớp mắt nhẹ nhàng" && test.nextCaption.contains(test.title),
        "Đồng nhất 10 giây chớp mắt")
  advance(test,10,10)
  check(test.title == "Nhìn ra xa" && test.nextCaption.contains(test.title),
        "Đồng nhất 20 giây nhìn xa")
  test.feedback = ""
  check(test.sensorFeedback == "Kiểm tra nắp", "Âm báo không xóa phản hồi nắp")
  let suspended = make()
  suspended.pause()
  suspended.test(false)
  suspended.flush(false)
  check(open(suspended.db).paused && open(suspended.db).cycle?.number == 4, "Thoát thử giữ tạm dừng")
  let midnight = make()
  advance(midnight,600,600)
  advance(midnight,20,620)
  advance(midnight,599,1219)
  midnight.rhythm.date = "2000-01-01"
  advance(midnight,1,1220)
  check(midnight.normal && midnight.left == 1200 && midnight.cycle?.number == 1
        && midnight.currentTotal.1 == 0, "Ngày mới không báo đủ phiên sau một giây")
  if let example = Bundle.main.url(forResource: "history-v1", withExtension: "json") {
    do {
      let incoming = try HistoryArchive.read(example)
      let model = make(0)
      let first = try model.importHistory(incoming)
      let second = try model.importHistory(incoming)
      let copy = open(model.db)
      let archive = try HistoryArchive.decode(JSONEncoder().encode(copy.archive()))
      check(first == 2 && second == 0 && archive.rows.count == 2 && copy.rows.last?.complete == true
        && archive.actions?.days["2024-01-01"]?.completed == 2
        && archive.actions?.days["2024-01-01"]?.interrupted == 1
        && archive.breaks?.days["2024-01-01"]?.midpoint == 1, "Nhập và xuất dữ liệu dùng chung trên Mac và Windows")
    } catch { check(false, "Không đọc được dữ liệu chuyển máy · " + error.localizedDescription) }
  } else { check(false, "Thiếu mẫu lịch sử dùng chung") }
  let precision = make(0)
  precision.settings = .standard
  for t in [32767.734317, 524287.82903, 16777215.38971] {
    precision.beginFreshWork()
    precision.last = t
    for dt in [300.0, 7.0, 293.0, 599.0] { precision.step(precision.last + dt) }
    check(precision.left == 1 && precision.cueTime == "00:01", "Đúng giây cuối ở mốc uptime " + String(t))
    precision.step(precision.last + 1)
    check(precision.phase == .notice, "Sang báo trước đúng một lần")
  }
  let corrupt = make()
  corrupt.db.write("session-v5.json", "{")
  check(open(corrupt.db).normal && !corrupt.db.problem.isEmpty, "Giữ bản lỗi và trở lại đồng hồ hợp lệ")

  // Reproduce failures observed on the 5.0.0 build using only the test directory.
  do {
    let work = make()
    earn(work)
    work.snooze()
    advance(work, 121, 1341)
    let path = work.db.path("session-v5.json")
    let previous = try Data(contentsOf: path)
    try FileManager.default.removeItem(at: path)
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: false)
    work.pause()
    work.flush(false)
    check(work.db.exists("pending-session-v5.json") && !work.db.problem.isEmpty,
          "Lỗi ghi đồng hồ chính vẫn giữ tệp tạm và cảnh báo")
    try FileManager.default.removeItem(at: path)
    try previous.write(to: path)
    let restored = open(work.db)
    check(restored.label == " 4/6 · Ⅱ Hoãn 02:59" && restored.pendingMinutes == 80,
          "Ưu tiên đồng hồ tạm mới hơn khi đồng hồ chính bị cũ")
    check(!work.db.exists("pending-session-v5.json") && open(work.db).label == restored.label,
          "Chỉ bỏ bản tạm sau khi ghi lại đồng hồ chính")
    restored.availability(false, displayAsleep: true)
    restored.availability(false, hard: true)
    restored.availability(false, hard: true)
    restored.availability(true)
    check(restored.label == " 1/6 · Ⅱ 10:00" && restored.events.filter { $0.event == "cycle-reset" }.count == 1,
          "Tắt màn hình, đóng nắp và ngủ chỉ là một lần rời máy")
    restored.availability(false, hard: true)
    restored.availability(true)
    check(restored.events.filter { $0.event == "cycle-reset" }.count == 2,
          "Mở máy rồi gập lần nữa vẫn nhận sự kiện mới")
  } catch { check(false, "Mô phỏng lỗi ghi tệp phiên") }

  for mode in ["midpoint", "long", "work", "delay"] {
    let m = make(mode == "long" ? 100 : 60)
    switch mode {
    case "midpoint": advance(m, 600, 600); advance(m, 4, 604)
    case "long": earn(m); m.rest(); advance(m, 120, 1340)
    case "work": advance(m, 119, 119)
    default: earn(m); m.snooze(); advance(m, 121, 1341)
    }
    let remaining = m.left, phase = m.phase, ratio = m.cycle?.ratio
    m.availability(false)
    m.flush(false)
    var saved: SavedSession = m.db.read("session-v5.json")!
    saved.countdown.at -= 810_000
    m.db.write("session-v5.json", saved)
    let copy = open(m.db)
    check(copy.phase == phase && abs(copy.left - remaining) < 0.0011 && copy.cycle?.ratio == ratio
          && copy.breaks.days == m.breaks.days, "Mở lại khi chưa xác nhận khóa giữ nguyên " + mode)
    let live: SavedSession = copy.db.read("session-v5.json")!
    check(live.heldSince == nil, "Màn hình sẵn sàng chấm dứt trạng thái chờ · " + mode)
  }
  for paused in [true, false] {
    let m = make()
    m.rest()
    advance(m, 3, 3)
    m.hidden = true
    m.showTime = true
    if paused { m.pause() }
    m.flush(false)
    let copy = open(m.db)
    check(copy.resting && copy.hidden && copy.showTime && copy.paused == paused,
          "Mở lại giữ thu gọn và tùy chọn đồng hồ nghỉ · dừng \(paused)")
    if paused { copy.pause() }
    copy.revealRest()
    check(!copy.hidden && !open(m.db).hidden, "Mở lại lời nhắc ghi đúng trạng thái cửa sổ")
    copy.rest()
    check(copy.left <= 27.001 && copy.resting, "Bấm nghỉ lặp không đặt lại bộ đếm")
  }
  for reopened in [false, true] {
    var m = make()
    advance(m, 600, 600)
    advance(m, 5, 605)
    m.rhythm.date = "2000-01-01"
    m.pause()
    if reopened { m = open(m.db) }
    advance(m, 1, 606)
    check(m.paused && m.phase == .midpoint && m.left == 15 && m.cycle?.number == 1,
          "Sang ngày giữ đủ phần nghỉ giữa phiên · mở lại \(reopened)")
    m.pause()
    advance(m, 15, 621)
    check(m.normal && m.left == 1200 && m.firstHalf && m.currentTotal.1 == 0
      && m.breaks.counts(on:day())?.midpoint == 1,
      "Không ghi đủ phiên từ nửa phiên hôm trước · mở lại \(reopened)")
  }
  let preview = make()
  advance(preview,600,600); advance(preview,20,620); advance(preview,599,1219)
  preview.test(false)
  preview.rhythm.date = "2000-01-01"
  advance(preview,1,1220)
  advance(preview,1,1221)
  check(preview.testing == 0 && preview.currentTotal.1 == 0 && preview.left == 1199
        && preview.cycle?.number == 1, "Qua ngày trong lúc thử không sinh phiên đủ sau một giây")
  let hello = make()
  hello.toggleWake()
  hello.set(.welcome, Model.welcomeDuration)
  advance(hello, 1, 1)
  hello.pause()
  let pausedHello = open(hello.db)
  check(pausedHello.phase == .welcome && pausedHello.paused && pausedHello.left == 2,
        "Mở lại giữ 2 giây còn lại của lời chào đã dừng")
}
