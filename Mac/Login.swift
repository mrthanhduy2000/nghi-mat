import Foundation
import Darwin

// Keep the active path present throughout an install, including rollback.
// The installer names a private backup under the same Application Support,
// never an arbitrary pair of paths. Both inode IDs are checked before and
// after the single filesystem transaction. There is no two-move fallback.
func exchangeInstall(_ args: [String]) -> Int32 {
  guard args.count == 6, args[1] == "--installer-exchange",
    args[2].range(of: #"^NghiMatMac-backup\.[a-zA-Z0-9]{6}$"#, options: .regularExpression) != nil,
    ["probe", "swap"].contains(args[3]), args[4] != args[5],
    let home = ProcessInfo.processInfo.environment["HOME"], home.hasPrefix("/"), home != "/"
  else { return 64 }
  let flags = O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC | O_RDONLY
  let support = open(home + "/Library/Application Support", flags)
  guard support >= 0 else { return 66 }
  defer { close(support) }
  let backup = openat(support, args[2], flags)
  guard backup >= 0 else { return 66 }
  defer { close(backup) }

  func identity(_ fd: Int32, _ name: String) -> String? {
    var info = stat()
    guard fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0, info.st_uid == getuid(),
      (info.st_mode & S_IFMT) == S_IFDIR
    else { return nil }
    return "\(info.st_dev):\(info.st_ino)"
  }
  var parent = stat(), marker = stat()
  guard fstat(backup, &parent) == 0, parent.st_uid == getuid(), (parent.st_mode & 0o077) == 0,
    fstatat(backup, ".protected-nghimat", &marker, AT_SYMLINK_NOFOLLOW) == 0,
    marker.st_uid == getuid(), (marker.st_mode & S_IFMT) == S_IFREG
  else { return 77 }
  let probe = args[3] == "probe"
  let base = probe ? backup : support
  let active = probe ? ".probe-active" : "NghiMatMac"
  let other = probe ? ".probe-backup" : "data"
  guard identity(base, active) == args[4], identity(backup, other) == args[5] else { return 75 }
  guard renameatx_np(base, active, backup, other, UInt32(RENAME_SWAP)) == 0 else { return 74 }
  guard identity(base, active) == args[5], identity(backup, other) == args[4] else { return 75 }
  return 0
}

// Query only when opening settings or changing the switch. The UI can then
// read the cached service state and the same login-off flag as worker.sh.
struct LoginAgent {
  let db: Files
  let invoke: ([String]) -> String?
  private let label = "vn.cagao.nghimat"
  private let domain = "gui/\(getuid())"

  init(_ db: Files, invoke: (([String]) -> String?)? = nil) {
    self.db = db
    if let invoke {
      self.invoke = invoke
    } else {
      let real = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/NghiMatMac")
      self.invoke = db.root.standardizedFileURL.path == real.standardizedFileURL.path
        ? Self.launchctl : { _ in nil }
    }
  }

  private static func launchctl(_ args: [String]) -> String? {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    process.arguments = args
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do {
      try process.run()
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      process.waitUntilExit()
      guard process.terminationStatus == 0 else { return nil }
      return String(data: data, encoding: .utf8)
    } catch { return nil }
  }

  private var installed: Bool {
    let library = db.root.deletingLastPathComponent().deletingLastPathComponent()
    let plist = library.appendingPathComponent("LaunchAgents/\(label).plist")
    guard db.exists("worker.sh"), db.exists("NghiMat.app/Contents/MacOS/NghiMat"),
      let data = try? Data(contentsOf: plist),
      let config = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
      config["Label"] as? String == label, config["RunAtLoad"] as? Bool == true,
      let args = config["ProgramArguments"] as? [String], args == ["/bin/bash", db.path("worker.sh").path]
    else { return false }
    return true
  }

  func check(enableIfDisabled: Bool = false) -> Bool {
    guard installed else {
      if db.problem.isEmpty { db.problem = "Chưa có mục đăng nhập hợp lệ. Hãy chạy bộ cài Nghỉ Mắt." }
      return false
    }
    guard let states = invoke(["print-disabled", domain]) else {
      if db.problem.isEmpty { db.problem = "Không kiểm tra được mục đăng nhập Nghỉ Mắt." }
      return false
    }
    let disabled = states.split(separator: "\n").contains { line in
      let state = line.filter { !$0.isWhitespace }
      return state.contains("\"\(label)\"=>disabled") || state.contains("\"\(label)\"=>true")
    }
    guard disabled else { return true }
    guard enableIfDisabled else { return false }
    guard invoke(["enable", "\(domain)/\(label)"]) != nil, check() else {
      if db.problem.isEmpty { db.problem = "Không bật được mục đăng nhập Nghỉ Mắt." }
      return false
    }
    return true
  }
}

extension Model {
  func refreshLogin() {
    loginAvailable = LoginAgent(db).check()
    objectWillChange.send()
  }

  func setLogin(_ enabled: Bool) {
    loginAvailable = LoginAgent(db).check(enableIfDisabled: enabled)
    if enabled {
      if loginAvailable { db.remove("login-off") }
    } else {
      db.write("login-off", "1")
    }
    objectWillChange.send()
  }
}

func loginChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let dir = parent.path("login-checks")
  let db = Files(dir.appendingPathComponent("Application Support/NghiMatMac"))
  let fm = FileManager.default
  let agentDir = dir.appendingPathComponent("LaunchAgents")
  let label = "vn.cagao.nghimat"
  var disabled = true, enables = 0, probes = 0
  let agent = LoginAgent(db) { args in
    if args.first == "enable" { enables += 1; disabled = false; return "" }
    probes += 1
    return disabled ? "  \"\(label)\" => disabled" : "\"\(label).other\" => disabled"
  }
  check(!agent.check() && probes == 0 && !db.problem.isEmpty, "Thiếu dịch vụ không báo tự chạy")
  do {
    try fm.createDirectory(at: agentDir, withIntermediateDirectories: true)
    try fm.createDirectory(at: db.path("NghiMat.app/Contents/MacOS"), withIntermediateDirectories: true)
    db.write("worker.sh", "test")
    db.write("NghiMat.app/Contents/MacOS/NghiMat", "test")
    let bytes = try PropertyListSerialization.data(
      fromPropertyList: [
        "Label": label, "RunAtLoad": true, "ProgramArguments": ["/bin/bash", db.path("worker.sh").path],
      ], format: .xml, options: 0)
    try bytes.write(to: agentDir.appendingPathComponent(label + ".plist"))
    db.problem = ""
    check(!agent.check() && enables == 0, "Đọc đúng dịch vụ đã bị vô hiệu hóa")
    check(agent.check(enableIfDisabled: true) && enables == 1 && probes == 3, "Bật lại và xác minh dịch vụ")
    check(agent.check(enableIfDisabled: true) && enables == 1, "Không bật lại dịch vụ đang hoạt động")
    let unavailable = LoginAgent(db) { _ in nil }
    check(!unavailable.check() && !db.problem.isEmpty, "Báo khi không xác minh được dịch vụ")
  } catch { check(false, "Chuẩn bị dữ liệu thử mục đăng nhập") }
}

