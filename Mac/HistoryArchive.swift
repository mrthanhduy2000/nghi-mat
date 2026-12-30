import Foundation

struct HistoryArchive: Codable {
  static let maxBytes = 64 * 1024 * 1024
  var version = 1
  var rows: [Row]
  var breaks: BreakLog?
  var actions: ActionLog?

  static func decode(_ data: Data, now: Int = millis()) throws -> HistoryArchive {
    guard data.count <= maxBytes else { throw HistoryError.large }
    let decoder = JSONDecoder()
    let archive: HistoryArchive
    if let legacy = try? decoder.decode([Row].self, from: data) {
      archive = HistoryArchive(rows: legacy)
    } else if let decoded = try? decoder.decode(HistoryArchive.self, from: data) {
      archive = decoded
    } else { throw HistoryError.invalid }
    let latest = day(Date(timeIntervalSince1970: Double(now) / 1000 + 86_400))
    guard archive.version == 1, archive.rows.count <= 500_000,
          archive.breaks?.valid != false, archive.actions?.valid != false,
          (archive.breaks?.since ?? "") <= latest, (archive.actions?.since ?? "") <= latest,
          archive.breaks?.days.keys.allSatisfy({ $0 <= latest }) != false,
          archive.actions?.days.keys.allSatisfy({ $0 <= latest }) != false,
          archive.rows.allSatisfy({ row in
            row.valid && row.end <= now + 60_000 && (1...512).contains(row.reason.utf8.count)
              && row.reason.rangeOfCharacter(from: .controlCharacters) == nil
          }) else { throw HistoryError.invalid }
    return archive
  }

  static func read(_ url: URL) throws -> HistoryArchive {
    let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
    guard info.isRegularFile == true else { throw HistoryError.invalid }
    guard let size = info.fileSize, size <= maxBytes else { throw HistoryError.large }
    return try decode(Data(contentsOf: url))
  }

  func write(_ url: URL) throws {
    let bytes = try JSONEncoder().encode(self)
    _ = try Self.decode(bytes)
    try bytes.write(to: url, options: .atomic)
    guard try Data(contentsOf: url) == bytes else { throw CocoaError(.fileWriteUnknown) }
  }

  // Prefer local segments, skip exact duplicates and overlaps, even when a
  // user imports the same laptop backup more than once.
  func additions(to current: [Row], active: Int?) -> [Row] {
    let local = current.sorted { $0.start < $1.start }
    var result = [Row](), i = 0, through = 0
    let incoming = rows.sorted {
      $0.start == $1.start ? $0.end > $1.end : $0.start < $1.start
    }
    for row in incoming {
      if let active, row.end > active { continue }
      while i < local.count && local[i].start < row.start {
        through = max(through, local[i].end)
        i += 1
      }
      if row.start < through || (i < local.count && local[i].start < row.end) { continue }
      result.append(row)
      through = row.end
    }
    return result
  }
}

enum HistoryError: LocalizedError {
  case large, invalid, write, pending, protected
  var errorDescription: String? {
    switch self {
    case .large: return "Tệp lớn hơn giới hạn 64 MB."
    case .invalid: return "Định dạng, ngày, số lượt hoặc đoạn làm việc không hợp lệ."
    case .write: return "Chưa ghi xong lịch sử. Đã giữ tệp chờ để thử lại khi mở ứng dụng."
    case .pending: return "Còn lần nhập chưa hoàn tất. Hãy kiểm tra quyền ghi và mở lại ứng dụng."
    case .protected: return "Hãy chọn nơi lưu bên ngoài thư mục dữ liệu của Nghỉ Mắt."
    }
  }
}

private let stagingFile = "pending-history-import.json"
extension Model {
  func archive() -> HistoryArchive {
    HistoryArchive(rows: rows + [row("Chuyển lịch sử")].compactMap { $0 },
                   breaks: breaks, actions: actions)
  }

  func retryHistoryImport() {
    guard db.exists(stagingFile) else { return }
    do {
      let archive = try HistoryArchive.read(db.path(stagingFile))
      _ = try applyHistory(archive)
    } catch HistoryError.invalid, HistoryError.large {
      // A malformed payload cannot succeed by retrying. Keep its original
      // bytes outside the automatic queue so a valid import can still run.
      let source = db.path(stagingFile)
      guard (try? source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
            (try? FileManager.default.moveItem(at: source,
              to: db.path(stagingFile + ".damaged-" + UUID().uuidString))) != nil
      else {
        db.problem = "Tệp nhập đang chờ bị lỗi. Chưa thể tách riêng tệp này."
        return
      }
      db.problem = "Đã giữ riêng tệp nhập bị lỗi. Có thể chọn lại tệp JSON."
    } catch {
      db.problem = "Chưa thể hoàn tất lần nhập trước. " + error.localizedDescription
    }
  }

  // The staging file is removed only when both the work transaction and
  // the daily summaries are durable. Replaying the merge is idempotent.
  @discardableResult func importHistory(_ incoming: HistoryArchive) throws -> Int {
    retryHistoryImport()
    guard !db.exists(stagingFile) else { throw HistoryError.pending }
    // write validates the encoded archive before performing the atomic save.
    try incoming.write(db.path(stagingFile))
    return try applyHistory(incoming)
  }

  private func applyHistory(_ archive: HistoryArchive) throws -> Int {
    let fresh = archive.additions(to: rows, active: active)
    do { try ledger.addImported(fresh) } catch { throw HistoryError.write }
    rows.append(contentsOf: fresh)
    rows.sort { $0.start < $1.start }
    byDay = historyTotals(rows)
    if let log = archive.breaks { breaks.merge(log) }
    if let log = archive.actions { actions.merge(log) }
    guard db.saveCounts("break-counts.json", breaks),
          db.saveCounts("break-actions.json", actions)
    else { throw HistoryError.write }
    db.remove(stagingFile)
    objectWillChange.send()
    return fresh.count
  }
}
