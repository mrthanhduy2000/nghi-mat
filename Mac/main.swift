import SwiftUI

let args = CommandLine.arguments
let fm = FileManager.default
// Logic checks and static previews also run on build machines without a WindowServer.
func configureApp() -> NSApplication {
  let app = NSApplication.shared
  app.setActivationPolicy(.accessory)
  return app
}
if args.dropFirst().first == "--installer-exchange" { exit(exchangeInstall(args)) }
if args.contains("--check") || args.contains("--preview") || args.contains("--window-check") {
  let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: tmp) }
  if args.contains("--window-check") {
    _ = configureApp()
    MainActor.assumeIsolated { windowChecks(Files(tmp)) }
  } else if args.contains("--check") {
    checks(Files(tmp))
  } else {
    guard let index = args.firstIndex(of: "--preview"), index + 1 < args.count else {
      print("Dùng --preview <thư mục>")
      exit(2)
    }
    if !args.contains("--history-only") { _ = configureApp() }
    let output = URL(fileURLWithPath: args[index + 1], isDirectory: true)
    try fm.createDirectory(at: output, withIntermediateDirectories: true)
    try MainActor.assumeIsolated { try previews(Files(tmp), output) }
  }
} else {
  let app = configureApp()
  let db = Files(
    fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NghiMatMac"))
  try fm.createDirectory(at: db.root, withIntermediateDirectories: true)
  let fd = open(db.path("instance.lock").path, O_RDWR | O_CREAT, 0o600)
  guard fd >= 0 else { exit(1) }
  if flock(fd, LOCK_EX | LOCK_NB) != 0 {
    db.write("settings.once", "1")
    exit(0)
  }
  let session = CGSessionCopyCurrentDictionary() as? [String: Any]
  let ctl = Controller(Model(db, screenLocked: session?["CGSSessionScreenIsLocked"] as? Bool == true))
  app.delegate = ctl
  app.run()
}
