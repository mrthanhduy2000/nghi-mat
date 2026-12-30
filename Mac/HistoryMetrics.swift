import Foundation

// These counts start with v5. Neither old work rows nor snoozing a reminder
// proves that a break has actually been skipped or completed.
enum BreakAction { case snoozed, skipped, interrupted, completed }
struct ActionCounts: Codable, Equatable {
  var snoozed = 0, skipped = 0
  var interrupted: Int?, completed: Int?
  var valid: Bool {
    [snoozed, skipped, interrupted ?? 0, completed ?? 0].allSatisfy { (0...86400).contains($0) }
  }
  var attempts: Int { (completed ?? 0) + skipped + (interrupted ?? 0) }
  var completion: String {
    guard attempts > 0 && completed != nil else { return "—" }
    let percent = Double(completed ?? 0) * 100 / Double(attempts)
    return "\(Int(percent.rounded()))%"
  }
  mutating func increment(_ action: BreakAction) {
    switch action {
    case .snoozed: snoozed += 1
    case .skipped: skipped += 1
    case .interrupted: interrupted = (interrupted ?? 0) + 1
    case .completed: completed = (completed ?? 0) + 1
    }
  }
  mutating func add(_ other: ActionCounts) {
    snoozed += other.snoozed
    skipped += other.skipped
    interrupted = (interrupted ?? 0) + (other.interrupted ?? 0)
    if let n = other.completed { completed = (completed ?? 0) + n }
  }
  mutating func merge(_ other: ActionCounts) {
    snoozed = max(snoozed, other.snoozed)
    skipped = max(skipped, other.skipped)
    interrupted = max(interrupted ?? 0, other.interrupted ?? 0)
    if let n = other.completed { completed = max(completed ?? 0, n) }
  }
}

struct ActionLog: Codable {
  var since = day()
  var days = [String: ActionCounts]()
  func counts(on key: String) -> ActionCounts? {
    days[key] ?? (key >= since ? ActionCounts(completed: 0) : nil)
  }
  func csv(_ key: String) -> String {
    guard let counts = counts(on: key) else { return ",," }
    return "\(counts.snoozed),\(counts.skipped),\(counts.interrupted ?? 0)"
  }
  mutating func merge(_ other: ActionLog) {
    since = min(since, other.since)
    for (key, value) in other.days { days[key, default: ActionCounts()].merge(value) }
  }
  var valid: Bool {
    validDay(since) && days.allSatisfy { validDay($0.key) && $0.value.valid }
  }
}

private func validDay(_ key: String) -> Bool {
  let parts = key.split(separator: "-").compactMap { Int($0) }
  guard key.utf8.count == 10 && parts.count == 3 && (1...9999).contains(parts[0]),
    (1...12).contains(parts[1]), (1...31).contains(parts[2]),
    String(format: "%04d-%02d-%02d", parts[0],parts[1],parts[2]) == key else { return false }
  let date = DateComponents(calendar: Calendar(identifier: .gregorian), year: parts[0],
                            month: parts[1], day: parts[2])
  return date.isValidDate
}

extension BreakLog {
  var valid: Bool {
    validDay(since) && days.allSatisfy { validDay($0.key) && $0.value.valid }
  }
  mutating func merge(_ other: BreakLog) {
    since = min(since, other.since)
    for (key, b) in other.days {
      var a = days[key] ?? BreakCounts()
      a.short = max(a.short, b.short)
      a.medium = max(a.medium, b.medium)
      a.long = max(a.long, b.long)
      a.lunch = max(a.lunch, b.lunch)
      if b.midway != nil { a.midway = max(a.midpoint, b.midpoint) }
      days[key] = a
    }
  }
}

// Decode dates separately so a malformed day in a local file cannot mask
// years of valid counters. Imports continue to require a fully valid log.
private struct PartialCounts<Item: Decodable>: Decodable {
  private struct Entry: Decodable {
    let value: Item?
    init(from decoder: Decoder) { value = try? Item(from: decoder) }
  }
  let since: String?
  private let days: [String: Entry]
  func retained(_ valid: (Item) -> Bool) -> [String: Item] {
    days.compactMapValues(\.value).filter { validDay($0.key) && valid($0.value) }
  }
}

extension Files {
  private func loadCounts<T: Codable>(_ name: String, fallback: T, valid: (T) -> Bool,
                                      recover: (Data) -> T?,
                                      merge: (inout T, T) -> Void) -> T {
    var result = fallback
    var changed = !exists(name)
    for file in [name, "pending-" + name] where exists(file) {
      guard let data = try? Data(contentsOf: path(file)) else {
        problem = "Không đọc được \(file). Đã giữ nguyên tệp."
        continue
      }
      let record: T
      if let log = try? JSONDecoder().decode(T.self, from: data), valid(log) {
        record = log
      } else {
        do { try preserveHistory(data, named: file) } catch {
          problem = "Chưa sao lưu được \(file). Đã giữ nguyên tệp."
          continue
        }
        record = recover(data) ?? fallback
        problem = "Đã giữ nguyên bản lỗi của \(file) và khôi phục các ngày đọc được."
        changed = true
      }
      if file == name { result = record }
      else { merge(&result, record); changed = true }
    }
    if changed { saveCounts(name, result) }
    return result
  }
  func loadBreakCounts() -> BreakLog {
    loadCounts("break-counts.json", fallback: BreakLog(), valid: { $0.valid }, recover: { data in
      guard let log = try? JSONDecoder().decode(PartialCounts<BreakCounts>.self, from: data)
      else { return nil }
      let days = log.retained { $0.valid }
      return BreakLog(since: log.since.flatMap { validDay($0) ? $0 : nil } ?? days.keys.min() ?? day(),
                      days: days)
    }) { $0.merge($1) }
  }
  func loadActions() -> ActionLog {
    loadCounts("break-actions.json", fallback: ActionLog(), valid: { $0.valid }, recover: { data in
      guard let log = try? JSONDecoder().decode(PartialCounts<ActionCounts>.self, from: data)
      else { return nil }
      let days = log.retained { $0.valid }
      return ActionLog(since: log.since.flatMap { validDay($0) ? $0 : nil } ?? days.keys.min() ?? day(),
                       days: days)
    }) { $0.merge($1) }
  }
  @discardableResult func saveCounts<T: Codable>(_ name: String, _ log: T) -> Bool {
    let pending = "pending-" + name
    if write(name, log) {
      if (try? path(pending).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
        remove(pending)
      }
      return true
    }
    return write(pending, log)
  }
}

extension Model {
  func saveCompletion() {
    db.saveCounts("break-counts.json", breaks)
    recordAction(.completed)
  }
  func recordAction(_ action: BreakAction) {
    guard testing == 0 else { return }
    let key = day()
    var item = actions.days[key] ?? ActionCounts(completed: 0)
    item.increment(action)
    actions.days[key] = item
    db.saveCounts("break-actions.json", actions)
  }
  func recordInterruption() {
    guard phase == .notice || phase == .midpoint || resting || delayed else { return }
    recordAction(.interrupted)
  }

  // Group the current partial calendar month and preceding months. This
  // avoids plotting hundreds of unreadable one-pixel daily bars.
  func history(months count: Int, ending end: Date = Date()) -> [DayStats] {
    let calendar = workCalendar
    guard let start = calendar.dateInterval(of: .month, for: end)?.start, count > 0,
      let first = calendar.date(byAdding: .month, value: 1 - count, to: start),
      let span = calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: end)).day
    else { return [] }
    let groups = Dictionary(grouping: history(days: span + 1, ending: end)) { String($0.id.prefix(7)) }
    return groups.keys.sorted().compactMap { key in
      guard let samples = groups[key], let first = samples.first else { return nil }
      var work = 0, sessions = 0, rests: BreakCounts?, events: ActionCounts?
      for sample in samples {
        work += sample.workMS
        sessions += sample.sessions
        if let b = sample.breaks {
          var value = rests ?? BreakCounts()
          value.short += b.short
          value.medium += b.medium
          value.long += b.long
          value.lunch += b.lunch
          value.midway = value.midpoint + b.midpoint
          rests = value
        }
        if let a = sample.actions {
          var value = events ?? ActionCounts()
          value.add(a)
          events = value
        }
      }
      return DayStats(date: first.date, id: key, workMS: work, sessions: sessions,
                      breaks: rests, actions: events)
    }
  }
}
