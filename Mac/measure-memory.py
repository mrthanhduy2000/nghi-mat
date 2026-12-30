#!/usr/bin/env python3
"""Compare two Mac source trees without loading the installed app or a user profile.

Run in a headless macOS session with Swift and AppKit. Example, from the project root:
python3 Mac/measure-memory.py --before ../NghiMat-Source-1.1/Mac --output Results/6.2.0
"""
import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import sqlite3
from statistics import median
import subprocess
import tempfile

SWIFT = r"""
import SwiftUI
import Darwin
let args = CommandLine.arguments

// NSStatusBar cannot be registered without WindowServer. Exercise the same
// title, tooltip, icon and event setup on a real NSButton in a private window.
final class NSStatusItem {
  static let variableLength: CGFloat = -1
  let button: NSButton? = NSButton(frame: CGRect(x: 0, y: 0, width: 120, height: 24))
  let window = NSWindow(contentRect: CGRect(x: 900, y: 900, width: 120, height: 24),
                        styleMask: .borderless, backing: .buffered, defer: true)
  init() { window.contentView = button }
}
struct NSStatusBar {
  static let system = NSStatusBar()
  func statusItem(withLength: CGFloat) -> NSStatusItem { NSStatusItem() }
  func removeStatusItem(_ item: NSStatusItem) {}
}
final class BenchSettingsWindow: NSWindow {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
struct BenchScreen {
  let frame = CGRect(x: 0, y: 0, width: 1470, height: 956)
  let visibleFrame = CGRect(x: 0, y: 0, width: 1470, height: 900)
}

func sample(_ name: String) {
  var vm = task_vm_info_data_t()
  let n = MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.stride
  var count = mach_msg_type_number_t(n)
  let result = withUnsafeMutablePointer(to: &vm) {
    $0.withMemoryRebound(to: integer_t.self, capacity: n) {
      task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
    }
  }
  precondition(result == KERN_SUCCESS && vm.phys_footprint > 0)
  print("RAM", name, vm.phys_footprint, vm.ledger_phys_footprint_peak, vm.resident_size, vm.resident_size_peak)
  fflush(stdout)
}

func settle(_ delay: Double = 0.05) {
  autoreleasepool { RunLoop.main.run(until: Date().addingTimeInterval(delay)) }
}

// There is no compositing server. Ask the actual hosting view to draw its
// current contents, then release the bitmap before sampling the open panel.
@MainActor func paint(_ window: NSWindow) {
  settle()
  autoreleasepool {
    precondition(window.isVisible, "The window is not visible")
    let host = window.contentView!
    host.layoutSubtreeIfNeeded()
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    precondition(rep.pixelsWide > 300 && rep.pixelsHigh > (host.bounds.height <= 112 ? 90 : 200))
    // Scroll containers may leave a transparent pixel at their exact center.
    precondition([0.1, 0.25, 0.5, 0.75].contains { x in
      (rep.colorAt(x: Int(Double(rep.pixelsWide)*x), y: rep.pixelsHigh/2)?.alphaComponent ?? 0) > 0
    })
    print("FRAME", rep.pixelsWide, rep.pixelsHigh)
  }
  settle()
}

@MainActor func measure() {
  sample("swift")
  guard CGSessionCopyCurrentDictionary() == nil, NSScreen.screens.isEmpty else {
    fputs("Use a headless macOS session. No windows were opened.\n", stderr)
    exit(2)
  }
  let app = NSApplication.shared
  app.setActivationPolicy(.accessory)
  sample("appkit")
  let db = Files(URL(fileURLWithPath: args[1]))
  let c = autoreleasepool { Controller(Model(db)) }
  let m = c.m
  m.silent = true
  m.prefs.theme = 1
  m.availability(true)
  m.beginFreshWork()
  app.delegate = c
  autoreleasepool {
    precondition(db.problem.isEmpty && m.history(days: 2).first?.sessions == 18)
    c.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    c.timer?.invalidate()
  }
  for _ in 0..<5 { settle(0.25); autoreleasepool { c.tick() } }
  precondition(m.online && m.normal && !c.quick.isVisible && !c.panel.isVisible)
  sample("idle")

  precondition(m.settings.midpoint == 20)
  autoreleasepool { m.set(.midpoint, 20); c.render() }
  let toast = c.panel.isVisible ? c.panel! : c.midpointPanel!
  paint(toast)
  sample("midpoint")
  autoreleasepool { m.step(m.last + m.left); c.render() }
  settle()
  precondition(!toast.isVisible && toast.contentView == nil && m.normal && m.left == 600)
  sample("midpoint_closed")
  let cycles = Int(args[2])!
  for i in 1...cycles {
    autoreleasepool { c.click() }
    paint(c.quick)
    sample("quick_\(i)")
    autoreleasepool { c.quick.dismiss() }
    settle()
    precondition(!c.quick.isVisible && c.quick.contentView == nil)
    sample("quick_closed_\(i)")
    autoreleasepool { m.rest(.short); c.render() }
    paint(c.panel)
    precondition(m.resting)
    sample("rest_\(i)")
    autoreleasepool { m.step(m.last + m.left); c.render() }
    settle()
    precondition(m.normal && !c.panel.isVisible && c.panel.contentView == nil)
    sample("rest_closed_\(i)")
  }
  autoreleasepool { c.open(3) }
  c.settings.setContentSize(NSSize(width: 940, height: 656))
  paint(c.settings)
  sample("sound")
  autoreleasepool { c.settings.close() }
  for _ in 0..<6 { settle(0.15) }
  precondition(!c.settings.isVisible && c.settings.contentView == nil)
  autoreleasepool { c.open(5) }
  c.settings.setContentSize(NSSize(width: 940, height: 656))
  paint(c.settings)
  sample("history")
  autoreleasepool { c.settings.close() }
  for _ in 0..<5 { settle(0.2) }
  precondition(!c.settings.isVisible && c.settings.contentView == nil)
  sample("history_closed")
  withExtendedLifetime(c) {}
}
MainActor.assumeIsolated { measure() }
"""

FLAGS = ["-O", "-whole-module-optimization", "-target", platform.machine() + "-apple-macos13.0"]
REPORT = {
    "swift": "Swift",
    "appkit": "NSApplication",
    "idle": "Chạy nền, chưa mở bảng",
    "midpoint": "Nghỉ giữa phiên",
    "midpoint_closed": "Sau nghỉ giữa phiên",
    "quick_1": "Bảng nhanh",
    "quick_closed_1": "Đóng bảng nhanh",
    "rest_1": "Nghỉ ngắn",
    "rest_closed_1": "Đóng nhắc nghỉ",
    "quick_10": "Bảng nhanh lần 10",
    "rest_10": "Nghỉ ngắn lần 10",
    "rest_closed_10": "Đóng nhắc nghỉ lần 10",
    "sound": "Âm báo trong Cài đặt",
    "history": "Lịch sử trong Cài đặt",
    "history_closed": "Đóng Cài đặt, chờ 1 giây",
    "peak": "Đỉnh toàn bài đo, kể cả bitmap",
}


def headless(source):
    # Patch only the temporary copy. Fail on unexpected controller changes.
    def replace(start, end, body):
        nonlocal source
        i = source.index(start)
        j = source.index(end, i)
        source = source[:i] + body + "\n" + source[j:]

    replace("    guard let screen = (settings", "    let r = screen.visibleFrame",
            "    let screen = BenchScreen()")
    replace("    guard let button = item.button", "    var anchor = ",
            "    let button = item.button!, window = item.window, screen = BenchScreen()")
    source, n = re.subn(r"    guard\s+let screen = NSScreen.screens[^;]{1,200}?else \{ return \}",
                        "    let screen = BenchScreen()", source)
    if n != 2:
        raise ValueError("Unexpected screen guards in App.swift")
    replace("    let session = CGSessionCopyCurrentDictionary()", "    if !m.online && quick.",
            "    acceptSample(now, lid: false, lit: true, asleep: false, accessible: true,"
            " builtin: true, userActive: true, lockReading: false)")
    source = source.replace("settings = NSWindow(", "settings = BenchSettingsWindow(")
    return source.replace("NSApp.activate(ignoringOtherApps: true)", "")


def seed(folder, today):
    """Build 180 prior days, 18 complete 20-minute intervals per day, outside the app."""
    folder.mkdir()
    db = folder / "history-v5.sqlite"
    pauses, actions = {}, {}
    conn = sqlite3.connect(db)
    with conn:
        conn.execute("""CREATE TABLE work(start INTEGER PRIMARY KEY CHECK(start>0),
                     finish INTEGER NOT NULL CHECK(finish>start AND finish-start<=86400000),
                     reason TEXT NOT NULL)""")
        conn.execute("PRAGMA user_version=1")
        for age in range(180, 0, -1):
            date = today - dt.timedelta(days=age)
            morning = int(dt.datetime.combine(date, dt.time(9)).timestamp()) * 1000
            for slot in range(18):
                start = morning + slot * 25 * 60_000
                conn.execute("INSERT INTO work VALUES(?,?,?)", (start, start + 1_200_000, "Đủ phiên"))
            pauses[str(date)] = dict(short=12, medium=3, long=3, lunch=0)
            actions[str(date)] = dict(snoozed=age % 2, skipped=0, interrupted=0, completed=18)
    conn.close()
    shutil.copyfile(db, folder / "history-v5-recovery.sqlite")
    for name, counts in [("counts", pauses), ("actions", actions)]:
        (folder / f"break-{name}.json").write_text(json.dumps(dict(since=min(counts), days=counts)))


def build(source, dest, cache):
    dest.mkdir()
    resources = source / "Resources"
    if not resources.is_dir():
        resources = source / "NghiMat.app/Contents/Resources"
    digest = hashlib.sha256()
    for path in sorted(source.glob("*.swift")) + sorted(resources.glob("*")):
        if path.name.startswith(".") or path.suffix == ".json":
            continue
        digest.update(path.name.encode() + b"\0")
        digest.update(path.read_bytes())
        shutil.copyfile(path, dest / path.name)
    if not all((dest / f"{name}.png").is_file() for name in ("Dawn", "Dusk")):
        raise ValueError("Both landscape images are required for comparable renders")
    controller = dest / "App.swift"
    controller.write_text(headless(controller.read_text()))
    (dest / "main.swift").write_text(SWIFT)
    executable = dest / "Probe"
    cache = os.environ.get("SWIFT_MODULECACHE_PATH", str(cache))
    env = dict(os.environ, SWIFT_MODULECACHE_PATH=cache, CLANG_MODULE_CACHE_PATH=cache)
    subprocess.run(["swiftc", *FLAGS, *sorted(dest.glob("*.swift")), "-o", executable],
                   check=True, env=env, cwd=dest)
    return executable, digest.hexdigest()


def run(executable, fixture, cycles=10):
    with tempfile.TemporaryDirectory(dir=executable.parent) as root:
        profile = Path(root) / "profile"
        shutil.copytree(fixture, profile)
        env = dict(os.environ, HOME=root, CFFIXED_USER_HOME=root, TMPDIR=root + "/")
        proc = subprocess.run([executable, profile, str(cycles)], text=True, env=env, cwd=root,
                              capture_output=True, timeout=45 + 2 * cycles)
    samples, frames, rss = {}, [], {}
    for line in proc.stdout.splitlines():
        if line.startswith("RAM "):
            _, stage, value, peak, resident, resident_peak = line.split()
            rss[stage] = int(resident)
            rss["peak"] = int(resident_peak)
            samples[stage] = int(value)
            samples["peak"] = int(peak)
        elif line.startswith("FRAME "):
            frames.append(list(map(int, line.split()[1:])))
    if proc.returncode or len(samples) != 9 + 4*cycles or len(frames) != 3 + 2*cycles or not REPORT.keys() <= samples.keys():
        raise RuntimeError(f"Incomplete run ({proc.returncode})\n{proc.stdout}\n{proc.stderr}")
    return samples, frames, rss


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", type=Path, required=True)
    parser.add_argument("--after", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--cycles", type=int, default=10,
                        help="Open and close the quick panel and a short rest 10 to 500 times per run")
    parser.add_argument("--trials", type=int, default=5)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if not 10 <= args.cycles <= 500:
        parser.error("Use 10 to 500 cycles")
    if args.trials < 1:
        parser.error("Need at least one pair")
    data = dict(os=platform.mac_ver()[0], swift=subprocess.check_output(["swiftc", "--version"], text=True),
                flags=FLAGS, date=str(dt.date.today()), metric="TASK_VM_INFO.phys_footprint (bytes)",
                peak="ledger_phys_footprint_peak (bytes)", resident="resident_size and resident_size_peak (bytes)", fixture_days=180, slots_per_day=18,
                cycles=args.cycles, hashes={}, runs=[])
    with tempfile.TemporaryDirectory(prefix="NghiMat-RAM-") as work:
        tmp = Path(work)
        seed(tmp / "seed", dt.date.today())
        binaries = {}
        for label, path in [("before", args.before), ("after", args.after)]:
            print("Building", label, flush=True)
            binaries[label], data["hashes"][label] = build(path.resolve(), tmp / label, tmp / "cache")
        for i in range(args.trials):
            for label in (["before", "after"] if i % 2 == 0 else ["after", "before"]):
                samples, frames, rss = run(binaries[label], tmp / "seed", args.cycles)
                if data.setdefault("frames", frames) != frames:
                    raise RuntimeError("Mismatched rendering sizes")
                data["runs"].append(dict(trial=i+1, build=label, bytes=samples, resident_bytes=rss))
                print(i+1, label, samples["idle"], samples[f"rest_closed_{args.cycles}"], flush=True)

    args.output.mkdir(exist_ok=True, parents=True)
    name = "RAM.json" if args.cycles == 10 else f"RAM-{args.cycles}.json"
    (args.output / name).write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    print("| MiB | Trước | Sau | Còn lại |\n|---|---:|---:|---:|")
    rows = dict(REPORT)
    if args.cycles > 10:
        rows[f"rest_closed_{args.cycles}"] = f"Đóng nhắc nghỉ lần {args.cycles}"
    for stage, title in rows.items():
        a, b = (median(r["bytes"][stage] for r in data["runs"] if r["build"] == k) / 2**20
                for k in ["before", "after"])
        print(f"| {title} | {a:.2f} | {b:.2f} | {100*b/a:.1f}% |")


if __name__ == "__main__":
    main()
