import Foundation

// The work log predates break tracking. Keep both formats independent so old
// work rows never imply that the user completed the corresponding breaks.
struct BreakCounts: Codable, Equatable {
  var short = 0, medium = 0, long = 0, lunch = 0

  // Nil is a legacy record. Keep the synthesized Codable representation compatible.
  var midway: Int? = nil
  var midpoint: Int { midway ?? 0 }
  mutating func recordMidpoint() { midway = midpoint + 1 }
  mutating func record(_ kind: Kind) {
    switch kind {
    case .short: short += 1
    case .medium: medium += 1
    case .long: long += 1
    case .lunch: lunch += 1
    }
  }
  var total: Int { short + medium + long + lunch + midpoint }
  var valid: Bool {
    [short, medium, long, lunch, midpoint].allSatisfy { (0...86_400).contains($0) }
  }
}

struct BreakLog: Codable {
  var since = day()
  var days = [String: BreakCounts]()

  var sinceDisplay: String {
    since.split(separator: "-").reversed().joined(separator: "/")
  }

  func counts(on key: String) -> BreakCounts? {
    if let counts = days[key] { return counts.valid ? counts : nil }
    return key >= since ? BreakCounts() : nil
  }

  mutating func record(_ kind: Kind, on key: String) {
    var counts = self.counts(on: key) ?? BreakCounts()
    counts.record(kind)
    days[key] = counts
  }
}

func duration(_ ms: Int) -> String {
  let s = max(0, ms / 1000)
  if s >= 3600 { return "\(s / 3600) giờ \(s / 60 % 60) phút" }
  if s >= 60 { return "\(s / 60) phút" }
  return "\(s) giây"
}

struct DayStats: Identifiable {
  let date: Date, id: String, workMS: Int, sessions: Int, breaks: BreakCounts?
  var actions: ActionCounts?

  var shortDate: String {
    let c = workCalendar.dateComponents([.day, .month], from: date)
    return String(format: "%02d/%02d", c.day!, c.month!)
  }
  var weekday: String {
    let w = workCalendar.component(.weekday, from: date)
    return w == 1 ? "CN" : "T\(w)"
  }
  var workClock: String {
    let s = workMS / 1000
    return String(format: "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
  }
}

// Only the last bucket changes as the timer advances. A schedule, date,
// import or phase change rebuilds the full history in the parent view.
func updatingLastPeriod(_ base: [DayStats], change: Int) -> [DayStats] {
  guard change != 0, let last = base.last else { return base }
  var result = base
  result[base.count - 1] = DayStats(date: last.date, id: last.id,
    workMS: max(0, last.workMS + change), sessions: last.sessions,
    breaks: last.breaks, actions: last.actions)
  return result
}

extension Model {
  var liveWorkMS: Int { currentTotal.0 + Int(segment * 1000) }

  func history(days count: Int, ending end: Date = Date()) -> [DayStats] {
    let calendar = workCalendar
    let lastDay = calendar.startOfDay(for: end)
    let today = day()
    return (0..<count).reversed().compactMap { offset in
      guard let date = calendar.date(byAdding: .day, value: -offset, to: lastDay) else {
        return nil
      }
      let key = day(date)
      let (work, sessions) = byDay[key] ?? (0, 0)
      let live = key == today ? Int(segment * 1000) : 0
      return DayStats(
        date: date, id: key, workMS: work + live, sessions: sessions,
        breaks: breaks.counts(on: key), actions: actions.counts(on: key))
    }
  }

  func recordMidpoint() {
    let key = day()
    var counts = breaks.counts(on: key) ?? BreakCounts()
    counts.recordMidpoint()
    breaks.days[key] = counts
    saveCompletion()
  }
  func recordBreak() {
    breaks.record(kind, on: day())
    saveCompletion()
  }
}
