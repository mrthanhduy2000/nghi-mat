import AppKit

// The short reminder can be the first window of the day. Keep it independent
// of the SwiftUI hosting tree used for settings and full-screen breaks.
final class MidpointView: NSView {
  private let m: Model
  private let digits = NSTextField(labelWithString: "")
  private let caption = NSTextField(labelWithString: "")
  private let ratio = NSTextField(labelWithString: "")
  private let heading = NSTextField(labelWithString: "Nhìn xa, chớp mắt nhẹ")
  private let countdown = NSTextField(labelWithString: "")
  private let fold = MidpointButton(), skip = MidpointButton()
  private let jade = NSColor(srgbRed: 182/255, green: 231/255, blue: 212/255, alpha: 1)
  private var seconds = -1, rollover = false, contrast = false, solid = false
  private var progress = 0.0
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }

  init(m: Model) {
    self.m = m
    super.init(frame: NSRect(x: 0, y: 0, width: 366, height: 112))
    let rounded = NSFont.monospacedDigitSystemFont(ofSize: 26, weight: .medium)
    let serif = NSFont.systemFont(ofSize: 21, weight: .medium)
    digits.font = rounded.fontDescriptor.withDesign(.rounded)
      .flatMap { NSFont(descriptor: $0, size: 26) } ?? rounded
    digits.textColor = jade
    digits.setAccessibilityElement(false)
    heading.font = serif.fontDescriptor.withDesign(.serif)
      .flatMap { NSFont(descriptor: $0, size: 21) } ?? serif
    heading.textColor = .white
    heading.setAccessibilityRole(NSAccessibility.Role(rawValue: "AXHeading"))
    caption.font = .systemFont(ofSize: 13, weight: .semibold)
    caption.textColor = jade
    ratio.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
    ratio.textColor = .white
    countdown.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    countdown.textColor = .white
    countdown.alphaValue = 0.85
    fold.isIcon = true
    fold.title = "Thu gọn"
    fold.toolTip = "Thu gọn và tiếp tục đếm giờ nghỉ"
    skip.title = "Bỏ qua"
    skip.toolTip = "Bỏ qua lần nghỉ này và tiếp tục công việc"
    for button in [fold, skip] {
      button.isBordered = false
      button.setAccessibilityLabel(button.title)
    }
    for view in [digits, caption, ratio, fold, heading, countdown, skip] as [NSView] { addSubview(view) }
    refresh()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    // A button may still be tracking a press when the countdown expires.
    fold.target = window == nil ? nil : self
    skip.target = fold.target
    fold.action = window == nil ? nil : #selector(foldPressed)
    skip.action = window == nil ? nil : #selector(skipPressed)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    // Preserve the controls and text on unusually small visible screen areas.
    let scale = min(newSize.width / 366, newSize.height / 112, 1)
    if scale > 0 { setBoundsSize(NSSize(width: newSize.width / scale, height: newSize.height / scale)) }
  }

  @objc private func foldPressed() {
    guard window != nil, m.phase == .midpoint, !m.hidden, m.online, !m.paused else { return }
    m.foldReminder()
  }
  @objc private func skipPressed() {
    guard window != nil, m.phase == .midpoint, !m.hidden, m.online, !m.paused else { return }
    m.resumeMidpoint(completed: false)
  }

  func refresh() {
    let next = Int(ceil(max(0, m.left)))
    let high = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    let plain = high || m.prefs.theme == 3 || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    guard next != seconds || rollover != m.previousDayMidpoint || high != contrast || plain != solid else { return }
    contrast = high
    solid = plain
    progress = m.progress
    seconds = next
    rollover = m.previousDayMidpoint
    digits.stringValue = "\(seconds)"
    countdown.stringValue = "Tự tiếp tục sau \(seconds) giây"
    caption.stringValue = rollover ? "Sắp sang phiên mới" : "Nghỉ giữa phiên"
    ratio.stringValue = rollover ? "" : m.cycle?.ratio ?? ""
    ratio.isHidden = ratio.stringValue.isEmpty
    needsLayout = true
    needsDisplay = true
  }

  override func layout() {
    super.layout()
    let y = bounds.midY
    func place(_ label: NSTextField, _ x: CGFloat, _ cy: CGFloat) {
      label.sizeToFit()
      label.setFrameOrigin(NSPoint(x: x - 2, y: cy - label.frame.height / 2))
    }
    place(digits, 0, y)
    digits.frame.origin.x = 48.5 - digits.frame.width / 2
    place(caption, 92, y - 33)
    place(ratio, caption.frame.maxX + 3.5, y - 33)
    place(heading, 92, y)
    place(countdown, 92, y + 33)
    fold.frame = NSRect(x: bounds.width - 44, y: y - 47, width: 30, height: 28)
    skip.frame = NSRect(x: bounds.width - 81.5, y: y + 19, width: 67.5, height: 28)
  }

  override func draw(_ dirtyRect: NSRect) {
    let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.4, dy: 0.4), xRadius: 18, yRadius: 18)
    NSColor(srgbRed: 16/255, green: 35/255, blue: 40/255, alpha: 1).setFill()
    outline.fill()
    if !solid {
      NSGradient(starting: jade.withAlphaComponent(0.11), ending: jade.withAlphaComponent(0))?
        .draw(in: outline, angle: 0)
    }
    NSColor.white.withAlphaComponent(contrast ? 0.7 : 0.18).setStroke()
    outline.lineWidth = 0.8
    outline.stroke()
    let track = NSBezierPath(ovalIn: NSRect(x: 19, y: bounds.midY - 29.5, width: 59, height: 59))
    NSColor.white.withAlphaComponent(contrast ? 0.62 : 0.27).setStroke()
    track.lineWidth = 1.5
    track.stroke()
    guard progress > 0 else { return }
    let arc = NSBezierPath()
    arc.appendArc(withCenter: NSPoint(x: 48.5, y: bounds.midY), radius: 29.5,
                  startAngle: -90, endAngle: progress * 360 - 90)
    NSColor(srgbRed: 190/255, green: 221/255, blue: 250/255, alpha: 1).setStroke()
    arc.lineCapStyle = .round
    arc.lineWidth = contrast ? 4 : 2
    arc.stroke()
  }
}

private final class MidpointButton: NSButton {
  var isIcon = false
  private var hovered = false { didSet { needsDisplay = true } }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if !trackingAreas.contains(where: { $0.owner === self && $0.options.contains(.activeAlways) }) {
      addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                    owner: self, userInfo: nil))
    }
  }
  override func mouseEntered(with event: NSEvent) { hovered = true }
  override func mouseExited(with event: NSEvent) { hovered = false }
  override func draw(_ dirtyRect: NSRect) {
    let fade: CGFloat = isHighlighted ? 0.7 : 1
    NSColor.white.withAlphaComponent(((isIcon ? 0 : 0.11) + (hovered ? 0.085 : 0)) * fade).setFill()
    NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14).fill()
    let white = NSColor.white.withAlphaComponent(fade)
    if isIcon {
      white.setFill()
      NSBezierPath(roundedRect: bounds.insetBy(dx: 9.25, dy: 13.1), xRadius: 1, yRadius: 1).fill()
    } else {
      let text = NSAttributedString(string: title, attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: white])
      let size = text.size()
      text.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }
  }
}
