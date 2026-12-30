import AVFoundation
import Combine
import SwiftUI

enum ReminderPlacement: String, CaseIterable, Codable {
  case center, topRight, topLeft, bottomLeft, bottomRight
  var label: String {
    switch self {
    case .center: return "Giữa màn hình"
    case .topRight: return "Trên phải"
    case .topLeft: return "Trên trái"
    case .bottomLeft: return "Dưới trái"
    case .bottomRight: return "Dưới phải"
    }
  }
  var left: Bool { self == .topLeft || self == .bottomLeft }
  var bottom: Bool { self == .bottomLeft || self == .bottomRight }
}

struct Comfort: Codable {
  var reminderPlacement: ReminderPlacement = .center
  var theme = 0, label = true, blink = true, sound = true, start = false, tone = 0, volume = 60,
    adaptive = true, showCycle = true, blinkEvery = 0, resetOnDarkLock = true, compactPanel = false,
    numbersOnly = false
}
extension Comfort {
  // Older versions may not have all preferences. Default only absent keys.
  init(from decoder: Decoder) throws {
    self.init()
    let c = try decoder.container(keyedBy: CodingKeys.self)
    reminderPlacement = (try? c.decode(ReminderPlacement.self, forKey: .reminderPlacement)) ?? .center
    theme = try c.decodeIfPresent(Int.self, forKey: .theme) ?? theme
    label = try c.decodeIfPresent(Bool.self, forKey: .label) ?? label
    blink = try c.decodeIfPresent(Bool.self, forKey: .blink) ?? blink
    sound = try c.decodeIfPresent(Bool.self, forKey: .sound) ?? sound
    start = try c.decodeIfPresent(Bool.self, forKey: .start) ?? start
    tone = try c.decodeIfPresent(Int.self, forKey: .tone) ?? tone
    volume = try c.decodeIfPresent(Int.self, forKey: .volume) ?? volume
    adaptive = try c.decodeIfPresent(Bool.self, forKey: .adaptive) ?? adaptive
    showCycle = try c.decodeIfPresent(Bool.self, forKey: .showCycle) ?? showCycle
    blinkEvery = try c.decodeIfPresent(Int.self, forKey: .blinkEvery) ?? blinkEvery
    resetOnDarkLock = try c.decodeIfPresent(Bool.self, forKey: .resetOnDarkLock) ?? true
    compactPanel = try c.decodeIfPresent(Bool.self, forKey: .compactPanel) ?? false
    numbersOnly = try c.decodeIfPresent(Bool.self, forKey: .numbersOnly) ?? false
    if ![0, 5, 10].contains(blinkEvery) { blinkEvery = 0 }
  }
}

struct Event: Codable { var at: String, event: String, detail: String }

// A reminder lasts only a few seconds. Release its decoder when it ends,
// including a decode failure, without waiting for the next reminder.
final class CueCompletion: NSObject, AVAudioPlayerDelegate {
  private let releasePlayer: (AVAudioPlayer) -> Void
  init(_ releasePlayer: @escaping (AVAudioPlayer) -> Void) {
    self.releasePlayer = releasePlayer
  }
  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    releasePlayer(player)
  }
  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    releasePlayer(player)
  }
}

// Clock and diagnostic samples have independent observers. Scheduling, locking
// and saving are handled by Controller even when no view is subscribed.
final class ViewPulse: ObservableObject {
  let objectWillChange = ObservableObjectPublisher()
  func send() { objectWillChange.send() }
}

final class Model: ObservableObject {
  let clockPulse = ViewPulse()
  let sensorPulse = ViewPulse()
  let objectWillChange = ObservableObjectPublisher()
  let db: Files
  var settings: Schedule, prefs: Comfort, rhythm: Rhythm
  static let welcomeDuration = 3.0
  var automatic: Bool, wake: Bool, paused: Bool, online = false
  var loadingSession = true, lastSnapshot = 0.0
  var phase = Phase.work, kind = Kind.short
  var left = 0.0, span = 0.0, last = uptime(), saved = uptime(), doneUntil = 0.0
  var hidden = false, showTime = false, delayed = false
  var pendingMinutes: Int?, unavailableSince: Double?
  private var displayWasAsleep = false
  var resetDuringAbsence = false
  var previousDayMidpoint = false
  var rows: [Row], events: [Event], active: Int?, segment = 0.0
  var byDay: [String: (Int, Int)] = [:]
  let ledger: WorkLedger
  var actions: ActionLog
  var currentTotal: (Int, Int) { byDay[day()] ?? (0, 0) }
  var breaks: BreakLog
  var pauseUntil: Int?
  static let pauseOptions = [15, 30, 60]
  var canTimePause: Bool { online && normal }
  var resumeTime: String? {
    guard paused, let deadline = pauseUntil else { return nil }
    let date = Date(timeIntervalSince1970: Double(deadline) / 1000)
    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
    return String(format: "%02d:%02d", parts.hour!, parts.minute!)
  }
  var testing = 0, suspended: (Phase, Kind, Double, Double, Bool, Bool, Bool, Int?, Bool)?
  var sensor = "Đang kiểm tra", feedback = ""
  var checkedAt: Date?
  var checked: String {
    checkedAt?.formatted(date: .omitted, time: .standard) ?? "Chưa có mẫu"
  }
  let audioQueue = DispatchQueue(label: "vn.cagao.nghimat.audio")
  var player: AVAudioPlayer?, silent = false, sounds = 0
  lazy var cueCompletion = CueCompletion { [weak self] ended in
    self?.audioQueue.async { [weak self, weak ended] in
      // A new sample may have started before the old callback arrived.
      guard let self, let ended, player === ended else { return }
      player = nil
    }
  }
  var resizeQuick: (Bool) -> Void = { _ in }
  var closeQuick: () -> Void = {}
  let selectSettingsPage = PassthroughSubject<Int, Never>()
  var revealPanel: () -> Void = {}
  var openSettings: (Int) -> Void = { _ in }, verify: () -> Void = {}, quit: () -> Void = {}
  var hasDraft = false
  let requestCloseSettings = PassthroughSubject<Void, Never>()
  var loginAvailable = false, sensorFeedback = ""
  var login: Bool { loginAvailable && !db.exists("login-off") }
  var normal: Bool { phase == .work && !delayed && testing == 0 }
  // left always stores the remaining work in the whole slot. During the
  // intermission, left belongs to its own short countdown instead.
  var firstHalf: Bool { normal && settings.midpoint > 0 && left > settings.halfWork }
  var slotRemaining: Double { phase == .midpoint ? settings.halfWork : left }
  var untilCue: Double { firstHalf ? left - settings.halfWork : left }
  var cueTime: String { clock(untilCue) }
  var nextCue: String {
    if firstHalf || phase == .midpoint { return "Nghỉ giữa phiên · \(settings.midpoint) giây" }
    return summary
  }
  var resting: Bool { phase == .rest || phase == .eyes }
  var next: Kind {
    (normal || phase == .welcome || phase == .wait || phase == .midpoint)
      ? settings.due(rhythm.minutes + settings.work) : kind
  }
  var summary: String {
    let n = settings.seconds(next)
    return "\(next.title) · " + (n % 60 == 0 ? "\(n/60) phút" : "\(n) giây")
  }
  var title: String {
    if let resumeTime { return "Tạm dừng đến " + resumeTime }
    if paused { return delayed ? "Tạm dừng · Còn hoãn" : resting || phase == .midpoint ? "Tạm dừng · Đang nghỉ" : phase == .notice ? "Tạm dừng · Sắp nghỉ" : "Đã tạm dừng" }
    if !online { return "Chờ màn hình" }
    switch phase {
    case .midpoint: return "Nghỉ giữa phiên"
    case .welcome: return "Chào bạn"
    case .notice: return "Sắp đến giờ nghỉ"
    case .work: return delayed ? "Đang hoãn" : testing > 0 ? "Đang thử" : "Đang làm việc"
    case .wait: return "Nghỉ xong rồi"
    case .eyes: return "Nhắm mắt nhẹ nhàng"
    case .rest:
      if guidedShort && left > 20 { return "Chớp mắt nhẹ nhàng" }
      return kind == .short ? "Nhìn ra xa" : kind.title
    }
  }
  var time: String { clock(left) }
  var label: String {
    if !prefs.label { return "" }
    let position = prefs.showCycle ? (cycle.map { " " + $0.ratio + " ·" } ?? "") : ""
    return position + timerLabel
  }
  private var timerLabel: String {
    if let resumeTime { return " Ⅱ → " + resumeTime }
    if paused { return " Ⅱ " + pausedActivity + cueTime }
    if !online { return " —" }
    if uptime() < doneUntil { return " ✓ Xong" }
    if blinkDue {
      return " Chớp mắt nhẹ"
    }
    if phase == .wait { return " Chờ" }
    if phase == .notice { return " Sắp nghỉ " + time }
    if delayed { return " Hoãn " + time }
    if resting && !showTime { return " Nghỉ" }
    if phase == .midpoint { return " Nghỉ " + time }
    return " " + cueTime
  }
  var progress: Double {
    if phase == .wait { return 1 }
    let tail = resting && kind == .short && testing == 0 ? Double(settings.closed) : 0
    let total = resting && testing == 0 ? Double(settings.seconds(kind)) : span
    return min(1, max(0, 1 - (left + (phase == .rest ? tail : 0)) / max(1, total)))
  }
  var report: String {
    let (work, sessions) = currentTotal
    let total = work + Int(segment * 1000)
    return String(
      format: "Hôm nay  %02d:%02d:%02d   ·   %d phiên đủ", total / 3_600_000, total / 60000 % 60,
      total / 1000 % 60, sessions)
  }
  init(_ store: Files, screenLocked: Bool = false) {
    db = store
    settings = db.schedule()
    ledger = WorkLedger(store)
    breaks = store.loadBreakCounts()
    actions = store.loadActions()
    prefs = db.read("comfort.json") ?? Comfort()
    prefs.volume = min(100, max(10, prefs.volume))
    if !(0...2).contains(prefs.tone) { prefs.tone = 0 }
    if !(0...3).contains(prefs.theme) { prefs.theme = 0 }
    rhythm = db.read("rhythm.json") ?? Rhythm()
    if rhythm.date != day() {
      rhythm = Rhythm()
      db.write("rhythm.json", rhythm)
    } else if !(0...1440).contains(rhythm.minutes) || rhythm.minutes % settings.work != 0 {
      db.preserve("rhythm.json")
      rhythm = Rhythm()
      db.write("rhythm.json", rhythm)
    }
    if !db.exists("comfort.json") { db.write("comfort.json", prefs) }
    if !db.exists("rhythm.json") { db.write("rhythm.json", rhythm) }
    if !db.exists("durations.json") { db.write("durations.json", settings) }
    automatic = db.string("next-mode.txt") != "manual"
    wake = db.string("wake-hint.txt") != "off"
    paused = db.exists("pause.txt")
    events = db.read("detection-log.json") ?? []
    rows = ledger.load()
    byDay = historyTotals(rows)
    retryHistoryImport()
    restoreSession(screenLocked: screenLocked)
    // 4.1.0 could miss the lid sample but still log a display sleep. Only
    // repair a pause that was already in effect at that specific event.
    if paused, events.last(where: { $0.event == "start" })?.detail.hasPrefix("4.1.0 ·") == true,
      let event = events.last(where: { $0.event == NSWorkspace.screensDidSleepNotification.rawValue }),
      let sleptAt = ISO8601DateFormatter().date(from: event.at),
      let modified = try? db.path("pause.txt").resourceValues(forKeys: [.contentModificationDateKey]),
      let pausedAt = modified.contentModificationDate, sleptAt > pausedAt {
      restartCycle(reason: "Tắt màn hình khi tạm dừng ở bản 4.1.0")
    }
  }
  func trace(_ event: String, _ detail: String = "") {
    events.append(
      Event(at: Date().ISO8601Format(), event: event, detail: detail))
    events = Array(events.suffix(80))
    db.write("detection-log.json", events)
  }
  func set(_ p: Phase, _ seconds: Double, remaining: Double? = nil) {
    if p != .work { closeQuick() }
    phase = p
    if p != .midpoint { previousDayMidpoint = false }
    span = seconds
    left = remaining ?? seconds
    last = uptime()
    if p != .eyes {
      hidden = false
      showTime = false
    }
    if testing == 0 {
      if p == .wait {
        db.write("manual-wait.json", ["held": true])
      } else {
        db.remove("manual-wait.json")
      }
    }
    snapshot()
    objectWillChange.send()
  }
  func startNext() {
    guard phase == .wait && !paused && online && testing == 0 else { return }
    closeQuick()
    doneUntil = 0
    work()
  }
  func work(remaining: Double? = nil) {
    pendingMinutes = nil
    delayed = false
    set(.work, testing > 0 ? 5 : Double(settings.work * 60), remaining: remaining)
  }
  func resumeMidpoint(completed: Bool) {
    guard phase == .midpoint else { return }
    if completed {
      recordMidpoint()
      play(false)
    } else {
      recordAction(.skipped)
      stopSound()
    }
    // Commit the real remainder once. An interrupted write must never
    // leave a fresh full slot on disk in place of the second half.
    work(remaining: previousDayMidpoint ? nil : settings.halfWork)
  }
  func row(_ reason: String) -> Row? {
    guard let a = active, segment >= 0.001 else { return nil }
    return Row(start: a, end: a + Int((segment * 1000).rounded()), reason: reason)
  }
  func finishRow(_ reason: String) {
    defer {
      active = nil
      segment = 0
    }
    guard let r = row(reason) else { return }
    rows.append(r)
    if ledger.save(r) { db.remove("active-checkpoint.json") }
    for (key, value) in totals([r]) {
      byDay[key, default: (0, 0)].0 += value.0
      byDay[key, default: (0, 0)].1 += value.1
    }
  }
  func savePause() {
    if paused {
      db.write(
        "pause.txt",
        String(
          normal || phase == .midpoint
            ? max(1, Int((slotRemaining * 1000).rounded(.up))) : settings.work * 60000))
    } else {
      db.remove("pause.txt")
      db.remove("pause-durations.json")
    }
    if paused, let pauseUntil {
      db.write("pause-until.txt", String(pauseUntil))
    } else {
      pauseUntil = nil
      db.remove("pause-until.txt")
    }
    snapshot()
  }

  func pauseFor(_ minutes: Int, now: Int = millis()) {
    guard canTimePause && Self.pauseOptions.contains(minutes) else { return }
    finishRow("Tạm dừng")
    stopSound()
    paused = true
    pauseUntil = now + minutes * 60_000
    last = uptime()
    savePause()
    objectWillChange.send()
  }

  func cancelDeadline() {
    guard paused, pauseUntil != nil else { return }
    pauseUntil = nil
    savePause()
    objectWillChange.send()
  }
  func pause() {
    if testing > 0 { return }
    finishRow("Tạm dừng")
    stopSound()
    paused.toggle()
    pauseUntil = nil
    last = uptime()
    savePause()
    objectWillChange.send()
  }
  func reset() {
    guard canResetSlot else { return }
    beginFreshWork()
  }
  func beginFreshWork() {
    stopSound()
    finishRow("Bắt đầu lại")
    testing = 0
    suspended = nil
    paused = false
    doneUntil = 0
    work()
    savePause()
  }
  func apply(_ schedule: Schedule) -> Bool {
    guard Schedule.parse(schedule.values.map(String.init), midpoint: schedule.midpoint) == schedule,
          db.write("durations.json", schedule) else { return false }
    guard db.write("rhythm.json", Rhythm()) else {
      db.write("durations.json", settings)
      return false
    }
    recordInterruption()
    settings = schedule
    rhythm = Rhythm()
    beginFreshWork()
    return true
  }
  // Unlike restarting a single slot, starting a cycle keeps a user's pause
  // and any resume deadline. It never erases completed work or break counts.
  func restartCycle(reason: String = "Bắt đầu chu kỳ mới") {
    guard testing == 0 else { return }
    recordInterruption()
    stopSound()
    finishRow(reason)
    rhythm = Rhythm()
    db.write("rhythm.json", rhythm)
    db.remove("upgrade-session.json")
    unavailableSince = nil
    doneUntil = 0
    work()
    savePause()
    trace("cycle-reset", reason)
  }
  func availability(
    _ usable: Bool, hard: Bool = false, displayAsleep: Bool = false, darkLock: Bool = false,
    screenLocked: Bool = false, now: Double = uptime()
  ) {
    // Even a very short close can yield only a display sleep followed by
    // lock/unlock, with every lid reading still open. Handle either order.
    let offDuringPause = displayAsleep && !displayWasAsleep && (paused || suspended?.4 == true)
    displayWasAsleep = displayAsleep
    // A confirmed screen lock ends any phase, including the reminder itself.
    // Keep the older, more conservative fallback for inconclusive sensor pairs.
    let lockReset = screenLocked && prefs.resetOnDarkLock
    let possibleClose = darkLock && prefs.resetOnDarkLock && normal && !paused
    // A lid close can emit dark+lock, a closed sample, willSleep and wake.
    // They describe a single absence until the session is usable again.
    let needsReset = (hard || lockReset || offDuringPause || possibleClose) && !resetDuringAbsence
    // A screen lock can arrive first. Still show the greeting for the
    // subsequent lid/sleep event without resetting today's cycle twice.
    if hard && resetDuringAbsence && wake && !paused && normal {
      set(.welcome, Self.welcomeDuration)
    }
    if needsReset || (online && !usable) {
      closeQuick()
      if testing > 0 { restoreTest() }
      if needsReset {
        resetDuringAbsence = true
        let reason = hard ? "Ngủ hoặc gập nắp" : lockReset ? "Khóa màn hình" :
          possibleClose ? "Màn hình tắt khi vắng mặt" : "Tắt màn hình khi tạm dừng"
        restartCycle(reason: reason)
        if wake && !paused && (hard || !lockReset) { set(.welcome, Self.welcomeDuration) }
      } else {
        stopSound()
        finishRow("Màn hình hoặc phiên tạm khóa")
        unavailableSince = now
        snapshot()
      }
      doneUntil = 0
    }
    if usable {
      if resetDuringAbsence {
        resetDuringAbsence = false
        snapshot()
      }
      if phase == .welcome && !wake { work() }
    }
    if online != usable {
      if usable, let since = unavailableSince {
        unavailableSince = nil
        // Brief display/session interruptions freeze the current phase.
        // A longer absence counts as time away, never as work or a completed break.
        if now - since >= 180 && !paused && normal {
          work()
          if wake { set(.welcome, Self.welcomeDuration) }
        }
        snapshot()
      }
      last = now
      online = usable
      objectWillChange.send()
    }
  }
  func test(_ twice: Bool) {
    guard testing == 0, online else { return }
    finishRow("Thử nhắc nghỉ")
    snapshot()
    suspended = (phase, kind, left, span, paused, delayed, hidden, pendingMinutes, showTime)
    testing = twice ? 2 : 1
    paused = false
    work()
  }
  func restoreTest() {
    if let v = suspended {
      (phase, kind, left, span, paused, delayed, hidden, pendingMinutes, showTime) = v
    }
    testing = 0
    suspended = nil
    last = uptime()
    snapshot()
  }
  func rest(_ forced: Kind? = nil) {
    guard online && !paused else { return }
    if forced == nil && (resting || phase == .wait || phase == .midpoint) { return }
    if forced == .lunch && pendingMinutes != nil { return }
    finishRow("Nghỉ ngay")
    if let k = forced {
      pendingMinutes = nil
      kind = k
    } else if phase != .notice && !delayed {
      pendingMinutes = nil
      kind = .short
    }
    delayed = false
    set(.rest, testing > 0 ? 3 : Double(kind == .short ? settings.far : settings.seconds(kind)))
    if prefs.start { play(true) }
  }
  func snooze() {
    guard online && !paused && testing == 0 && phase == .notice else { return }
    finishRow("Hoãn")
    recordAction(.snoozed)
    delayed = true
    set(.work, 300)
  }
  func step(_ now: Double, wall: Int = millis()) {
    // Binary rounding at the exact end of a countdown must not leave
    // a fractional microsecond showing as an extra 00:01.
    // Precision of uptime changes as the machine runs longer. Snap only
    // sub-microsecond differences around whole-second ticks.
    let delta = max(0, now - last)
    let raw = abs(delta - delta.rounded()) < 0.000001 ? delta.rounded() : delta
    let boundary = firstHalf ? left - settings.halfWork : left
    let elapsed = abs(raw - boundary) < 0.000001 ? boundary : raw
    last = now
    if rhythm.date != day() {
      // End a preview before deciding whether the actual workday changed.
      if testing > 0 { restoreTest() }
      if phase == .midpoint { previousDayMidpoint = true }
      finishRow("Sang ngày")
      rhythm = Rhythm()
      db.write("rhythm.json", rhythm)
      byDay = historyTotals(rows)
      if normal {
        restartCycle(reason: "Bắt đầu ngày mới")
        return
      }
      snapshot()
      objectWillChange.send()
    }
    if paused, let pauseUntil, wall >= pauseUntil, online, testing == 0 {
      // Never charge time spent paused, asleep, locked or waiting for a tick.
      paused = false
      savePause()
      objectWillChange.send()
      return
    }
    guard online && !paused && phase != .wait else { return }
    // Stop at the boundary even if the run loop delivered a late tick.
    let midpointDue = firstHalf && elapsed >= left - settings.halfWork
    let charged = midpointDue ? left - settings.halfWork : min(left, elapsed)
    if normal || (delayed && phase == .work && testing == 0) {
      if active == nil {
        active = ledger.availableStart(wall - Int(elapsed * 1000), in: rows)
        saved = now
      }
      segment += charged
      if now - saved >= 15, let r = row("Đang đếm") {
        if db.write("active-checkpoint.json", r) { saved = now }
      }
    }
    if midpointDue {
      finishRow("Nghỉ giữa phiên")
      set(.midpoint, Double(settings.midpoint))
      if prefs.start { play(true) }
      return
    }
    left = max(0, left - elapsed)
    guard left <= 0 else {
      if uptime() - lastSnapshot >= 15 { snapshot() }
      return
    }
    switch phase {
    case .midpoint: resumeMidpoint(completed: true)
    case .welcome: work()
    case .work:
      if normal {
        finishRow("Đủ phiên")
        rhythm.minutes += settings.work
        db.write("rhythm.json", rhythm)
        pendingMinutes = rhythm.minutes
        kind = settings.due(rhythm.minutes)
      } else if testing > 0 {
        kind = .short
      } else {
        finishRow("Hết giờ hoãn")
      }
      set(.notice, testing > 0 ? 3 : Double(settings.notice))
    case .notice: rest()
    case .rest where kind == .short && settings.closed > 0 && testing == 0:
      set(.eyes, Double(settings.closed))
    case .rest, .eyes:
      play(false)
      if testing > 1 {
        testing -= 1
        work()
      } else if testing == 1 {
        restoreTest()
      } else {
        recordBreak()
        pendingMinutes = nil
        doneUntil = uptime() + 6
        if automatic { work() } else { set(.wait, 0) }
      }
    case .wait: break
    }
  }
  func stopSound() {
    audioQueue.async { [self] in
      player?.stop()
      player = nil
    }
  }
  func play(_ start: Bool, sample: Bool = false) {
    guard online && (sample || (prefs.sound && !paused)) else { return }
    stopSound()
    sounds += 1
    if silent { return }
    let name = start ? "Start" : ["Mist", "Wood", "Bell"][prefs.tone]
    let volume = Float(prefs.volume) / 100
    audioQueue.async { [self] in
      do {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else {
          throw CocoaError(.fileNoSuchFile)
        }
        let p = try AVAudioPlayer(contentsOf: url)
        p.volume = volume
        p.delegate = cueCompletion
        guard p.play() else { throw CocoaError(.fileReadUnknown) }
        player = p
        DispatchQueue.main.async { [self] in
          if sample { feedback = "Đã gửi âm thanh tới đầu ra." }
          objectWillChange.send()
        }
      } catch {
        DispatchQueue.main.async { [self] in
          feedback = "Không phát được chuông."
          trace("audio", error.localizedDescription)
          objectWillChange.send()
        }
      }
    }
  }
  func toggleAuto() {
    if db.write("next-mode.txt", automatic ? "manual" : "auto") {
      automatic.toggle()
      if automatic && phase == .wait {
        work()
        savePause()
      }
      objectWillChange.send()
    }
  }
  func toggleWake() {
    if db.write("wake-hint.txt", wake ? "off" : "on") {
      wake.toggle()
      if !wake && phase == .welcome { work() }
      objectWillChange.send()
    }
  }
  func pref<T>(_ key: WritableKeyPath<Comfort, T>) -> Binding<T> {
    Binding(
      get: { self.prefs[keyPath: key] },
      set: { value in
        var p = self.prefs
        p[keyPath: key] = value
        if self.db.write("comfort.json", p) {
          let resize = p.compactPanel != self.prefs.compactPanel
          self.prefs = p
          if resize { self.resizeQuick(p.compactPanel) }
          if !p.sound { self.stopSound() }
        }
        self.objectWillChange.send()
      })
  }
  func flush(_ upgrade: Bool) {
    stopSound()
    if testing > 0 { restoreTest() }
    finishRow("Đóng hoặc cập nhật ứng dụng")
    ledger.retry()
    snapshot()
  }
  func export(_ csv: Bool) {
    let records = rows + [row("Đang đếm")].compactMap { $0 }
    let days = historyTotals(records)
    var lines = [
      "Ngày,Thời gian làm việc,Số phiên đủ,Lượt nghỉ hoàn tất,Ngắn,Vừa,Dài,Trưa,Giữa phiên,Hoãn,Bỏ qua,Gián đoạn"
    ]
    for key in Set(days.keys).union(breaks.days.keys).union(actions.days.keys).sorted().reversed() {
      let (ms, n) = days[key] ?? (0, 0)
      let counts =
        breaks.counts(on: key).map {
          "\($0.total),\($0.short),\($0.medium),\($0.long),\($0.lunch),\($0.midpoint)"
        } ?? ",,,,,"
      lines.append(
        String(
          format: "%@,%02d:%02d:%02d,%d", key, ms / 3_600_000, ms / 60000 % 60, ms / 1000 % 60, n)
          + "," + counts + "," + actions.csv(key))
    }
    if !csv {
      lines +=
        ["", "Chi tiết"]
        + records.reversed().map {
          Date(timeIntervalSince1970: Double($0.start) / 1000).formatted(
            date: .numeric, time: .standard) + "  ·  " + clock(Double($0.end - $0.start) / 1000)
            + "  ·  " + $0.reason
        }
    }
    let file = csv ? "Tong-ket-nghi-mat-theo-ngay.csv" : "Lich-su-lam-viec.txt"
    if db.write(file, "\u{feff}" + lines.joined(separator: "\r\n") + "\r\n") && !silent {
      NSWorkspace.shared.open(db.path(file))
    }
  }
}
extension Model {
  func diagnose() {
    let text =
      [
        title, cycleTitle, settings.profile, nextCue, report, sensor, checked,
        "Lịch " + settings.values.map(String.init).joined(separator: " / "),
        "Chủ đề " + themes[prefs.theme], "Đăng nhập " + (login ? "bật" : "tắt"), db.problem,
      ]
      + events.suffix(20).map { $0.at + " " + $0.event + " " + $0.detail }
    let file = "Kiem-tra-nhan-dien.txt"
    if db.write(file, text.joined(separator: "\n")) && !silent {
      NSWorkspace.shared.open(db.path(file))
    }
  }
}
