import Combine
import Foundation

func lowMemoryChecks(_ parent: Files, check: (Bool, String) -> Void) {
  let folder = parent.root.appendingPathComponent("memory", isDirectory: true)
  try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let model = Model(Files(folder))
  model.silent = true
  model.availability(true)
  model.beginFreshWork()
  var global = 0, ticks = 0, reads = 0
  let subscriptions = [
    model.objectWillChange.sink { global += 1 },
    model.clockPulse.objectWillChange.sink { ticks += 1 },
    model.sensorPulse.objectWillChange.sink { reads += 1 },
  ]
  defer { subscriptions.forEach { $0.cancel() } }
  check(model.checked == "Chưa có mẫu", "Không tự tạo thời điểm đọc nắp máy")
  let stamp = Date()
  model.checkedAt = stamp
  for _ in 1...60 { model.sensorPulse.send() }
  check(model.checked == stamp.formatted(date: .omitted, time: .standard) && reads == 60
        && global == 0 && ticks == 0, "Đọc nắp máy độc lập với đồng hồ và giao diện cài đặt")
  let week = model.history(days: 7), months = model.history(months: 12)
  let initial = model.liveWorkMS
  for _ in 1...60 { model.step(model.last + 1); model.clockPulse.send() }
  check(ticks == 60 && global == 0 && reads == 60, "Đếm 60 giây không làm mới cả cửa sổ")
  for (base, reference) in [(week, model.history(days: 7)), (months, model.history(months: 12))] {
    let adjusted = updatingLastPeriod(base, change: model.liveWorkMS - initial)
    check(adjusted.map(\.workMS) == reference.map(\.workMS) && adjusted.map(\.id) == reference.map(\.id)
          && adjusted.last!.workMS == base.last!.workMS + 60000,
          "Biểu đồ trực tiếp khớp kết quả tính lại cho \(base.count) cột")
  }
  check(updatingLastPeriod([], change: 1000).isEmpty, "Biểu đồ trống không tự tạo lịch sử")
  model.set(.midpoint, 20)
  check(global > 0, "Đổi giai đoạn vẫn làm mới toàn bộ trạng thái")
  for name in ["Mist", "Wood", "Bell", "Start"] {
    let wave = try! Chime(name)
    let values = wave.envelope(bins: 42)
    check(values.count == 42 && values.max() == 1 && values.allSatisfy { (0...1).contains($0) }
          && wave.envelope(bins: 0).isEmpty, name + " · dạng sóng đúng tỷ lệ")
  }
  let bad = folder.appendingPathComponent("invalid.wav")
  var bytes = try! Data(contentsOf: Bundle.main.url(forResource: "Mist", withExtension: "wav")!)
  bytes[22] = 2
  for invalid in [Data(), bytes.prefix(44), bytes.dropLast(2), bytes] {
    try! invalid.write(to: bad)
    check((try? Chime(contentsOf: bad)) == nil, "Bỏ qua WAV bị hỏng hoặc sai định dạng")
  }
}
