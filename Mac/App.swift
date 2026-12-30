import IOKit
import SwiftUI

func powerFlag(_ name: String) -> Bool? {
  let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
  guard service != 0 else { return nil }
  defer { IOObjectRelease(service) }
  return IORegistryEntryCreateCFProperty(
    service, name as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    as? Bool
}
func lid() -> Bool? { powerFlag("AppleClamshellState") }
func builtInAwake() -> Bool {
  var ids = [CGDirectDisplayID](repeating: 0, count: 16)
  var count: UInt32 = 0
  guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return false }
  return ids.prefix(Int(count)).contains {
    CGDisplayIsBuiltin($0) != 0 && CGDisplayIsAsleep($0) == 0
  }
}
final class Reminder: NSPanel {
  var makeContent: (() -> NSView)?
  func present() {
    contentView = makeContent?()
    orderFrontRegardless()
  }
  func dismiss() {
    orderOut(nil)
    contentView = nil
  }
  var allowsFocus = true
  override var canBecomeKey: Bool { allowsFocus && !ignoresMouseEvents }
}

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let m: Model
  var item: NSStatusItem!
  private var coveredPhase: Phase?
  var quick: QuickPanel!
  var midpointPanel: Reminder?
  private var lastPlacement: ReminderPlacement = .center
  var panel: Reminder!, welcome: Reminder!, settings: NSWindow!
  var timer: Timer?, signalSource: DispatchSourceSignal?
  var power = WakeGuard(), dark = false, away = false, locked = false
  private var sawDark = false, sawLock = false, handledPair = false
  var darkSince = 0.0, activeSince: Double?
  var lastPoll = -100.0, retries = [Double](), checkLimit: Double?, lockTime = 0.0
  var previous = "", quitting = false, lastCheck = uptime()
  init(_ model: Model) { m = model }
  private var preferredSettingsSize = CGSize(width: Layout.settingsWidth, height: Layout.settingsHeight)
  func windowDidEndLiveResize(_ notification: Notification) {
    if let window = notification.object as? NSWindow, window === settings {
      preferredSettingsSize = window.frame.size
    }
  }
  private func placeSettings() {
    guard let screen = (settings.isVisible ? settings.screen : nil)
      ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
    else { return }
    let r = screen.visibleFrame.insetBy(dx: 10, dy: 10)
    let size = NSSize(width: min(r.width, preferredSettingsSize.width),
                      height: min(r.height, preferredSettingsSize.height))
    settings.minSize = NSSize(width: min(r.width, 680), height: min(r.height, 482))
    settings.setFrame(NSRect(x: r.midX - size.width/2, y: r.midY - size.height/2,
                             width: size.width, height: size.height), display: true)
  }
  private func reminder() -> Reminder {
    let w = Reminder(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: true)
    w.isReleasedWhenClosed = false
    w.hidesOnDeactivate = false
    w.level = .floating
    w.isMovable = false
    w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    w.isOpaque = false
    w.backgroundColor = .clear
    w.hasShadow = true
    return w
  }
  func reminder<V: View>(_ v: V) -> Reminder {
    let w = reminder()
    // Avoid subscribing hidden SwiftUI roots to every second of the countdown.
    w.makeContent = {
      let host = NSHostingView(rootView: v)
      host.sizingOptions = []
      host.wantsLayer = true
      host.layer?.cornerRadius = 18
      host.layer?.masksToBounds = true
      return host
    }
    return w
  }
  func midpointReminder() -> Reminder {
    let toast = reminder()
    toast.makeContent = { [m] in MidpointView(m: m) }
    toast.allowsFocus = false
    toast.becomesKeyOnlyIfNeeded = true
    return toast
  }
  // Template rendering preserves the menu bar tint and Retina scaling.
  private func statusEye() -> NSImage {
    let image = NSImage(size: NSSize(width: 19, height: 16), flipped: false) { _ in
      NSColor.black.set()
      let outline = NSBezierPath()
      outline.move(to: NSPoint(x: 1, y: 8))
      outline.curve(to: NSPoint(x: 18, y: 8),
                    controlPoint1: NSPoint(x: 5, y: 15), controlPoint2: NSPoint(x: 14, y: 15))
      outline.curve(to: NSPoint(x: 1, y: 8),
                    controlPoint1: NSPoint(x: 14, y: 1), controlPoint2: NSPoint(x: 5, y: 1))
      outline.close()
      outline.lineWidth = 1.4
      outline.lineJoinStyle = .round
      outline.stroke()
      NSBezierPath(ovalIn: NSRect(x: 6.5, y: 5, width: 6, height: 6)).fill()
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Nghỉ Mắt"
    return image
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    panel = reminder(RestView(m: m))
    midpointPanel = midpointReminder()
    welcome = reminder(Welcome(m: m))
    welcome.ignoresMouseEvents = true
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let b = item.button!
    b.image = statusEye()
    b.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
    b.target = self
    b.action = #selector(click)
    b.sendAction(on: [.leftMouseUp, .rightMouseUp])
    quick = QuickPanel(m)
    m.openSettings = { [weak self] in self?.open($0) }
    m.revealPanel = { [weak self] in self?.coveredPhase = nil }
    m.quit = { NSApp.terminate(nil) }
    m.verify = { [weak self] in
      self?.m.sensorFeedback = "Đang kiểm tra…"
      self?.m.sensorPulse.send()
      self?.checkLimit = uptime() + 12
      self?.retry()
    }
    let center = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
      NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
      NSWorkspace.sessionDidResignActiveNotification,
      NSWorkspace.sessionDidBecomeActiveNotification,
    ] {
      center.addObserver(self, selector: #selector(event(_:)), name: name, object: nil)
    }
    for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
      DistributedNotificationCenter.default().addObserver(
        self, selector: #selector(event(_:)), name: NSNotification.Name(name), object: nil)
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(event(_:)),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    signal(SIGTERM, SIG_IGN)
    signalSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
    signalSource?.setEventHandler { NSApp.terminate(nil) }
    signalSource?.resume()
    let version =
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    m.trace("start", version + " · " + m.settings.values.map(String.init).joined(separator: "/"))
    tick()
    timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
    RunLoop.main.add(timer!, forMode: .common)
    if m.db.problem.isEmpty { m.db.remove("install-warning.txt") }
    else { m.db.write("install-warning.txt", m.db.problem) }
    m.db.write("ready", "\(version) \(getpid())")
  }
  @MainActor @objc func click() {
    if NSApp.currentEvent?.type == .rightMouseUp {
      quick.dismiss()
      m.showCommands(pauseMenu: false, atPointer: true)
      return
    }
    if quick.isVisible {
      quick.dismiss()
      return
    }
    guard let button = item.button, let window = button.window,
      let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
        ?? window.screen
    else { return }
    var anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
    let mouse = NSEvent.mouseLocation
    if !screen.frame.intersects(anchor) || anchor.maxY < screen.visibleFrame.maxY
      || (mouse.y >= screen.visibleFrame.maxY && !anchor.contains(mouse))
    {
      let x = mouse.y >= screen.visibleFrame.maxY ? mouse.x : screen.visibleFrame.maxX - 200
      anchor = CGRect(x: x - 16, y: screen.visibleFrame.maxY, width: 32, height: 40)
    }
    m.objectWillChange.send()
    quick.present(anchor: anchor, visible: screen.visibleFrame, status: window)
  }
  func centerAlert(_ w: NSWindow) {
    guard
      let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
        ?? NSScreen.main
    else { return }
    let placement = m.prefs.reminderPlacement
    w.setFrame(placement == .center
      ? Layout.alert(screen.visibleFrame, welcome: w === welcome)
      : Layout.midpoint(screen.visibleFrame, placement: placement), display: true)
  }
  func windowWillClose(_ notification: Notification) {
    guard let window = notification.object as? NSWindow, window === settings else { return }
    // The SwiftUI button or draft confirmation may still be processing this event.
    DispatchQueue.main.async { [weak window] in
      guard let window, !window.isVisible else { return }
      window.contentView = nil
    }
  }
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard sender === settings, m.hasDraft else { return true }
    m.requestCloseSettings.send()
    return false
  }
  func open(_ page: Int) {
    quick.dismiss()
    if settings == nil {
      settings = NSWindow(
        contentRect: .zero, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
      settings.isReleasedWhenClosed = false
      settings.delegate = self
      settings.title = "Nghỉ Mắt · Cài đặt"
    }
    m.refreshLogin()
    // Let settings cover only the current reminder. Closing settings restores
    // it without interfering with a manual minimize or the next scheduled break.
    if let toast = midpointPanel, toast.isVisible {
      coveredPhase = m.phase
      toast.dismiss()
    }
    if panel.isVisible {
      coveredPhase = m.phase
      panel.dismiss()
    }
    if settings.isVisible {
      m.selectSettingsPage.send(page)
    } else {
      let host = NSHostingView(
        rootView: SettingsView(m: m, page: page) { [weak self] in self?.settings.close() })
      host.sizingOptions = []
      settings.contentView = host
      placeSettings()
    }
    settings.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func retry() {
    let t = uptime()
    retries = [0.25, 1.75, 4.75, 10.25].map { t + $0 }
    lastPoll = -100
  }
  @objc func event(_ notification: Notification) {
    let n = notification.name
    switch n {
    case NSWorkspace.willSleepNotification:
      power.sleep()
      m.availability(false, hard: true)
      quick.dismiss()
    case NSWorkspace.didWakeNotification:
      resumeMachine(uptime(), offset: suspendSeconds())
    case NSWorkspace.screensDidSleepNotification:
      dark = true
      darkSince = uptime()
      activeSince = nil
    case NSWorkspace.screensDidWakeNotification:
      dark = false
      if power.sleeping && suspendSeconds() - power.lastSleepOffset > 0.15 {
        resumeMachine(uptime(), offset: suspendSeconds())
      }
    case NSWorkspace.sessionDidResignActiveNotification: away = true
    case NSWorkspace.sessionDidBecomeActiveNotification: away = false
    case NSApplication.didChangeScreenParametersNotification:
      quick.dismiss()
      if panel.isVisible { centerAlert(panel) }
      if welcome.isVisible { centerAlert(welcome) }
      if let toast = midpointPanel, toast.isVisible { positionMidpoint(toast) }
      if settings?.isVisible == true { placeSettings() }
    case Notification.Name("com.apple.screenIsLocked"), Notification.Name("com.apple.screenIsUnlocked"):
      locked = n.rawValue == "com.apple.screenIsLocked"
      lockTime = uptime()
    default: return
    }

    m.trace(n.rawValue)
    retry()
    poll(uptime())
    render()
  }
  func resumeMachine(_ now: Double, offset: Double) {
    let didSleep = power.sleeping
    guard power.wake(now, offset: offset) else { return }
    if !didSleep { m.availability(false, hard: true) }
    lastCheck = now
    dark = CGDisplayIsAsleep(CGMainDisplayID()) != 0
    darkSince = now
    activeSince = nil
    retry()
  }
  func poll(_ now: Double) {
    guard !power.sleeping else { return }
    lastPoll = now
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    let on = (session?["kCGSSessionOnConsoleKey"] as? Bool == true) && !away
    let key = session?["CGSSessionScreenIsLocked"] as? Bool
    let accessible = on && !locked && key != true
    let display = CGMainDisplayID()
    let asleep = display != 0 && CGDisplayIsAsleep(display) != 0
    let lit = display != 0 && CGDisplayIsActive(display) != 0 && !asleep
    let userActive = (dark || power.waiting) ? powerFlag("IOPMUserIsActive") : nil
    if dark && lit && accessible && userActive == true && now - darkSince > 1.5 {
      if activeSince == nil { activeSince = now }
      if now - (activeSince ?? now) >= 0.5 {
        dark = false
        m.trace("display-recovered")
      }
    } else {
      activeSince = nil
    }
    let sample = lid()
    acceptSample(now, lid: sample, lit: lit, asleep: asleep, accessible: on,
                 builtin: sample == nil && builtInAwake(), userActive: userActive, lockReading: key)
    if !m.online && quick.isVisible { quick.dismiss() }
    if settings?.isVisible == true { m.sensorPulse.send() }
  }
  // An inactive display during reconfiguration isn't necessarily asleep.
  // Keep both the workspace signal and the physical display reading.
  func acceptSample(
    _ now: Double, lid sample: Bool?, lit: Bool, asleep: Bool, accessible onConsole: Bool,
    builtin: Bool, userActive: Bool?, lockReading: Bool? = nil
  ) {
    // A lock notification can precede the session dictionary update. A missing
    // console, disconnected screen or user switch alone is not a confirmed lock.
    if lockReading == false && now - lockTime > 2 { locked = false }
    let screenLocked = locked || lockReading == true
    let accessible = onConsole && !screenLocked
    let displayAsleep = dark || asleep
    let screen = !displayAsleep && lit
    let old = power.gate.closed
    let usable = power.evaluate(
      at: now, lid: sample, screen: screen, session: accessible,
      builtin: builtin, userActive: userActive)
    let gate = power.gate
    if sample != nil {
      m.checkedAt = Date()
      if checkLimit != nil {
        m.sensorFeedback = "Đã nhận mẫu nắp mới."
        checkLimit = nil
      }
    }
    let desc =
      "Nắp " + (gate.closed == true ? "đóng" : gate.closed == false ? "mở" : "chưa rõ")
      + "  ·  Màn hình " + (screen ? "sáng" : "tắt") + "  ·  Phiên "
      + (accessible ? "khả dụng" : "khóa hoặc vắng")
    if m.sensor != desc {
      m.sensor = desc
      m.trace("sensor", desc)
      m.db.write("lid-state.json", ["message": desc])
    }
    if m.online != usable { m.trace(usable ? "resume" : "suspend", desc) }
    // A fast close sometimes leaves no closed lid sample. Match the two
    // signals in either order within one uninterrupted absence only.
    let closed = old != true && gate.closed == true
    if usable { sawDark = false; sawLock = false; handledPair = false }
    if displayAsleep { sawDark = true }
    if !accessible { sawLock = true }
    let pair = sawDark && sawLock && !handledPair
    if pair || closed { handledPair = true }
    m.availability(usable, hard: closed, displayAsleep: displayAsleep,
                   darkLock: pair, screenLocked: screenLocked, now: now)
  }
  var activity: NSObjectProtocol?
  // The diagnostics file uses the same local 24-hour clock as pause deadlines.
  private func statusTime() -> String {
    let parts = workCalendar.dateComponents([.hour, .minute, .second], from: Date())
    return String(format: "%02d:%02d:%02d", parts.hour!, parts.minute!, parts.second!)
  }
  var statusSaved = 0.0
  func nowForStatus() -> Bool {
    if uptime() - statusSaved < 15 { return false }
    statusSaved = uptime()
    return true
  }
  private func positionMidpoint(_ panel: NSPanel) {
    guard
      let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
        ?? NSScreen.main
    else { return }
    panel.setFrame(Layout.midpoint(screen.visibleFrame, placement: m.prefs.reminderPlacement), display: true)
  }
  func render() {
    // Keep short cues accurate while minimized, without preventing idle sleep.
    let precise = m.online && !m.paused && m.phase != .wait && (m.phase != .work || m.untilCue <= 12)
    if precise && activity == nil {
      activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "Nhắc nghỉ đúng giờ")
    } else if !precise, let token = activity {
      ProcessInfo.processInfo.endActivity(token)
      activity = nil
    }
    if settings?.isVisible != true || coveredPhase != m.phase { coveredPhase = nil }
    let canShow = m.online && !m.paused && !m.hidden && coveredPhase == nil
    let placement = m.prefs.reminderPlacement
    let large = placement == .center
    if lastPlacement != placement {
      lastPlacement = placement
      if panel.isVisible { panel.dismiss() }
      if welcome.isVisible { welcome.dismiss() }
      if let toast = midpointPanel, toast.isVisible { toast.dismiss() }
    }
    if let toast = midpointPanel {
      if canShow && !large && m.phase == .midpoint {
        if !toast.isVisible {
          positionMidpoint(toast)
          toast.present()
        } else {
          (toast.contentView as? MidpointView)?.refresh()
        }
      } else if toast.isVisible {
        toast.dismiss()
      }
    }
    let show = canShow && ((large && m.phase == .midpoint) || m.resting || m.phase == .notice || m.phase == .wait)
    if show && !panel.isVisible {
      quick.dismiss()
      panel.allowsFocus = large
      centerAlert(panel)
      panel.present()
      // Do not steal Enter/Esc while someone is typing in another app.
      // The reminder can still become key when deliberately clicked.
      if large && NSApp.isActive { panel.makeKey() }
    }
    if !show && panel.isVisible { panel.dismiss() }
    if canShow && m.phase == .welcome {
      if !welcome.isVisible {
        centerAlert(welcome)
        welcome.present()
      }
    } else if welcome.isVisible {
      welcome.dismiss()
    }
    let label = m.label
    if item.button?.title != label { item.button?.title = label }
    let state = [m.title, m.cycleTitle, m.settings.profile, m.nextCue, m.sensor].joined(
      separator: " · ")
    let key = m.statusKey(state)
    if previous != key || (m.online && !m.paused && m.phase != .wait && nowForStatus()) {
      previous = key
      item.button?.toolTip = state
      m.db.write(
        "status.txt",
        state + "\n" + m.report + "\n" + m.statusCountdown + " · Ghi lúc "
          + statusTime() + "\n")
    }
  }
  func tick() {
    let now = uptime()
    let offset = suspendSeconds()
    if offset - power.lastSleepOffset > 0.15 {
      m.trace("sleep-clock", "Đã phát hiện thời gian ngủ")
      resumeMachine(now, offset: offset)
    } else if now - lastCheck > 25 && !power.sleeping {
      // An overrun alone is not proof of sleep. Recheck before charging any time.
      retry()
    }
    lastCheck = now
    let due = retries.first.map { $0 <= now } ?? false
    if due { retries.removeFirst() }
    if due || now - lastPoll >= 1 || power.gate.opening != nil
      || power.stableSince != nil && power.waiting
      || (m.untilCue <= 0.5 && m.online && !m.paused && m.phase != .wait)
    {
      poll(now)
    }
    if let limit = checkLimit, now >= limit {
      checkLimit = nil
      m.sensorFeedback = "Chưa nhận mẫu mới sau 12 giây."
      m.sensorPulse.send()
    }
    if m.db.exists("flush.request") {
      quitting = true
      m.flush(m.db.exists("upgrade.request"))
      m.db.remove("flush.request")
      NSApp.terminate(nil)
      return
    }
    if m.db.exists("settings.once") {
      m.db.remove("settings.once")
      open(0)
    }
    if m.online && m.db.exists("test.once") {
      m.test(m.db.exists("loop.once"))
      m.db.remove("loop.once")
      m.db.remove("test.once")
    }

    let oldSecond = ceil(m.left)
    m.step(now)
    if oldSecond != ceil(m.left)
      && (quick.isVisible || panel.isVisible || welcome.isVisible || settings?.isVisible == true)
    {
      m.clockPulse.send()
    }
    render()
  }
  func applicationWillTerminate(_ notification: Notification) {
    quick?.dismiss()
    if !quitting { m.flush(false) }
    m.db.remove("ready")
    m.trace("exit")
  }
}
