import Foundation

// Both apps use Gregorian local dates in the portable archive. The user's
// display calendar (e.g. Buddhist) must never change database keys.
let workCalendar: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.locale = Locale(identifier: "en_US_POSIX")
  calendar.timeZone = .autoupdatingCurrent
  return calendar
}()

func day(_ date: Date = Date()) -> String {
  let c = workCalendar.dateComponents([.year, .month, .day], from: date)
  return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}
func millis() -> Int { Int(Date().timeIntervalSince1970 * 1000) }
func uptime() -> Double { ProcessInfo.processInfo.systemUptime }
func clock(_ seconds: Double) -> String {
  let n = Int(ceil(max(0, seconds)))
  return String(format: "%02d:%02d", n / 60, n % 60)
}
func shade(_ hour: Double, brightness: Double? = nil) -> Double {
  let t = min(1, max(0, (8 - hour) / 2, (hour - 17) / 2))
  return t + (1 - t) * 0.72 * max(0, min(1, (55 - (brightness ?? 55)) / 55))
}

struct Schedule: Codable, Equatable {
  var work = 20, far = 30, medium = 60, mediumMin = 5, longer = 120, longMin = 15, notice = 10,
    closed = 0, midpoint = 0
  static let recovery = Schedule(midpoint: 20)
  static let standard = Schedule()
  static let dryEyes = Schedule(work: 15, far: 45, medium: 45, longer: 90, midpoint: 20)
  var halfWork: Double { Double(work * 30) }
  var profile: String {
    switch self {
    case .recovery: return "Đang phục hồi"
    case .standard: return "Bình thường"
    case .dryEyes: return "Khô mắt nhiều"
    default: return "Tùy chỉnh"
    }
  }
  var values: [Int] { [work, far + closed, medium, mediumMin, longer, longMin, notice, closed] }
  static let names = [
    "Phiên làm việc (phút)", "Tổng nghỉ ngắn (giây)", "Mốc nghỉ vừa (phút)", "Nghỉ vừa (phút)",
    "Mốc nghỉ dài (phút)", "Nghỉ dài (phút)", "Báo trước (giây)", "Nhắm mắt trong nghỉ ngắn (giây)",
  ]
  static let bounds = [1...120, 1...600, 1...720, 1...60, 1...960, 1...90, 1...60, 0...300]
  static func error(_ input: [String]) -> (Int, String)? {
    guard input.count == bounds.count else { return (0, "Cần đủ 8 ô thời lượng") }
    var v = [Int]()
    for (i, s) in input.enumerated() {
      let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
      let b = bounds[i]
      guard (1...3).contains(t.utf8.count), t.utf8.allSatisfy({ (48...57).contains($0) }),
        let n = Int(t), b.contains(n)
      else { return (i, "Nhập số nguyên \(b.lowerBound)–\(b.upperBound)") }
      v.append(n)
    }
    if v[7] >= v[1] { return (7, "Cần còn thời gian nhìn xa") }
    if v[2] <= v[0] || v[2] % v[0] != 0 { return (2, "Phải lớn hơn và chia hết cho phiên") }
    if v[4] <= v[2] || v[4] % v[0] != 0 { return (4, "Cần lớn hơn mốc vừa và chia hết cho phiên") }
    if v[3] * 60 <= v[1] { return (3, "Phải dài hơn nghỉ ngắn") }
    if v[5] <= v[3] { return (5, "Phải dài hơn nghỉ vừa") }
    return nil
  }
  static func parse(_ input: [String], midpoint: Int = 0) -> Schedule? {
    guard midpoint == 0 || midpoint == 20 else { return nil }
    guard input.count == 8, error(input) == nil else { return nil }
    let n = input.map { Int($0.trimmingCharacters(in: .whitespacesAndNewlines))! }
    return Schedule(
      work: n[0], far: n[1] - n[7], medium: n[2], mediumMin: n[3], longer: n[4], longMin: n[5],
      notice: n[6], closed: n[7], midpoint: midpoint)
  }
  static func load(_ d: [String: Any]) -> Schedule {
    func read(_ key: String, _ i: Int, _ fallback: Int) -> Int {
      guard let raw = d[key], let n = Int(String(describing: raw)), bounds[i].contains(n) else {
        return fallback
      }
      return n
    }
    let w = read("work", 0, 20)
    let f = read("far", 1, 30)
    let c = min(600 - f, read("closed", 7, 0))
    var m = read("medium", 2, 60)
    var l = read("longer", 4, 120)
    if m <= w || m % w != 0 { m = max(2, 60 / w) * w }
    if l <= m || l % w != 0 { l = max(m + w, 120 / w * w) }
    var a = read("mediumMin", 3, 5)
    var b = read("longMin", 5, 15)
    if a * 60 <= f + c { a = (f + c) / 60 + 1 }
    if b <= a { b = a + 1 }
    return Schedule(
      work: w, far: f, medium: m, mediumMin: a, longer: l, longMin: b,
      notice: read("notice", 6, d["work"] != nil && d["notice"] == nil ? 3 : 10), closed: c,
      midpoint: (d["midpoint"] as? Int) == 20 ? 20 : 0)
  }
  func due(_ minutes: Int) -> Kind {
    minutes % longer == 0 ? .long : minutes % medium == 0 ? .medium : .short
  }
  func seconds(_ k: Kind) -> Int { [far + closed, mediumMin * 60, longMin * 60, 1500][k.rawValue] }
}
enum Kind: Int, Codable {
  case short, medium, long, lunch
  var title: String { ["Nghỉ ngắn", "Nghỉ vừa", "Nghỉ dài", "Nghỉ trưa"][rawValue] }
  var hint: String {
    [
      "Nhìn một vật thật cách khoảng 6 m. Chớp mắt nhẹ nhàng.", "Đứng dậy và đi lại một chút.",
      "Rời màn hình và thư giãn.", "Nghỉ ngơi hoặc chợp mắt một lát.",
    ][rawValue]
  }
}
enum Phase: Int, Codable {
  case welcome = -3
  case notice = -1
  case rest = 0
  case eyes = 1
  case work = 3
  case wait = 4
  case midpoint = 5
}
struct Rhythm: Codable { var date = day(), minutes = 0 }
struct Transfer: Codable {
  var at: Int, remaining: Int, phase: Phase, kind: Kind
  var delayed: Bool? = nil  // Absent in 3.1.
  var pendingMinutes: Int? = nil  // Present only for an earned break.
  func restore(_ s: Schedule, now: Int) -> (Phase, Double)? {
    // Legacy transfers have no schedule fingerprint. Reject stale work,
    // but a slow updater must not discard a break still in progress.
    let ttl = phase == .work && delayed != true ? 60_000 : 86_400_000
    guard at > 0, now >= at, now - at < ttl, remaining > 0 else { return nil }
    var ms = remaining
    switch phase {
    case .work:
      let limit = delayed == true ? 300_000 : s.work * 60_000
      return ms <= limit ? (.work, Double(ms) / 1000) : nil
    case .midpoint:
      guard s.midpoint > 0, ms <= s.midpoint * 1000 else { return nil }
      ms -= now - at
      // An update may outlast the cue. Never turn it into a completed work slot.
      return ms > 0 ? (.midpoint, Double(ms) / 1000) : (.work, s.halfWork)
    case .notice:
      return ms <= s.notice * 1000 ? (.notice, Double(ms) / 1000) : nil
    case .rest:
      let tail = kind == .short ? s.closed * 1000 : 0
      guard ms <= s.seconds(kind) * 1000 - tail else { return nil }
      ms -= now - at
      if ms <= 0 { return ms + tail > 0 ? (.eyes, Double(ms + tail) / 1000) : (.wait, 0) }
    case .eyes:
      guard kind == .short, ms <= s.closed * 1000 else { return nil }
      ms -= now - at
    default: return nil
    }
    return ms > 0 ? (phase, Double(ms) / 1000) : (.wait, 0)
  }
}
struct Gate {
  var closed: Bool?, opening: Double?, lastSample: Double?, woke: Double?
  mutating func sample(_ value: Bool?, at t: Double, builtin: Bool) {
    if let v = value {
      lastSample = t
      if v {
        closed = true
        opening = nil
      } else if closed == true {
        if opening == nil { opening = t }
      } else {
        closed = false
      }
    }
    if let since = opening, t - since >= 0.2 {
      closed = false
      opening = nil
    }
    if let w = woke, t - w >= 12, (lastSample ?? -1) < w, builtin, closed == true { closed = nil }
  }
}
struct Row: Codable {
  var start: Int, end: Int, reason: String
  var valid: Bool {
    start > 0 && end > start && end < 8_640_000_000_000_000 && end - start <= 86_400_000
  }
  var complete: Bool { reason == "Đủ phiên" || reason == "Đủ phiên 20 phút" }
}
func totals(_ rows: [Row]) -> [String: (Int, Int)] {
  var out = [String: (Int, Int)]()
  for r in rows where r.valid {
    var a = r.start
    while a < r.end {
      let date = Date(timeIntervalSince1970: Double(a) / 1000)
      guard let boundary = workCalendar.dateInterval(of: .day, for: date)?.end else { break }
      let b = min(r.end, Int(boundary.timeIntervalSince1970 * 1000))
      guard b > a else { break }
      out[day(date), default: (0, 0)].0 += b - a
      a = b
    }
    if r.complete {
      // Work segments use [start, end). A midnight finish belongs to yesterday.
      out[day(Date(timeIntervalSince1970: Double(r.end - 1) / 1000)), default: (0, 0)].1 += 1
    }
  }
  return out
}
final class Files {
  let root: URL
  var problem = ""
  init(_ url: URL) { root = url }
  func path(_ name: String) -> URL { root.appendingPathComponent(name) }
  func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: path(name).path) }
  func string(_ name: String) -> String? {
    try? String(contentsOf: path(name), encoding: .utf8).trimmingCharacters(
      in: .whitespacesAndNewlines)
  }
  func preserve(_ name: String) {
    problem = "Không đọc được \(name)"
    do {
      try FileManager.default.copyItem(at: path(name), to: path(name + ".bak-" + UUID().uuidString))
    } catch { problem = error.localizedDescription }
  }
  func read<T: Decodable>(_ name: String) -> T? {
    guard exists(name) else { return nil }
    do { return try JSONDecoder().decode(T.self, from: Data(contentsOf: path(name))) } catch {
      preserve(name)
      return nil
    }
  }
  func schedule() -> Schedule {
    guard exists("durations.json") else { return .recovery }
    guard let data = try? Data(contentsOf: path("durations.json")),
      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else {
      preserve("durations.json")
      return .recovery
    }
    let loaded = Schedule.load(obj)
    // Migrate only the exact previous factory schedule. A user's explicit
    // choice of Standard includes midpoint=0 and survives future upgrades.
    if obj["midpoint"] == nil && loaded == .standard && obj["work"] as? Int == 20
      && obj["medium"] as? Int == 60 && obj["longer"] as? Int == 120
      && obj["notice"] as? Int == 10 && obj["far"] as? Int == 30
      && obj["mediumMin"] as? Int == 5 && obj["longMin"] as? Int == 15
      && obj["closed"] as? Int == 0
    {
      if write("durations.json", Schedule.recovery) { return .recovery }
    }
    return loaded
  }
  @discardableResult func write<T: Encodable>(_ name: String, _ value: T) -> Bool {
    do {
      let bytes = try (value as? String).map { Data($0.utf8) } ?? JSONEncoder().encode(value)
      try bytes.write(to: path(name), options: .atomic)
      return true
    } catch {
      problem = "\(name) — \(error.localizedDescription)"
      return false
    }
  }
  func remove(_ name: String) {
    if exists(name) {
      do { try FileManager.default.removeItem(at: path(name)) } catch {
        problem = error.localizedDescription
      }
    }
  }
}

// The continuous clock includes suspend time, whereas mach_absolute_time excludes it.
// Comparing their offset avoids treating a wall clock correction as a sleep.
func suspendSeconds() -> Double {
  var info = mach_timebase_info_data_t()
  mach_timebase_info(&info)
  let active = mach_absolute_time()
  return Double(mach_continuous_time() - active) * Double(info.numer) / Double(info.denom) / 1e9
}

struct WakeGuard {
  var gate = Gate()
  var sleeping = false
  var waiting = false
  var stableSince: Double?
  var lastSleepOffset = suspendSeconds()
  var lastWake: Double?
  mutating func sleep() {
    sleeping = true
    waiting = true
    stableSince = nil
    gate.opening = nil
  }
  @discardableResult mutating func wake(_ now: Double, offset: Double) -> Bool {
    guard
      sleeping || offset - lastSleepOffset > 0.15 || lastWake == nil || now - (lastWake ?? 0) > 12
    else { return false }
    lastSleepOffset = offset
    lastWake = now
    sleeping = false
    stableSince = nil
    waiting = true
    gate.woke = now
    gate.opening = nil
    gate.lastSample = nil
    // Invalidate an open sample from before sleep. Only a new reading or
    // a lit internal display after the grace period can confirm reopening.
    if gate.closed == false { gate.closed = nil }
    return true
  }
  mutating func evaluate(
    at t: Double, lid: Bool?, screen: Bool, session: Bool, builtin: Bool, userActive: Bool?
  ) -> Bool {
    guard !sleeping else { return false }
    let ready = screen && session && (!waiting || userActive != false)
    gate.sample(lid, at: t, builtin: ready && builtin)
    let fallback = builtin && (gate.woke.map { t - $0 >= 12 } ?? true)
    let open = gate.closed == false || (gate.closed == nil && fallback)
    guard ready && open else {
      stableSince = nil
      if gate.closed == true || !screen || !session { waiting = true }
      return false
    }
    if waiting {
      if stableSince == nil { stableSince = t }
      guard t - (stableSince ?? t) >= 0.25 else { return false }
      waiting = false
    }
    return true
  }
}
