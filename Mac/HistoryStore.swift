import Foundation
import SQLite3

// Rollback-journal mode keeps a cleanly closed library in a single file. All
// writers are serialized by the application's instance lock. Never wait on
// an external writer on the timer thread. Queue individual rows instead.
private enum StoreError: Error { case unavailable, conflict, invalid }

private final class WorkDatabase {
  private let handle: OpaquePointer
  init(_ path: String) throws {
    var db: OpaquePointer?
    let mode = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOFOLLOW
    guard sqlite3_open_v2(path, &db, mode, nil) == SQLITE_OK, let db else {
      sqlite3_close(db)
      throw StoreError.unavailable
    }
    handle = db
    // Startup scans are sequential. Do not fill two multi-megabyte page
    // caches for a workload that only appends one row every few minutes.
    try run("PRAGMA trusted_schema=OFF; PRAGMA cache_size=-64")
    // Do not create a fresh empty table inside an already migrated or
    // unknown database. A missing table is a recovery condition.
    let initialized = try migrated()
    try run("PRAGMA journal_mode=DELETE; PRAGMA synchronous=FULL")
    if !initialized { try run("""
      CREATE TABLE IF NOT EXISTS work (
        start INTEGER PRIMARY KEY CHECK(start > 0),
        finish INTEGER NOT NULL CHECK(finish > start AND finish-start <= 86400000),
        reason TEXT NOT NULL
      )
      """) }
    let integrity = try statement("PRAGMA quick_check(1)")
    defer { sqlite3_finalize(integrity) }
    guard sqlite3_step(integrity) == SQLITE_ROW, let status = sqlite3_column_text(integrity, 0),
          String(cString: status) == "ok" else { throw StoreError.invalid }
  }
  deinit { sqlite3_close(handle) }
  private func run(_ sql: String) throws {
    guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw StoreError.unavailable }
  }
  private func statement(_ sql: String) throws -> OpaquePointer {
    var result: OpaquePointer?
    guard sqlite3_prepare_v2(handle, sql, -1, &result, nil) == SQLITE_OK, let result
    else { throw StoreError.unavailable }
    return result
  }
  func migrated() throws -> Bool {
    let s = try statement("PRAGMA user_version")
    defer { sqlite3_finalize(s) }
    guard sqlite3_step(s) == SQLITE_ROW else { throw StoreError.unavailable }
    switch sqlite3_column_int(s, 0) {
    case 0: return false
    case 1: return true
    default: throw StoreError.invalid
    }
  }
  func rows(matching reference: [Row]? = nil) throws -> [Row] {
    let s = try statement("SELECT start,finish,reason FROM work ORDER BY start")
    defer {
      sqlite3_finalize(s)
      // Both stores are scanned on launch. Drop the scan pages before
      // waiting for the next individual write several minutes later.
      sqlite3_db_release_memory(handle)
    }
    // Validate both stores independently. Share identical arrays, only
    // materializing a second one if the recovery store has diverged.
    var result = [Row]()
    var matched = 0
    var reasons = [String: String]()
    while true {
      switch sqlite3_step(s) {
      case SQLITE_DONE:
        if let reference, matched == reference.count, result.isEmpty { return reference }
        if let reference, matched > 0 { return Array(reference.prefix(matched)) }
        return result
      case SQLITE_ROW:
        guard sqlite3_column_type(s, 0) == SQLITE_INTEGER,
          sqlite3_column_type(s, 1) == SQLITE_INTEGER,
          sqlite3_column_type(s, 2) == SQLITE_TEXT,
          let reason = sqlite3_column_text(s, 2),
          let text = String(validatingUTF8: UnsafeRawPointer(reason).assumingMemoryBound(to: CChar.self)),
          text.utf8.count == Int(sqlite3_column_bytes(s, 2))
        else { throw StoreError.invalid }
        // Reuse repeated labels, but keep byte-distinct imported text intact
        // even when Swift considers two Unicode representations equivalent.
        let label: String
        if text.utf8.count <= 15 {
          // Swift stores short strings inline on 64-bit macOS.
          label = text
        } else if let saved = reasons[text], saved.utf8.elementsEqual(text.utf8) {
          label = saved
        } else {
          label = text
          if reasons.count < 64 { reasons[text] = text }
        }
        let row = Row(start: Int(sqlite3_column_int64(s, 0)),
                      end: Int(sqlite3_column_int64(s, 1)),
                      reason: label)
        guard row.valid else { throw StoreError.invalid }
        if let reference, result.isEmpty {
          if matched < reference.count, row.equals(reference[matched]),
             row.reason.utf8.elementsEqual(reference[matched].reason.utf8) {
            matched += 1
            continue
          }
          result = Array(reference.prefix(matched))
          matched = 0
        }
        guard result.last?.start != row.start else { throw StoreError.invalid }
        result.append(row)
      default: throw StoreError.unavailable
      }
    }
  }
  // INSERT is deliberately strict. An unexpected duplicate rolls back the
  // whole batch, leaving the source available for inspection.
  func insert(_ rows: [Row], migration: Bool = false) throws {
    guard !rows.isEmpty || migration else { return }
    let s = try statement("INSERT INTO work(start,finish,reason) VALUES(?,?,?)")
    defer {
      sqlite3_finalize(s)
      if rows.count > 1 { sqlite3_db_release_memory(handle) }
    }
    try run("BEGIN IMMEDIATE")
    do {
      for row in rows {
        guard row.valid && !row.reason.utf8.contains(0) else { throw StoreError.invalid }
        sqlite3_reset(s)
        guard sqlite3_bind_int64(s, 1, Int64(row.start)) == SQLITE_OK,
          sqlite3_bind_int64(s, 2, Int64(row.end)) == SQLITE_OK
        else { throw StoreError.unavailable }
        let status = row.reason.withCString { ptr -> Int32 in
          guard sqlite3_bind_text(s, 3, ptr, -1, nil) == SQLITE_OK else { return SQLITE_ERROR }
          let result = sqlite3_step(s)
          sqlite3_clear_bindings(s)
          return result
        }
        guard status == SQLITE_DONE else { throw StoreError.conflict }
      }
      if migration { try run("PRAGMA user_version=1") }
      try run("COMMIT")
    } catch {
      try? run("ROLLBACK")
      throw error
    }
  }
}

private extension Row {
  func equals(_ row: Row) -> Bool {
    start == row.start && end == row.end && reason == row.reason
  }
}

final class WorkLedger {
  private let db: Files
  private var database: WorkDatabase?
  private var recovery: WorkDatabase?
  private var latestStart = 0
  private var waiting = [Int: Row]()
  private var lastWarning = ""
  static let file = "history-v5.sqlite"
  static let recoveryFile = "history-v5-recovery.sqlite"
  private static let prefix = "pending-work-"
  private func queueName(_ start: Int) -> String { "\(Self.prefix)\(start).json" }

  init(_ files: Files) { db = files }
  // A backwards wall-clock adjustment or two starts in one millisecond
  // must not turn two different live segments into one checkpoint.
  func availableStart(_ proposed: Int, in rows: [Row]) -> Int {
    // The model already keeps every segment. Only build a temporary index
    // when time goes backwards or two segments start in one millisecond.
    guard proposed <= latestStart else { return proposed }
    let starts = Set(rows.lazy.map(\.start))
    var t = proposed
    while starts.contains(t) { t += 1 }
    return t
  }
  private func readStore(_ name: String, matching reference: [Row]? = nil) throws -> (store: WorkDatabase, rows: [Row], migrated: Bool) {
    // /var and /tmp are directory symlinks on macOS. Canonicalize the
    // parent only so SQLITE_OPEN_NOFOLLOW still rejects a linked database.
    // URL.resolvingSymlinksInPath() may abbreviate /private/var as /var.
    guard let parent = realpath(db.root.path, nil) else { throw StoreError.unavailable }
    defer { free(parent) }
    let fresh = try WorkDatabase(String(cString: parent) + "/" + name)
    return (fresh, try fresh.rows(matching: reference), try fresh.migrated())
  }
  // Replicate only new work, never replace a source that failed validation.
  // A crash between commits is reconciled by start time on the next open.
  // Legacy JSON is a migration input, never a snapshot of post-migration work.
  private func reconcile() -> [Row] {
    let primary = try? readStore(Self.file)
    let original = try? db.path(Self.file).resourceValues(forKeys: [.isRegularFileKey])
    let mirror = primary != nil || db.exists(Self.recoveryFile) || original?.isRegularFile == true
      ? try? readStore(Self.recoveryFile, matching: primary?.rows) : nil
    database = primary?.store
    recovery = mirror?.store
    var rows = primary?.rows ?? mirror?.rows ?? []
    let initialized = primary?.migrated == true || mirror?.migrated == true
    let legacy = initialized ? nil : db.loadWorkHistory()
    var conflict = false
    if let primary, let mirror, !primary.rows.elementsEqual(mirror.rows, by: { $0.equals($1) }) {
      let byStart = Dictionary(uniqueKeysWithValues: primary.rows.map { ($0.start, $0) })
      for row in mirror.rows {
        if let existing = byStart[row.start] {
          if !existing.equals(row) { conflict = true }
        } else { rows.append(row) }
      }
    }
    if let legacy {
      let existing = Set(rows.map(\.start))
      rows += legacy.rows.filter { !existing.contains($0.start) }
    }
    let migrated = initialized || legacy?.name == "history.json"
    func seed(_ store: WorkDatabase, _ existing: [Row], _ ready: Bool) throws {
      let mark = !ready && migrated
      if rows.count == existing.count && !mark { return }
      let keys = Set(existing.map(\.start))
      try store.insert(rows.filter { !keys.contains($0.start) }, migration: mark)
    }
    if let primary {
      do { try seed(primary.store, primary.rows, primary.migrated) }
      catch { database = nil }
    }
    if let mirror {
      do { try seed(mirror.store, mirror.rows, mirror.migrated) }
      catch { recovery = nil }
    }
    if database == nil && recovery == nil {
      db.problem = "Chưa mở được kho lịch sử. Chỉ hiển thị dữ liệu cũ và các đoạn đang chờ."
    } else if database == nil {
      db.problem = "Kho chính chưa đọc được. Đang dùng kho phục hồi và giữ nguyên tệp chính."
    } else if recovery == nil {
      db.problem = "Chỉ ghi được kho lịch sử chính. Nên xuất JSON để lưu riêng."
    } else if conflict {
      db.problem = "Hai kho có đoạn trùng mốc nhưng khác nội dung. Hiển thị bản chính và giữ cả hai."
    } else if let primary, initialized && rows.count > primary.rows.count {
      db.problem = "Đã phục hồi \(rows.count - primary.rows.count) đoạn còn thiếu trong kho chính."
    }
    return rows
  }
  private func persist(_ rows: [Row]) throws {
    if database == nil && recovery == nil { _ = reconcile() }
    if let primary = database {
      do { try primary.insert(rows) }
      catch { database = nil }
    }
    if let mirror = recovery {
      do { try mirror.insert(rows) }
      catch { recovery = nil }
    }
    guard database != nil || recovery != nil else { throw StoreError.unavailable }
    if database == nil || recovery == nil {
      db.problem = "Lịch sử chỉ ghi được vào một kho. Nên xuất JSON và kiểm tra quyền ghi."
    }
  }
  func load() -> [Row] {
    var rows = reconcile()
    let files = (try? FileManager.default.contentsOfDirectory(atPath: db.root.path)) ?? []
    let queued = files.filter { $0.hasPrefix(Self.prefix) && $0.hasSuffix(".json") }
    var starts = queued.isEmpty ? Set<Int>() : Set(rows.lazy.map(\.start))
    for name in queued {
      guard let bytes = try? Data(contentsOf: db.path(name)),
        let row = try? JSONDecoder().decode(Row.self, from: bytes),
        row.valid && queueName(row.start) == name else {
        db.problem = "Có đoạn chờ bị lỗi. Đã giữ nguyên tệp để phục hồi."
        continue
      }
      if starts.insert(row.start).inserted {
        rows.append(row)
        waiting[row.start] = row
      } else if (database != nil || recovery != nil) && rows.contains(where: { $0.equals(row) }) {
        db.remove(name)
      } else {
        db.problem = "Có đoạn chờ trùng mốc nhưng khác nội dung. Đã giữ cả hai bản."
      }
    }
    retry()
    if var row: Row = db.read("active-checkpoint.json"), row.valid {
      if row.reason == "Đang đếm" { row.reason = "Khôi phục sau gián đoạn" }
      if !rows.contains(where: { $0.start == row.start }) {
        rows.append(row)
        if save(row) { db.remove("active-checkpoint.json") }
      } else {
        // A finalized row or its durable pending copy takes precedence.
        db.remove("active-checkpoint.json")
      }
    }
    rows.sort { $0.start < $1.start }
    latestStart = rows.last?.start ?? 0
    return rows
  }
  private func warn(_ text: String) {
    lastWarning = text
    db.problem = text
  }
  func retry() {
    guard !waiting.isEmpty else { return }
    do {
      var pending = Array(waiting.values)
      if database == nil && recovery == nil {
        let persisted = reconcile()
        guard database != nil || recovery != nil else { throw StoreError.unavailable }
        let byStart = Dictionary(uniqueKeysWithValues: persisted.map { ($0.start, $0) })
        pending = pending.filter { row in
          guard let saved = byStart[row.start] else { return true }
          if !saved.equals(row) {
            db.problem = "Có đoạn chờ khác nội dung tại cùng mốc. Đã giữ lại tệp chờ."
            waiting.removeValue(forKey: row.start)
          }
          return false
        }
      }
      try persist(pending)
      pending = Array(waiting.values)
      waiting.removeAll()
      for row in pending {
        let name = queueName(row.start)
        guard db.exists(name) else { continue }
        // Never erase a malformed or replaced pending file after a retry.
        guard let data = try? Data(contentsOf: db.path(name)),
          let saved = try? JSONDecoder().decode(Row.self, from: data), saved.equals(row) else {
          db.problem = "Tệp chờ vừa thay đổi. Đã giữ cả hai bản."
          continue
        }
        db.remove(name)
      }
      if db.problem == lastWarning { db.problem = "" }
    } catch {
      warn("Đang chờ ghi \(waiting.count) đoạn vào kho lịch sử. Ứng dụng sẽ tự thử lại.")
    }
  }
  // Commit is the durability boundary. A failed INSERT leaves each segment
  // in a separate verified file, independent of the ongoing timer checkpoint.
  func save(_ row: Row) -> Bool {
    latestStart = max(latestStart, row.start)
    retry()
    do {
      try persist([row])
      return true
    } catch {
      waiting[row.start] = row
      let name = queueName(row.start)
      if !db.exists(name), db.write(name, row),
        let saved: Row = db.read(name), saved.equals(row) {
        warn("Đã giữ riêng \(waiting.count) đoạn. Sẽ tự nhập lại khi ghi được lịch sử.")
        return true
      }
      warn("Không lưu được một số đoạn làm việc. Kiểm tra dung lượng và quyền ghi trước khi thoát.")
      return false
    }
  }
  func addImported(_ rows: [Row]) throws {
    retry()
    guard waiting.isEmpty else { throw StoreError.unavailable }
    try persist(rows)
    if let newest = rows.lazy.map(\.start).max() { latestStart = max(latestStart, newest) }
  }
}

// The common case requires one calendar lookup per day, not per segment.
// Let totals(_:) split cross-midnight work and respect DST and local time.
func historyTotals(_ rows: [Row]) -> [String: (Int, Int)] {
  var days = [String: (Int, Int)]()
  var first = 0, next = 0, key = ""
  let calendar = workCalendar
  for row in rows where row.valid {
    if row.start < first || row.start >= next {
      let date = Date(timeIntervalSince1970: Double(row.start) / 1000)
      guard let interval = calendar.dateInterval(of: .day, for: date) else { continue }
      key = day(date)
      first = Int(interval.start.timeIntervalSince1970 * 1000)
      next = Int(interval.end.timeIntervalSince1970 * 1000)
    }
    if row.end < next {
      days[key, default: (0, 0)].0 += row.end - row.start
      if row.complete { days[key, default: (0, 0)].1 += 1 }
    } else {
      for (date, value) in totals([row]) {
        days[date, default: (0, 0)].0 += value.0
        days[date, default: (0, 0)].1 += value.1
      }
    }
  }
  return days
}
