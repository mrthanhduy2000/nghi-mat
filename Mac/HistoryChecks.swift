import Foundation

func historyChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let fm = FileManager.default
  func fresh() -> Files {
    let db = Files(parent.path(UUID().uuidString))
    try! fm.createDirectory(at: db.root, withIntermediateDirectories: true)
    db.write("wake-hint.txt", "off")
    return db
  }
  func model(_ db: Files) -> Model {
    let m = Model(db)
    m.silent = true
    m.availability(true)
    return m
  }
  let start = millis() - 1_000_000
  let a = Row(start: start, end: start + 60_000, reason: "Đủ phiên")
  let b = Row(start: start + 60_000, end: start + 140_000, reason: "Tạm dừng")
  let recover = fresh()
  recover.write("history-recovered.json", [a])
  check(recover.loadWorkHistory().rows.count == 1 && recover.exists("history.json"),
        "M08 · Thiếu lịch sử chính vẫn đọc được tệp phục hồi")
  recover.write("history.json", "[]")
  check(recover.loadWorkHistory().rows.isEmpty, "M08 · Không ghép tệp cũ vào mảng rỗng hợp lệ")
  recover.remove("history-recovered.json")
  recover.write("history.json", [a,a,b])
  let dedup = recover.loadWorkHistory().rows
  check(dedup.map(\.start) == [a.start,b.start] && dedup.filter(\.complete).count == 1,
        "M08 · Mốc trùng chỉ cộng một lần")
  recover.write("history.json", [a,a])
  recover.write("history-recovered.json", [b])
  check(recover.loadWorkHistory().rows.count == 1,
        "M08 · Không khôi phục nhầm tệp phụ cũ chỉ vì lịch sử chính có mốc lặp")
  recover.remove("history-recovered.json")
  let broken = #"[{"start":1200,"end":1600,"reason":"Thử } \" [ "},{"start":8000,"end":"#
  recover.write("history.json", broken)
  check(recover.loadWorkHistory().rows.first?.start == 1200,
        "M08 · Tách hàng hoàn chỉnh trước phần JSON bị cắt kể cả dấu ngoặc trong chuỗi")
  let copies = try! fm.contentsOfDirectory(atPath: recover.root.path)
  check(copies.contains { $0.hasPrefix("history.json.bak-") && recover.string($0) == broken },
        "M08 · Giữ tệp gốc khi cứu JSON bị cắt")

  let blocked = fresh()
  for name in [WorkLedger.file, "history.json", "history-recovered.json"] {
    try! fm.createDirectory(at: blocked.path(name), withIntermediateDirectories: false)
  }
  let paused = model(blocked)
  for row in [a,b] {
    paused.active = row.start
    paused.segment = Double(row.end - row.start) / 1000
    paused.finishRow(row.reason)
  }
  check(blocked.exists("pending-work-\(a.start).json") && blocked.exists("pending-work-\(b.start).json")
          && !blocked.problem.isEmpty, "M03 · Hai lần ghi lỗi sinh hai tệp chờ độc lập và cảnh báo")
  blocked.write("active-checkpoint.json", Row(start: b.start, end: b.end - 5000, reason: "Đang đếm"))
  let waiting = model(blocked)
  check(waiting.rows.map(\.end) == [a.end,b.end] && !blocked.exists("active-checkpoint.json"),
        "M03 · Đoạn chờ ưu tiên hơn điểm lưu dang dở cùng mốc")
  blocked.remove(WorkLedger.file)
  blocked.remove("history.json")
  blocked.remove("history-recovered.json")
  waiting.ledger.retry()
  let restored = model(blocked)
  check(restored.rows.count == 2 && restored.rows.reduce(0) { $0 + $1.end - $1.start } == 140000,
        "M03 · Khôi phục đủ 140 giây sau hai lỗi ghi và mở lại")
  check(!blocked.exists("pending-work-\(a.start).json") && !blocked.exists("pending-work-\(b.start).json"),
        "M03 · Chỉ xóa tệp chờ sau khi giao dịch đã hoàn tất")
  blocked.write("pending-work-\(a.start).json", a)
  check(model(blocked).rows.count == 2 && !blocked.exists("pending-work-\(a.start).json"),
        "M03 · Ngắt sau khi lưu trước khi dọn tệp chờ không nhân đôi")
  let migrate = fresh()
  migrate.write("history.json", [a])
  let original = migrate.string("history.json")
  let first = model(migrate)
  first.active = b.start
  first.segment = 80
  first.finishRow(b.reason)
  check(migrate.string("history.json") == original && model(migrate).rows.count == 2
          && migrate.exists(WorkLedger.file), "M12 · Chuyển một lần rồi ghi tăng thêm, giữ nguyên bản cũ")
  let midnight = Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 * 1000)
  let spans = [a,b, Row(start: midnight - 1500, end: midnight, reason: "Đủ phiên"),
               Row(start: midnight - 30000, end: midnight + 10000, reason: "Đủ phiên")]
  let ordinary = totals(spans), fast = historyTotals(spans)
  check(ordinary.keys == fast.keys && ordinary.allSatisfy { fast[$0.key]! == $0.value },
        "M12 · Hai cách tổng hợp khớp khi qua ngày hoặc chạm nửa đêm")

  let clockStore = fresh()
  let clock = WorkLedger(clockStore)
  let stamp = start + 100
  let labels = ["Nghỉ giữa phiên", "Nghỉ giữa phiên".decomposedStringWithCanonicalMapping,
                "Nghỉ giữa phiên"]
  let adjacent = labels.enumerated().map { i, label in
    Row(start: stamp + i, end: stamp + i + 1, reason: label)
  }
  var segments = clock.load()
  try! clock.addImported(adjacent)
  segments += adjacent
  check(clock.availableStart(stamp, in: segments) == stamp + 3,
        "Đồng hồ lùi sau nhập lịch sử tránh cả dãy mốc trùng")
  let reopened = WorkLedger(clockStore)
  segments = reopened.load()
  check(segments.map { Array($0.reason.utf8) } == labels.map { Array($0.utf8) },
        "Nhãn trùng và nhãn Unicode tương đương đều giữ nguyên từng byte khi mở lại")
  let later = Row(start: stamp + 3, end: stamp + 4, reason: "Tạm dừng")
  check(reopened.save(later), "Ghi thêm đoạn sau khi giải phóng bộ nhớ đệm lịch sử")
  segments.append(later)
  check(reopened.availableStart(stamp + 3, in: segments) == stamp + 4
    && reopened.availableStart(stamp + 1, in: segments) == stamp + 4
    && reopened.availableStart(stamp - 1, in: segments) == stamp - 1,
        "Giữ đúng mốc tự do khi mở lại, ghi liên tiếp hoặc chỉnh giờ lùi")

  let yesterday = day(Date(timeIntervalSince1970: Double(midnight - 1) / 1000))
  let boundaryOnly = historyTotals(Array(spans.suffix(2)))
  check(boundaryOnly[yesterday]?.1 == 1 && boundaryOnly[day()]?.1 == 1,
        "Phiên kết thúc đúng 00:00 thuộc ngày chứa mili giây cuối cùng như trên Windows")
  let date = workCalendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 12))!
  check(day(date) == "2026-12-30" && workCalendar.identifier == .gregorian,
        "Khóa ngày dùng dương lịch địa phương thống nhất trên hai hệ điều hành")

  first.recordBreak()
  first.recordAction(.skipped)
  first.recordAction(.snoozed)
  let file = migrate.path("test-archive.json")
  try! first.archive().write(file)
  let archive = try! HistoryArchive.read(file)
  let imported = fresh()
  let m = model(imported)
  let added = try! m.importHistory(archive)
  check(added == 2 && m.breaks.days[day()]?.short == 1 && m.actions.days[day()]?.snoozed == 1,
        "Nhập tệp JSON giữ đoạn làm việc, lượt nghỉ và số lần hoãn")
  check((try? m.importHistory(archive)) == 0 && m.breaks.days[day()]?.short == 1
          && m.actions.days[day()]?.completion == "50%", "Nhập lại không cộng trùng thống kê")
  let overlap = Row(start: a.start - 100, end: b.end + 200, reason: "Chồng lấn")
  check(HistoryArchive(rows: [overlap]).additions(to: [a,b], active: nil).isEmpty,
        "Bỏ đoạn nhập phủ lên nhiều đoạn đang có")
  check(HistoryArchive(rows: [a,b]).additions(to: [], active: b.start).count == 1,
        "Bỏ đoạn nhập chồng lên phần đồng hồ đang chạy")
  let bad = HistoryArchive(rows: [Row(start: 1, end: 0, reason: "Hỏng")])
  check((try? m.importHistory(bad)) == nil && !imported.exists("pending-history-import.json"),
        "Không ghi tệp chờ cho dữ liệu sai")
  let wrongDate = HistoryArchive(rows: [], breaks: BreakLog(since: "2026-02-29"))
  check((try? m.importHistory(wrongDate)) == nil, "Từ chối ngày không tồn tại")
  let future = HistoryArchive(rows: [], actions: ActionLog(since: "9999-01-01"))
  check((try? m.importHistory(future)) == nil, "Từ chối nhật ký thao tác trong tương lai")
  let legacy = try! HistoryArchive.decode(JSONEncoder().encode([a,b]))
  check(legacy.rows.count == 2 && legacy.breaks == nil, "Chuyển tệp cũ không suy diễn lịch sử nghỉ")
  imported.write("pending-history-import.json", archive)
  let after = model(imported)
  check(after.rows.count == 2 && !imported.exists("pending-history-import.json")
          && after.actions.days[day()]?.skipped == 1, "Tiếp tục lần nhập bị gián đoạn đúng một lần")
  let year = after.history(months: 12)
  check(year.count == 12 && Set(year.map(\.id)).count == 12
          && year.last?.actions?.snoozed == 1 && year.last?.breaks?.short == 1,
        "Biểu đồ 12 tháng tách năm và giữ lượt hoãn và nghỉ")
  after.export(true)
  check(imported.string("Tong-ket-nghi-mat-theo-ngay.csv")?.contains("Hoãn,Bỏ qua,Gián đoạn") == true,
        "Xuất CSV có số lần hoãn, bỏ qua và gián đoạn")

  let c = Row(start: b.end, end: b.end + 60_000, reason: "Đủ phiên")
  func seeded() -> Files {
    let db = fresh()
    db.write("history.json", [a])
    let ledger = WorkLedger(db)
    _ = ledger.load()
    precondition(ledger.save(b))
    return db
  }
  // Force the first mismatch to occur after an identical prefix. Both
  // databases must be independently complete after reconciliation.
  func separateStores(_ mainRows: [Row], _ recoveryRows: [Row]) -> Files {
    func store(_ rows: [Row]) -> Files {
      let db = fresh()
      let ledger = WorkLedger(db)
      _ = ledger.load()
      try! ledger.addImported(rows)
      return db
    }
    let main = store(mainRows)
    let mirror = store(recoveryRows)
    main.remove(WorkLedger.recoveryFile)
    try! fm.copyItem(at: mirror.path(WorkLedger.recoveryFile), to: main.path(WorkLedger.recoveryFile))
    return main
  }
  for (primary, mirror) in [([a,b,c], [a,b]), ([a,b], [a,b,c]), ([a,c], [a,b,c]), ([a,b,c], [a,c])] {
    let db = separateStores(primary, mirror)
    let expected = [a.start, b.start, c.start]
    let combined = WorkLedger(db).load().map(\.start)
    // Remove the originally longer copy to prove the shorter one was repaired.
    db.remove(primary.count > mirror.count ? WorkLedger.file : WorkLedger.recoveryFile)
    let repairedStarts = WorkLedger(db).load().map(\.start)
    check(combined == expected && repairedStarts == expected,
          "Hai kho khớp phần đầu vẫn phục hồi đúng đoạn thiếu ở giữa hoặc cuối")
  }
  let changed = Row(start: b.start, end: b.end, reason: "Lý do khác")
  let conflict = separateStores([a,b,c], [a,changed,c])
  let preferred = WorkLedger(conflict).load().map(\.reason)
  let warned = !conflict.problem.isEmpty
  conflict.remove(WorkLedger.file)
  check(preferred == [a.reason,b.reason,c.reason] && warned
          && WorkLedger(conflict).load().map(\.reason) == [a.reason,changed.reason,c.reason],
        "Giữ cả hai lý do khi kho phục hồi lệch sau một đoạn giống nhau")

  let v500 = seeded()
  v500.remove(WorkLedger.recoveryFile)
  check(WorkLedger(v500).load().count == 2 && v500.exists(WorkLedger.recoveryFile),
        "Kho 5.0.0 đã chuyển từ JSON được bổ sung bản phục hồi")
  v500.remove(WorkLedger.file)
  check(WorkLedger(v500).load().map(\.end) == [a.end,b.end],
        "Mất SQLite chính vẫn đủ 140 giây kể cả đoạn thêm sau chuyển đổi")
  v500.remove(WorkLedger.recoveryFile)
  check(WorkLedger(v500).load().count == 2, "Kho chính tái tạo có đủ cả hai đoạn")

  let empty = seeded()
  empty.write(WorkLedger.file, "")
  check(WorkLedger(empty).load().count == 2, "SQLite rỗng không che các đoạn ở kho phục hồi")
  let damaged = seeded()
  damaged.write(WorkLedger.file, "not a database")
  let fallback = WorkLedger(damaged)
  check(fallback.load().count == 2 && !damaged.problem.isEmpty && fallback.save(c)
          && damaged.string(WorkLedger.file) == "not a database",
        "Kho chính hỏng vẫn ghi thêm và giữ nguyên bản lỗi")
  check(WorkLedger(damaged).load().map(\.start) == [a.start,b.start,c.start],
        "Dữ liệu ghi bổ sung vào kho phục hồi tồn tại sau mở lại")
  let alternate = seeded()
  alternate.write(WorkLedger.recoveryFile, "damaged")
  let solo = WorkLedger(alternate)
  check(solo.load().count == 2 && solo.save(c) && WorkLedger(alternate).load().count == 3
          && alternate.string(WorkLedger.recoveryFile) == "damaged",
        "Hỏng kho phục hồi không cản lưu vào SQLite chính")
  let live = seeded()
  let opened = WorkLedger(live)
  _ = opened.load()
  live.remove(WorkLedger.file)
  check(opened.save(c) && WorkLedger(live).load().count == 3,
        "Mất tệp chính khi đang chạy vẫn giữ đủ 200 giây")

  let retry = seeded()
  retry.remove(WorkLedger.recoveryFile)
  try! fm.moveItem(at: retry.path(WorkLedger.file), to: retry.path("offline"))
  try! fm.createDirectory(at: retry.path(WorkLedger.file), withIntermediateDirectories: false)
  retry.write("pending-work-\(b.start).json", b)
  retry.write("pending-work-\(c.start).json", c)
  let queue = WorkLedger(retry)
  _ = queue.load()
  retry.remove(WorkLedger.file)
  try! fm.moveItem(at: retry.path("offline"), to: retry.path(WorkLedger.file))
  queue.retry()
  check(!retry.exists("pending-work-\(b.start).json") && !retry.exists("pending-work-\(c.start).json")
          && WorkLedger(retry).load().count == 3,
        "Khôi phục quyền ghi khi đang chạy, đoạn trùng không làm kẹt đoạn mới")

  let partial = fresh()
  partial.write("pending-history-import.json", "{")
  partial.write("break-counts.json", """
    {"since":"2020-01-01","days":{"2020-01-05":{"short":2,"medium":1,"long":0,"lunch":0},
     "2020-01-06":{"short":-2,"medium":1,"long":0,"lunch":0}}}
    """)
  partial.write("break-actions.json", """
    {"since":"2020-01-01","days":{"2020-01-05":{"snoozed":1,"skipped":2},"2020-01-06":false}}
    """)
  let repaired = model(partial)
  check(repaired.breaks.days["2020-01-05"]?.total == 3
          && repaired.actions.days["2020-01-05"]?.skipped == 2
          && repaired.breaks.days.count == 1 && repaired.actions.days.count == 1,
        "Tách ngày lỗi, vẫn giữ ba lượt nghỉ và hai lần bỏ qua của ngày hợp lệ")
  let kept = try! fm.contentsOfDirectory(atPath: partial.root.path)
  check(kept.contains { $0.hasPrefix("pending-history-import.json.damaged-") && partial.string($0) == "{" }
          && (try? repaired.importHistory(HistoryArchive(rows:[a]))) == 1,
        "Tệp nhập lỗi được giữ riêng, không chặn lần nhập tiếp theo")
  check(model(partial).breaks.days["2020-01-05"]?.total == 3
          && model(partial).actions.days["2020-01-05"]?.skipped == 2,
        "Các ngày được cứu vẫn còn khi mở lại")
}
