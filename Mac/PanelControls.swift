import SwiftUI

let panelBase = Color(red: 16/255, green: 35/255, blue: 40/255)

// The rising sun and two waves also form a resting eyelid at menu size.
struct HorizonMark: View {
  var body: some View {
    GeometryReader { g in
      let w = g.size.width
      let h = g.size.height
      Path { p in
        p.move(to: CGPoint(x: 0.21 * w, y: 0.53 * h))
        p.addCurve(
          to: CGPoint(x: 0.79 * w, y: 0.53 * h),
          control1: CGPoint(x: 0.22 * w, y: -0.015 * h),
          control2: CGPoint(x: 0.78 * w, y: -0.015 * h))
        p.move(to: CGPoint(x: 0.03 * w, y: 0.49 * h))
        p.addQuadCurve(
          to: CGPoint(x: 0.97 * w, y: 0.49 * h), control: CGPoint(x: 0.5 * w, y: 0.83 * h))
        p.move(to: CGPoint(x: 0.26 * w, y: 0.84 * h))
        p.addQuadCurve(
          to: CGPoint(x: 0.74 * w, y: 0.84 * h), control: CGPoint(x: 0.5 * w, y: 0.93 * h))
      }.stroke(style: StrokeStyle(lineWidth: max(1.35, w * 0.061), lineCap: .round))
    }
  }
}

struct SurfaceButton: ButtonStyle {
  var fill: Color = .clear
  var radius: CGFloat = 12
  func makeBody(configuration: Configuration) -> some View {
    Surface(configuration: configuration, fill: fill, radius: radius)
  }
  private struct Surface: View {
    let configuration: ButtonStyle.Configuration
    let fill: Color
    let radius: CGFloat
    @LocalState private var hover = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
      let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
      configuration.label.contentShape(shape)
        .background(fill, in: shape)
        .overlay(
          shape.fill(Color.primary.opacity(hover && enabled ? 0.085 : 0)).allowsHitTesting(false)
        )
        .opacity(!enabled ? 0.48 : configuration.isPressed ? 0.70 : 1)
        .onHover { hover = $0 }
    }
  }
}

struct JadeSwitch: ToggleStyle {
  var tint: Color = mint
  func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      HStack(spacing: 12) {
        configuration.label
        Spacer(minLength: 4)
        Capsule().fill(configuration.isOn ? tint : Color.primary.opacity(0.27))
          .frame(width: 33, height: 20)
          .overlay(alignment: configuration.isOn ? .trailing : .leading) {
            Circle().fill(configuration.isOn ? Color(white: 0.13) : Color.white)
              .frame(width: 16, height: 16).padding(2)
          }
      }.frame(minHeight: 36).contentShape(Rectangle())
    }.buttonStyle(SurfaceButton(radius: 8))
      .accessibilityRepresentation {
        Toggle(isOn: configuration.$isOn) { configuration.label }
      }
  }
}

// Using a normal button as the anchor keeps the macOS menu separate from
// the layout. The menu owns each item and releases its action on dismissal.
@MainActor
private final class CommandItem: NSMenuItem {
  private var run: () -> Void = {}
  init(_ title: String, enabled: Bool, checked: Bool, action: @escaping () -> Void) {
    super.init(title: title, action: #selector(invoke), keyEquivalent: "")
    self.run = action
    target = self
    isEnabled = enabled
    state = checked ? .on : .off
  }
  required init(coder: NSCoder) { super.init(coder: coder) }
  @objc private func invoke() { run() }
}

extension Model {
  @MainActor func showCommands(pauseMenu: Bool, atPointer: Bool = false) {
    let menu = NSMenu()
    menu.autoenablesItems = false
    func item(
      _ text: String, enabled: Bool = true, checked: Bool = false,
      action: @escaping () -> Void
    ) {
      menu.addItem(CommandItem(text, enabled: enabled, checked: checked, action: action))
    }
    func divider() { menu.addItem(.separator()) }
    if pauseMenu {
      for minutes in Model.pauseOptions {
        item("Tạm dừng \(minutes) phút") { self.pauseFor(minutes) }
      }
      if pauseUntil != nil {
        divider()
        item("Chờ đến khi bấm Tiếp tục") { self.cancelDeadline() }
      }
    } else {
      if atPointer {
        if normal && !paused {
          item("Nghỉ ngay", enabled: online) { self.rest() }
        }
        if phase == .wait && !paused {
          item("Bắt đầu phiên mới", enabled: online) { self.startNext() }
        } else {
          item(paused ? "Tiếp tục" : "Tạm dừng", enabled: testing == 0) { self.pause() }
        }
        divider()
      }
      item("Nghỉ trưa · 25 phút", enabled: !paused && normal) {
        self.closeQuick()
        self.rest(.lunch)
      }
      if phase == .notice {
        item("Hoãn 5 phút", enabled: !paused && testing == 0) { self.snooze() }
      }
      if !paused && (resting || phase == .notice || phase == .wait) {
        item("Hiện cửa sổ nghỉ") { self.revealRest() }
      }
      item("Đếm lại phiên hiện tại", enabled: canResetSlot) { self.reset() }
      item("Về phiên 1/\(settings.longer / settings.work)", enabled: testing == 0) {
        self.restartCycle()
      }
      divider()
      item("Bảng thu gọn", checked: prefs.compactPanel) {
        self.pref(\.compactPanel).wrappedValue.toggle()
      }
      item("Báo khi mở máy", checked: wake) { self.toggleWake() }
      item("Nhãn trên thanh menu", checked: prefs.label) {
        self.pref(\.label).wrappedValue.toggle()
      }
      divider()
      for i in tabs.indices { item(tabs[i]) { self.openSettings(i) } }
      divider()
      item("Mở nhật ký chi tiết") { self.export(false) }
      item("Xuất CSV theo ngày") { self.export(true) }
      item("Chẩn đoán") { self.diagnose() }
      divider()
      item("Thoát Nghỉ Mắt") { self.quit() }
      menu.items.last?.keyEquivalent = "q"
    }
    var point = NSEvent.mouseLocation
    if !atPointer, let window = NSApp.keyWindow,
      !window.frame.contains(point) || NSApp.currentEvent?.type == .keyDown
    {
      point = CGPoint(x: window.frame.maxX - 48, y: window.frame.maxY - (pauseMenu ? 307 : 48))
    }
    menu.popUp(positioning: nil, at: point, in: nil)
  }
  func revealRest() {
    guard !paused && (resting || phase == .notice || phase == .wait) else { return }
    closeQuick()
    revealPanel()
    hidden = false
    snapshot()
    objectWillChange.send()
  }
}
