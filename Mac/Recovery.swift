import Foundation

// One malformed element must not hide the other years in the same JSON array.
// Decode an optional row in its own container so a failed decode still advances.
private struct HistoryEntry: Decodable {
  let row: Row?
  init(from decoder: Decoder) { row = try? Row(from: decoder) }
}

private func salvage(_ data: Data) -> [Row] {
  if let entries = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
    return entries.compactMap(\.row).filter(\.valid)
  }
  // A power cut can leave an unterminated JSON array. Decode only complete
  // objects at its top level. Braces inside reasons and nested objects do
  // not count as row boundaries.
  guard let first = data.firstIndex(where: { ![9,10,13,32].contains($0) }),
    data[first] == 91 else { return [] }
  var rows = [Row](), quoted = false, escaped = false, depth = 0, start: Int?
  let decoder = JSONDecoder()
  for i in first..<data.endIndex {
    let b = data[i]
    if quoted {
      if escaped { escaped = false }
      else if b == 92 { escaped = true }
      else if b == 34 { quoted = false }
      continue
    }
    if b == 34 { quoted = true }
    else if b == 123 || b == 91 {
      if depth == 1 && b == 123 { start = i }
      depth += 1
    } else if b == 125 || b == 93 {
      depth -= 1
      if depth <= 0 { break }
      if depth == 1, let first = start {
        if b == 125, let row = try? decoder.decode(Row.self, from: data[first...i]), row.valid {
          rows.append(row)
        }
        start = nil
      }
    }
  }
  return rows
}

extension Files {
  // 3.1–3.2 left the original in place and continued writing to the secondary
  // file. A healthy primary (including an intentionally empty array) always wins.
  // An empty destination signals that the caller must retain its checkpoint.
  func loadWorkHistory() -> (rows: [Row], name: String) {
    let primary = "history.json"
    let secondary = "history-recovered.json"
    guard exists(primary) || exists(secondary) else { return ([], primary) }
    guard let data = try? Data(contentsOf: path(primary)) else {
      problem = "Không đọc được lịch sử. Đã giữ nguyên tệp gốc."
      if !exists(secondary) { return ([], secondary) }
      guard let backup = try? Data(contentsOf: path(secondary)) else { return ([], "") }
      var seen = Set<Int>()
      let rows = salvage(backup).filter { seen.insert($0.start).inserted }
      if !exists(primary) && !rows.isEmpty && write(primary, rows) {
        problem = "Đã khôi phục \(rows.count) đoạn từ tệp phụ và giữ nguyên tệp đó."
        return (rows, primary)
      }
      if let original = try? JSONDecoder().decode([Row].self, from: backup),
        original.count == rows.count {
        return (rows, secondary)
      }
      return (rows, "")
    }
    let decoded = try? JSONDecoder().decode([Row].self, from: data)
    let intact = decoded?.allSatisfy(\.valid) == true
    var seen = Set<Int>()
    var rows = (decoded ?? salvage(data)).filter { $0.valid && seen.insert($0.start).inserted }
    if intact && rows.count == decoded?.count { return (rows, primary) }
    // Duplicates in an otherwise intact primary do not imply the secondary
    // contains newer work. Avoid reviving an abandoned log on deduplication.
    if !intact && exists(secondary) {
      guard let olderRecovery = try? Data(contentsOf: path(secondary)) else {
        problem = "Không đọc được tệp phục hồi. Đã giữ nguyên cả hai tệp lịch sử."
        return (rows, "")
      }
      // The legacy secondary log only collected work after the primary failed.
      // Reject an older, overlapping or conflicting copy of an existing session.
      var boundary = rows.map(\.end).max() ?? 0
      for row in salvage(olderRecovery).sorted(by: { $0.start < $1.start })
      where row.start >= boundary && seen.insert(row.start).inserted {
        rows.append(row)
        boundary = row.end
      }
    }
    rows.sort { $0.start < $1.start }
    do {
      try preserveHistory(data, named: primary)
      guard try Data(contentsOf: path(primary)) == data else {
        problem = "Lịch sử vừa thay đổi. Đã dừng phục hồi để giữ dữ liệu."
        return (rows, "")
      }
    } catch {
      problem = "Chưa sao lưu được lịch sử. Đã giữ nguyên tệp gốc."
      return (rows, "")
    }
    guard write(primary, rows) else { return (rows, "") }
    problem = "Đã khôi phục \(rows.count) đoạn làm việc và giữ bản sao của lịch sử cũ."
    return (rows, primary)
  }

  func preserveHistory(_ data: Data, named name: String) throws {
    let prefix = name + ".bak-"
    let files = try FileManager.default.contentsOfDirectory(atPath: root.path)
    for file in files where file.hasPrefix(prefix) {
      if (try? Data(contentsOf: path(file))) == data { return }
    }
    let backup = path(prefix + UUID().uuidString)
    try data.write(to: backup, options: .withoutOverwriting)
    guard try Data(contentsOf: backup) == data else { throw CocoaError(.fileWriteUnknown) }
  }
}

func recoveryChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let db = Files(parent.path("recovery-checks"))
  let fm = FileManager.default
  try! fm.createDirectory(at: db.root, withIntermediateDirectories: true)
  let primary = "history.json"
  let secondary = "history-recovered.json"
  func backups() -> [String] {
    (try! fm.contentsOfDirectory(atPath: db.root.path)).filter { $0.hasPrefix("history.json.bak-") }
  }
  let damaged = """
    [{"start":1000,"end":1500,"reason":"Đủ phiên"},
     null, {"end":"bad"}, {"start":2000,"end":1999,"reason":"Sai"},
     {"start":3000,"end":4000,"reason":"Tạm dừng"}]
    """
  db.write(primary, damaged)
  db.write(
    secondary,
    [
      Row(start: 1000, end: 1900, reason: "Cũ"),
      Row(start: 3500, end: 4200, reason: "Chồng lấn"),
      Row(start: 4000, end: 5000, reason: "Thêm"),
      Row(start: 4000, end: 5100, reason: "Trùng"),
    ])
  let result = db.loadWorkHistory()
  check(
    result.name == primary && result.rows.map(\.start) == [1000, 3000, 4000],
    "Gỡ bản ghi hỏng, giữ đoạn hợp lệ và ghép lịch sử phục hồi một lần")
  check(
    result.rows.first?.complete == true && result.rows.first?.end == 1500,
    "Bản ghi chính có ưu tiên khi trùng mốc")
  check(
    backups().count == 1 && db.string(backups()[0]) == damaged,
    "Giữ nguyên nội dung lịch sử lỗi trước khi sửa")
  check(
    db.loadWorkHistory().rows.count == 3 && backups().count == 1,
    "Mở lại không nhân đôi nhật ký và bản sao")
  db.write(primary, damaged)
  check(
    db.loadWorkHistory().rows.count == 3 && backups().count == 1,
    "Dùng lại bản sao nếu nội dung lỗi không đổi")
  db.write(primary, "[]")
  check(
    db.loadWorkHistory().rows.isEmpty && db.string(primary) == "[]",
    "Không đưa dữ liệu phục hồi cũ vào lịch sử chính hợp lệ")
  db.write(primary, "{")
  db.write(secondary, [Row(start: 9000, end: 10000, reason: "Đủ phiên")])
  check(
    db.loadWorkHistory().rows.first?.start == 9000 && backups().count == 2,
    "Đọc tệp dự phòng khi lịch sử chính hỏng cú pháp")
  db.remove(primary)
  try! fm.createDirectory(at: db.path(primary), withIntermediateDirectories: false)
  check(
    db.loadWorkHistory().name == secondary && fm.fileExists(atPath: db.path(primary).path),
    "Không ghi đè nguồn không đọc được")
  db.remove(secondary)
  try! fm.createDirectory(at: db.path(secondary), withIntermediateDirectories: false)
  check(db.loadWorkHistory().name.isEmpty, "Ngừng ghi lịch sử nếu cả hai nguồn đều không đọc được")
  historyChecks(parent, check: check)
}
