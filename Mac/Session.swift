import Foundation

// The legacy pause.txt only stores work time. Keep it for downgrades, but
// use one atomic, versioned record for every state in the running timer.
struct SavedSession: Codable {
  let schedule: Schedule
  var countdown: Transfer
  let rhythm: Rhythm
  let paused: Bool
  let deadline: Int?
  let suspendOffset: Double
  let uptimeAtSave: Double
  // Optional to keep every 5.0.0 session readable.
  var heldSince: Double?
  var minimized: Bool?
  var showingClock: Bool?
  var previousDayMidpoint: Bool?
  var resetDuringAbsence: Bool?
}

private let primarySession = "session-v5.json"
private let pendingSession = "pending-session-v5.json"

private extension Files {
  func readClock(_ name: String) -> SavedSession? {
    guard exists(name) else { return nil }
    guard (try? path(name).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
      problem = "Không đọc được " + name
      return nil
    }
    return read(name)
  }
  func writeClock(_ value: SavedSession) -> Bool {
    if write(primarySession, value) {
      if exists(pendingSession),
         (try? path(pendingSession).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
        remove(pendingSession)
      }
      return true
    }
    // Save the entire state, including a snoozed long break, when replacing
    // the usual filename fails. Never claim success from the text file alone.
    return write(pendingSession, value)
  }
}

extension Model {
  func snapshot() {
    guard !loadingSession, testing == 0 else { return }
    let timer = Transfer(at: millis(), remaining: max(1, Int((left * 1000).rounded(.up))),
                         phase: phase, kind: kind, delayed: delayed, pendingMinutes: pendingMinutes)
    let saved = SavedSession(schedule: settings, countdown: timer, rhythm: rhythm,
                             paused: paused, deadline: pauseUntil, suspendOffset: suspendSeconds(),
                             uptimeAtSave: uptime(), heldSince: unavailableSince,
                             minimized: hidden, showingClock: showTime,
                             previousDayMidpoint: previousDayMidpoint,
                             resetDuringAbsence: resetDuringAbsence)
    if db.writeClock(saved) { lastSnapshot = uptime() }
  }

  private func resume(_ t: Transfer, at time: Int) -> Bool {
    guard let restored = t.restore(settings, now: time) else { return false }
    kind = t.kind
    if let target = t.pendingMinutes, (1...1560).contains(target), target % settings.work == 0,
       settings.due(target) == kind {
      pendingMinutes = target
    } else if t.phase == .notice || t.delayed == true, rhythm.minutes > 0,
              settings.due(rhythm.minutes) == kind {
      pendingMinutes = rhythm.minutes
    }
    switch restored.0 {
    case .work:
      if t.phase == .midpoint {
        recordMidpoint()
        if previousDayMidpoint { work(); return true }
      }
      delayed = t.delayed == true
      if delayed { span = 300 }
      left = restored.1
    case .wait:
      recordBreak()
      pendingMinutes = nil
      if !automatic { set(.wait, 0) }
    case .midpoint:
      set(.midpoint, Double(settings.midpoint))
      left = restored.1
    case .rest:
      set(.rest, Double(kind == .short ? settings.far : settings.seconds(kind)))
      left = restored.1
    case .eyes:
      set(.eyes, Double(settings.closed))
      left = restored.1
    case .notice:
      set(.notice, Double(settings.notice))
      left = restored.1
    default: return false
    }
    return true
  }

  // The v4 installer preserves rhythm.json's mtime, written at the last
  // completed slot or reset. Only repair a lock *after* that boundary, before
  // an obsolete transferred break can be counted by resume().
  private func missedLegacyLock(now: Int) -> Bool {
    guard prefs.resetOnDarkLock, rhythm.minutes > 0,
          let event = events.last(where: {
            $0.event == "com.apple.screenIsLocked" || $0.event == "cycle-reset"
          }), event.event == "com.apple.screenIsLocked",
          let lock = ISO8601DateFormatter().date(from: event.at),
          day(lock) == rhythm.date, lock.timeIntervalSince1970 * 1000 <= Double(now),
          let stamp = try? db.path("rhythm.json").resourceValues(forKeys: [.contentModificationDateKey]),
          let boundary = stamp.contentModificationDate else { return false }
    return lock > boundary
  }

  func restoreSession(now: Int = millis(), screenLocked: Bool = false) {
    let legacy: Transfer? = db.read("upgrade-session.json")
    let main = db.readClock(primarySession)
    let pending = db.readClock(pendingSession)
    let recovering = pending.map { $0.countdown.at >= (main?.countdown.at ?? 0) &&
      $0.schedule == settings && $0.countdown.at <= now + 1000 } ?? false
    let saved = recovering ? pending : main
    // Consume a confirmed startup lock before the very first screen poll.
    // A break must not be credited for time the screen was already locked.
    let resetForLock = screenLocked && prefs.resetOnDarkLock
    defer {
      if resetForLock { availability(false, screenLocked: true) }
      loadingSession = false
      snapshot()
      if lastSnapshot > 0 { db.remove("upgrade-session.json") }
    }
    span = Double(settings.work * 60)
    left = span
    if saved == nil, legacy != nil || paused || db.exists("manual-wait.json"),
       missedLegacyLock(now: now) {
      if paused, let deadline = Int(db.string("pause-until.txt") ?? "") {
        if deadline > now && deadline <= now + 3_600_000 { pauseUntil = deadline }
        else { paused = false }
      }
      resetDuringAbsence = resetForLock
      restartCycle(reason: "Khóa màn hình trước khi cập nhật")
      return
    }
    if !paused, var t = legacy {
      if resetForLock { t.at = now }
      if resume(t, at: now) { return }
    }
    if let s = saved, s.schedule == settings, s.countdown.at > 0,
       s.countdown.at <= now + 1000, (0...1560).contains(s.rhythm.minutes),
       s.rhythm.minutes % settings.work == 0 {
      var t = s.countdown
      let age = max(0, now - t.at)
      let crossedDay = s.rhythm.date != day()
      let slept = suspendSeconds() - s.suspendOffset > 0.15 || uptime() + 1 < s.uptimeAtSave
      paused = s.paused
      // The text deadline is also used by the older installer and may
      // have expired between writing the snapshot and restarting.
      let oldDeadline = recovering ? nil : Int(db.string("pause-until.txt") ?? "")
      if paused, let deadline = oldDeadline ?? s.deadline {
        if deadline > now && deadline <= now + 3_600_000 { pauseUntil = deadline }
        else { paused = false }
      }
      if slept || age > 86_400_000 || (crossedDay && t.phase == .work && t.delayed != true) {
        resetDuringAbsence = resetForLock
        restartCycle(reason: slept ? "Máy đã ngủ khi ứng dụng đóng" : "Bắt đầu ngày mới")
        if wake && !paused { set(.welcome, Self.welcomeDuration) }
        return
      }
      // A snapshot and its timer travel together. Do not combine a break
      // from yesterday with an unrelated legacy progress file from today.
      rhythm = crossedDay ? Rhythm() : s.rhythm
      resetDuringAbsence = s.resetDuringAbsence == true
      if crossedDay { db.write("rhythm.json", rhythm) }
      if let held = s.heldSince, held >= 0 && held <= uptime() { unavailableSince = held }
      previousDayMidpoint = t.phase == .midpoint && (crossedDay || s.previousDayMidpoint == true)
      if t.phase == .wait {
        if !automatic {
          set(.wait, 0)
          hidden = s.minimized == true
        }
        savePause()
        return
      }
      // Rest clocks run while away, work/notice/snooze and paused clocks do not.
      let liveRest = !resetForLock && !s.paused && s.heldSince == nil
        && [.midpoint, .rest, .eyes].contains(t.phase)
      t.at = liveRest ? min(now,t.at) : now
      if resume(t, at: now) {
        if resting || phase == .midpoint {
          hidden = s.minimized == true
          showTime = resting && s.showingClock == true
        }
        savePause()
        return
      }
      if t.phase == .welcome && wake && (1...5000).contains(t.remaining) {
        set(.welcome, Self.welcomeDuration)
        // Keep a paused legacy five-second greeting, capped at the new duration.
        left = min(Self.welcomeDuration, Double(t.remaining) / 1000)
        savePause()
        return
      }
    }
    let wait: [String: Bool]? = db.read("manual-wait.json")
    if wait?["held"] == true && !automatic {
      set(.wait, 0)
    } else if paused {
      if let n = Int(db.string("pause.txt") ?? ""), n > 0 && n <= settings.work * 60_000 {
        left = Double(n) / 1000
      }
      if let deadline = Int(db.string("pause-until.txt") ?? "") {
        if deadline > now && deadline <= now + 3_600_000 { pauseUntil = deadline }
        else { paused = false; savePause() }
      }
    } else if wake { set(.welcome, Self.welcomeDuration) }
  }

  var canResetSlot: Bool { normal && online }
  var guidedShort: Bool {
    phase == .rest && kind == .short && testing == 0 && settings.closed == 0 && settings.far == 30
  }
  var pausedActivity: String {
    if delayed { return "Hoãn " }
    if resting || phase == .midpoint { return "Nghỉ " }
    if phase == .notice { return "Sắp nghỉ " }
    return ""
  }
  var lastReset: (Date, String)? {
    guard let e = events.last(where: { $0.event == "cycle-reset" }),
          let stamp = ISO8601DateFormatter().date(from: e.at) else { return nil }
    return (stamp, e.detail)
  }
  var resetNote: String? {
    guard rhythm.minutes == 0, normal, let (stamp, reason) = lastReset,
      (0..<600).contains(Date().timeIntervalSince(stamp)) else { return nil }
    return "Về 1/\(settings.longer / settings.work) · " + reason
  }
}

extension Model {
  // The status file is sampled during active work, but a frozen timer may
  // change through an action while paused. Publish such changes immediately.
  var statusCountdown: String {
    if phase == .wait { return "Chờ bắt đầu phiên mới" }
    if let resumeTime { return "Tạm dừng đến " + resumeTime + " · Khi tiếp tục còn " + cueTime }
    return "Còn " + cueTime
  }
  func statusKey(_ state: String) -> String {
    let frozen = paused || !online || phase == .wait
    return frozen ? state + "\n" + report + "\n" + cueTime : state
  }
}
