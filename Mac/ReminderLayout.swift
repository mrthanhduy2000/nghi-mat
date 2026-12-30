import Foundation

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

enum Layout {
  static let width: CGFloat = 398
  static let height: CGFloat = 496
  static let compactHeight: CGFloat = 250
  static let compactWidth: CGFloat = 348
  static let settingsWidth: CGFloat = 940
  static let settingsHeight: CGFloat = 688
  static func quick(_ visible: CGRect, anchor: CGRect, compact: Bool = false) -> CGRect {
    let safe = visible.insetBy(dx: 8, dy: 8)
    let width = min(compact ? compactWidth : Self.width, safe.width)
    let height = min(compact ? compactHeight : Self.height, safe.height)
    let top = safe.maxY
    return CGRect(
      x: min(safe.maxX - width, max(safe.minX, anchor.midX - width / 2)),
      y: top - height, width: width, height: height)
  }
  static func midpoint(_ visible: CGRect, placement: ReminderPlacement = .topRight) -> CGRect {
    let dx = min(16, visible.width / 12), dy = min(16, visible.height / 12)
    let safe = visible.insetBy(dx: dx, dy: dy)
    let w = min(safe.width, 366), h = min(safe.height, 112)
    return CGRect(x: placement.left ? safe.minX : safe.maxX - w,
                  y: placement.bottom ? safe.minY : safe.maxY - h, width: w, height: h)
  }
  static func alert(_ r: CGRect, welcome: Bool) -> CGRect {
    let w = min(r.width - 24, max(welcome ? 720 : 920, r.width * (welcome ? 0.65 : 0.78)))
    let h = min(r.height - 24, max(welcome ? 360 : 600, r.height * (welcome ? 0.56 : 0.84)))
    return CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
  }
}
