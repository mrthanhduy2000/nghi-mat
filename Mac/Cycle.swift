import Foundation

// A cycle groups work slots until the next long break. Medium breaks keep
// their multiples since the last sleep or lid closure, even if the two intervals don't divide evenly.
struct SessionCycle {
  let schedule: Schedule
  let target: Int
  var count: Int { schedule.longer / schedule.work }
  var number: Int { (target / schedule.work - 1) % count + 1 }
  var ratio: String { "\(number)/\(count)" }
  var kinds: [Kind] {
    let base = target - number * schedule.work
    return (1...count).map { schedule.due(base + $0 * schedule.work) }
  }
  var nextLongIn: Int { (count - number) * schedule.work }
}

extension Model {
  var cycle: SessionCycle? {
    guard testing == 0 else { return nil }
    if normal || phase == .midpoint || phase == .welcome || phase == .wait {
      return SessionCycle(schedule: settings, target: rhythm.minutes + settings.work)
    }
    guard let target = pendingMinutes else { return nil }
    return SessionCycle(schedule: settings, target: target)
  }

  var cycleTitle: String {
    guard let cycle else { return testing > 0 ? "Chạy thử" : "Nghỉ chủ động" }
    switch phase {
    case .wait, .welcome: return "Tiếp theo · Phiên " + cycle.ratio
    case .midpoint: return "Phiên " + cycle.ratio
    case .work where !delayed: return "Phiên " + cycle.ratio
    default: return "Sau phiên " + cycle.ratio
    }
  }

  var cycleHint: String {
    guard let cycle else {
      return testing > 0 ? "Không ghi vào lịch sử" : "Giữ nguyên tiến độ hôm nay"
    }
    if cycle.number == cycle.count {
      return normal || phase == .midpoint || phase == .wait || phase == .welcome
        ? "Nghỉ dài sau phiên này" : "Đã hết chu kỳ"
    }
    var minutes = cycle.nextLongIn
    if normal || phase == .midpoint { minutes += Int(ceil(slotRemaining / 60)) }
    if phase == .wait || phase == .welcome { minutes += settings.work }
    return "Còn \(minutes) phút làm việc đến nghỉ dài"
  }

  var blinkDue: Bool {
    guard normal && prefs.blink && settings.work >= 5 && left > 0 else { return false }
    let used = span - left
    // The toast already asks the user to blink. Do not repeat the prompt
    // on the menu bar on resuming the second half.
    if settings.midpoint > 0 && used >= settings.halfWork && used < settings.halfWork + 7 {
      return false
    }
    let interval = prefs.blinkEvery > 0 ? Double(prefs.blinkEvery * 60) : span / 2
    guard interval > 0 && used >= interval else { return false }
    return used.truncatingRemainder(dividingBy: interval) < 7
  }
}
