#!/usr/bin/env python3
"""Exercise the shipped views in an isolated macOS session without WindowServer."""
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile

MAC = Path(__file__).resolve().parent
BENCH = runpy.run_path(str(MAC / 'measure-memory.py'))
SCREEN = """  let screen =
    NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main!"""
SWIFT = BENCH["SWIFT"].split('func sample(')[0] + r"""
import Combine

@MainActor func clockTests(_ db: Files) {
  let m = Model(db)
  m.silent = true
  m.availability(true)
  m.beginFreshWork()
  let c = Controller(m)
  let p = QuickPanel(m)
  c.quick = p
  c.panel = c.reminder(RestView(m: m))
  c.midpointPanel = c.midpointReminder()
  c.welcome = c.reminder(Welcome(m: m))
  c.welcome.ignoresMouseEvents = true
  c.item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  c.render()

  var pulses = 0, global = 0
  let pulse = m.clockPulse.objectWillChange.sink { pulses += 1 }
  let model = m.objectWillChange.sink { global += 1 }
  defer { pulse.cancel(); model.cancel() }
  func settle() { autoreleasepool { RunLoop.main.run(until: Date().addingTimeInterval(0.16)) } }
  func paint(_ w: NSWindow, _ crop: CGRect) -> Data {
    settle()
    return autoreleasepool {
      let v = w.contentView!
      v.layoutSubtreeIfNeeded()
      let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
      v.cacheDisplay(in: v.bounds, to: rep)
      let scale = CGFloat(rep.pixelsWide) / v.bounds.width
      let box = crop.applying(CGAffineTransform(scaleX: scale, y: scale))
      let image = rep.cgImage!.cropping(to: box)!
      return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    }
  }
  func verify(_ w: NSWindow, _ name: String, _ crop: CGRect) {
    let firstHost = w.contentView!
    var previous = paint(w, crop)
    for step in 1...2 {
      let a = pulses, b = global
      let old = m.cueTime
      m.last = uptime() - 1.01
      c.lastPoll = uptime()
      c.tick()
      let new = paint(w, crop)
      precondition(a + 1 == pulses && b == global && old != m.cueTime
                   && new != previous && firstHost === w.contentView, name)
      print("PASS", name, step, old, "→", m.cueTime)
      previous = new
    }
  }
  c.click()
  verify(p, "Bảng nhanh", CGRect(x: 115, y: 127, width: 168, height: 51))
  m.pref(\.compactPanel).wrappedValue = true
  verify(p, "Thu gọn", CGRect(x: 20, y: 66, width: 118, height: 48))
  p.dismiss()
  m.rest(.short)
  m.showTime = true
  c.render()
  verify(c.panel, "Nghỉ", CGRect(x: 710, y: 372, width: 240, height: 90))
  m.set(.welcome, Model.welcomeDuration)
  c.render()
  verify(c.welcome, "Sẵn sàng", CGRect(x: 590, y: 251, width: 210, height: 69))
  m.beginFreshWork()
  c.render()
  for cycle in 1...2 {
    weak var oldHost: NSView?
    autoreleasepool {
      c.open(0)
      settle()
      c.settings.contentView!.setFrameSize(NSSize(width: 940, height: 688))
      if cycle == 1 {
        verify(c.settings, "Cài đặt", CGRect(x: 18, y: 485, width: 160, height: 133))
      }
      oldHost = c.settings.contentView
      precondition(oldHost != nil)
      c.settings.close()
    }
    for _ in 1...6 { settle() }
    precondition(!c.settings.isVisible && c.settings.contentView == nil && oldHost == nil)
    print("PASS Giải phóng Cài đặt lần", cycle)
  }
}
guard CGSessionCopyCurrentDictionary() == nil, NSScreen.screens.isEmpty else {
  fputs("Cần phiên macOS không có giao diện.\n", stderr)
  exit(2)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
MainActor.assumeIsolated {
  let db = Files(URL(fileURLWithPath: args[1]))
  if args.last == "--window-check" { windowChecks(db) } else { clockTests(db) }
}
"""


def main():
    with tempfile.TemporaryDirectory(prefix='NghiMat-Views-') as root:
        dest = Path(root)
        for path in [*MAC.glob('*.swift'), *(MAC/'Resources').glob('*')]:
            if path.is_file():
                shutil.copyfile(path, dest / path.name)
        app = dest / "App.swift"
        app.write_text(BENCH['headless'](app.read_text()))
        checks = dest / "Checks.swift"
        source = checks.read_text()
        if source.count(SCREEN) != 1:
            raise RuntimeError("Check screen selection in Checks.swift")
        checks.write_text(source.replace(SCREEN, "  let screen = BenchScreen()"))
        (dest / "main.swift").write_text(SWIFT)
        cache = os.environ.get("CLANG_MODULE_CACHE_PATH", str(dest/"cache"))
        env = dict(os.environ, SWIFT_MODULECACHE_PATH=cache, CLANG_MODULE_CACHE_PATH=cache)
        subprocess.run(["swiftc", *BENCH["FLAGS"][1:], *sorted(dest.glob("*.swift")),
                        "-o", "Probe"], check=True, cwd=dest, env=env)
        for mode in ["--window-check", "--clock-check"]:
            with tempfile.TemporaryDirectory(dir=dest) as tmp:
                env = dict(os.environ, HOME=tmp, CFFIXED_USER_HOME=tmp, TMPDIR=tmp + "/")
                subprocess.run([dest/"Probe", tmp, mode], cwd=tmp, env=env, timeout=60, check=True)


if __name__ == "__main__":
    main()
