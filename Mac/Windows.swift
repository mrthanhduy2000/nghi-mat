import SwiftUI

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

final class QuickPanel: NSPanel {
  private let model: Model
  private var compact = false
  private var anchor = CGRect.zero
  private var visibleArea = CGRect.zero
  private func fit() {
    setFrame(Layout.quick(visibleArea, anchor: anchor, compact: compact), display: true)
  }
  var outside: Any?, local: Any?
  override var canBecomeKey: Bool { true }
  override func cancelOperation(_ sender: Any?) { dismiss() }
  func dismiss() {
    if let outside {
      NSEvent.removeMonitor(outside)
      self.outside = nil
    }
    if let local {
      NSEvent.removeMonitor(local)
      self.local = nil
    }
    orderOut(nil)
    if contentView is NSHostingView<QuickContainer> { contentView = nil }
  }
  init(_ m: Model) {
    model = m
    super.init(
      contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered,
      defer: true)
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    level = .popUpMenu
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    compact = m.prefs.compactPanel
    m.resizeQuick = { [weak self] compact in
      guard let self else { return }
      self.compact = compact
      if self.isVisible { self.fit() }
    }
    m.closeQuick = { [weak self] in self?.dismiss() }
  }
  func present(anchor: CGRect, visible: CGRect, status: NSWindow?) {
    dismiss()
    self.anchor = anchor
    visibleArea = visible
    fit()
    let host = NSHostingView(rootView: QuickContainer(m: model))
    host.sizingOptions = []
    contentView = host
    makeKeyAndOrderFront(nil)
    let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    outside = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
      // macOS can forward the status button click through the system menu bar.
      if !anchor.contains(NSEvent.mouseLocation) { self?.dismiss() }
    }
    local = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown)) {
      [weak self, weak status] e in
      if e.type == .keyDown {
        if e.keyCode == 53
          || (e.modifierFlags.contains(.command) && e.charactersIgnoringModifiers == "w")
        {
          self?.dismiss()
          return nil
        }
      } else if e.window !== self && e.window !== status
        && (e.window?.level.rawValue ?? 0) < NSWindow.Level.popUpMenu.rawValue
      {
        self?.dismiss()
      }
      return e
    }
  }
}
struct QuickContainer: View {
  @ObservedObject var m: Model
  var body: some View {
    GeometryReader { bounds in
      if bounds.size.height < (m.prefs.compactPanel ? Layout.compactHeight : Layout.height)
        || m.hasQuickWarning
      {
        ScrollView(.vertical) { Quick(m: m) }
      } else {
        Quick(m: m)
      }
    }.background(panelBase)
      .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 22, style: .continuous)
          .strokeBorder(.white.opacity(0.16), lineWidth: 0.6).allowsHitTesting(false)
      )
      .environment(\.colorScheme, .dark)
  }
}
