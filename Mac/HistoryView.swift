import SwiftUI
import UniformTypeIdentifiers

private enum HistoryMetric: CaseIterable {
  case work, sessions, rests

  var title: String {
    switch self {
    case .work: return "Thời gian làm việc"
    case .sessions: return "Phiên hoàn tất"
    case .rests: return "Lượt nghỉ đủ"
    }
  }
  var symbol: String {
    switch self {
    case .work: return "clock"
    case .sessions: return "checkmark.circle"
    case .rests: return "eye"
    }
  }
  var unit: String { self == .sessions ? "phiên" : "lượt" }

  // Missing break measurements on older versions are not zero-length days.
  func value(_ sample: DayStats) -> Int? {
    switch self {
    case .work: return sample.workMS
    case .sessions: return sample.sessions
    case .rests: return sample.breaks?.total
    }
  }
  func summary(_ values: [Int]) -> String {
    guard !values.isEmpty else { return "—" }
    let total = values.reduce(0,+)
    return self == .work ? duration(total) : String(total)
  }
  func average(_ value: Double) -> String {
    if self == .work { return duration(Int(value)) }
    let number = value.formatted(.number.precision(.fractionLength(0...1))
      .locale(Locale(identifier: "vi_VN")))
    return "\(number) \(unit)"
  }
  func step(_ peak: Int) -> Int {
    // Keep all three increments integral; work is recorded in milliseconds.
    let ticks = self == .work
      ? [1, 2, 5, 10, 15, 30, 60, 120, 180, 240, 360, 480, 900, 1800, 3000, 6000, 9000, 15000]
      : [1, 2, 5, 10, 15, 20, 30, 50, 100, 150, 200, 300, 500, 1000, 2000, 5000]
    let unit = self == .work ? 60_000 : 1
    return (ticks.first { $0 * 3 * unit >= peak } ?? (peak / (3 * unit) + 1)) * unit
  }
  func tick(_ value: Int) -> String {
    guard self == .work && value > 0 else { return String(value) }
    return value % 3_600_000 == 0 ? "\(value / 3_600_000) giờ" : "\(value / 60_000) phút"
  }
}

struct ReviewColors {
  let scheme: ColorScheme, contrast: ColorSchemeContrast
  var jade: Color { scheme == .dark ? mint : Color(red: 0.02, green: 0.37, blue: 0.31) }
  var ochre: Color { scheme == .dark ? gold : Color(red: 0.53, green: 0.30, blue: 0.06) }
  var muted: Color { Color.primary.opacity(contrast == .increased ? 0.92 : 0.71) }
  var rule: Color { Color.primary.opacity(contrast == .increased ? 0.34 : 0.1) }
  var surface: Color {
    scheme == .dark ? Color(red: 0.112, green: 0.175, blue: 0.18) : .white
  }
}

struct HistoryView: View {
  @ObservedObject var m: Model
  @LocalState private var count: Int
  @LocalState private var selection: String?
  @LocalState private var metric: HistoryMetric = .work
  @LocalState private var archiveNotice = ""
  @LocalState private var importing: HistoryArchive?
  @LocalState private var confirmingImport = false
  @LocalState private var busy = false
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  private var palette: ReviewColors { ReviewColors(scheme: scheme, contrast: contrast) }

  init(m: Model, count: Int = 7) {
    self.m = m
    _count = LocalState(initialValue: count)
  }

  var body: some View {
    let base = annual ? m.history(months: 12) : m.history(days: count)
    let initialWork = m.liveWorkMS
    let actions = base.compactMap(\.actions).reduce(into: ActionCounts()) { $0.add($1) }
    VStack(alignment: .leading, spacing: 13) {
      if let first = base.first, let last = base.last {
        HStack {
          Label("\(axisDate(first)) – \(axisDate(last))", systemImage: "calendar")
            .font(.system(size: 15, weight: .medium)).monospacedDigit()
          Spacer()
          rangeControl
        }
        LiveSection(m.clockPulse) {
          let days = updatingLastPeriod(base, change: m.liveWorkMS - initialWork)
          HStack(spacing: 8) {
            ForEach(HistoryMetric.allCases, id: \.self) { option in
              metricButton(option, days)
            }
          }
          HistoryPlot(days: days, metric: metric, palette: palette, annual: annual, selection: $selection)
            .id(count)
        }
        actionSummary(actions)
      }
      Rectangle().fill(palette.rule).frame(height: 1)
      archiveTools
    }.alert("Ghép lịch sử vào máy này?", isPresented: $confirmingImport) {
      Button("Hủy", role: .cancel) { importing = nil; archiveNotice = "" }
      Button("Ghép lịch sử") { commitImport() }
    } message: {
      Text("Tệp có \(importing?.rows.count ?? 0) đoạn làm việc. Các đoạn trùng hoặc chồng lấn sẽ được bỏ qua. Từng loại lượt nghỉ và thao tác trong cùng ngày sẽ dùng số lớn hơn. Lịch và đồng hồ hiện tại được giữ nguyên.")
    }
  }

  private func metricButton(_ option: HistoryMetric, _ days: [DayStats]) -> some View {
    let chosen = option == metric
    let number = option.summary(days.compactMap { option.value($0) })
    let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
    return Button {
      metric = option
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 6) {
          Image(systemName: option.symbol).accessibilityHidden(true)
          Text(option.title).lineLimit(1)
          Spacer(minLength: 0)
        }.font(.system(size: 12.5, weight: .medium))
          .foregroundStyle(chosen ? palette.jade : palette.muted)
        Text(number).font(.system(size: 23, weight: .medium, design: .rounded))
          .monospacedDigit().lineLimit(1).minimumScaleFactor(0.68).frame(height: 27)
          .foregroundStyle(chosen ? palette.jade : Color.primary)
      }.frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 13).padding(.vertical, 10)
        .background(chosen ? palette.jade.opacity(0.1) : .clear, in: shape)
        .overlay(shape.strokeBorder(chosen ? palette.jade.opacity(0.75) : palette.rule,
                                    lineWidth: chosen ? 1.5 : 1))
    }.buttonStyle(SurfaceButton(fill: palette.surface, radius: 13))
      .accessibilityLabel(option.title)
      .accessibilityValue(number == "—" ? "Chưa có dữ liệu" : number)
      .accessibilityAddTraits(chosen ? .isSelected : [])
      .accessibilityHint("Chọn để đổi biểu đồ")
      .help("Xem biểu đồ " + option.title.lowercased())
  }

  private func actionSummary(_ a: ActionCounts) -> some View {
    let available = a.attempts > 0 && a.completed != nil
    let fraction = available ? CGFloat(a.completed ?? 0) / CGFloat(a.attempts) : 0
    return HStack(spacing: 9) {
      ZStack {
        Circle().stroke(palette.rule, lineWidth: 3.5)
        Circle().trim(from: 0, to: fraction).stroke(palette.jade, lineWidth: 3.5)
          .rotationEffect(.degrees(-90))
      }.frame(width: 19, height: 19).accessibilityHidden(true)
      Text(available ? "\(a.completion) lượt nghỉ hoàn tất" : "Chưa có tỷ lệ hoàn tất")
        .fontWeight(.semibold).foregroundStyle(available ? palette.jade : palette.muted)
      Spacer(minLength: 0)
      Text("Hoãn \(a.snoozed)   ·   Bỏ qua \(a.skipped)   ·   Gián đoạn \(a.interrupted ?? 0)")
        .foregroundStyle(palette.muted).multilineTextAlignment(.trailing)
    }.font(.system(size: 13)).monospacedDigit().padding(.horizontal, 3)
      .accessibilityElement(children: .combine)
      .help("Tỷ lệ tính trên các lượt nghỉ hoàn tất, bị bỏ qua hoặc bị gián đoạn trong khoảng đã ghi thao tác. Hoãn chưa phải kết quả cuối cùng.")
  }

  private var rangeControl: some View {
    HStack(spacing: 2) {
      ForEach([7, 30, 12], id: \.self) { n in
        let isCurrent = count == n
        Button {
          if count != n {
            count = n
            selection = nil
          }
        } label: {
          Text(n == 12 ? "12 tháng" : "\(n) ngày")
            .font(.system(size: 12, weight: isCurrent ? .semibold : .medium))
            .frame(width: 69, height: 25)
            .foregroundStyle(isCurrent ? (scheme == .dark ? ink : .white) : palette.muted)
        }.buttonStyle(SurfaceButton(fill: isCurrent ? palette.jade : .clear, radius: 9))
          .accessibilityAddTraits(isCurrent ? .isSelected : [])
      }
    }.padding(3).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 11))
  }

  private var archiveTools: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        Button { m.export(false) } label: {
          Label("Mở nhật ký", systemImage: "doc.text").padding(5)
        }.help("Mở toàn bộ nhật ký làm việc dạng văn bản")
        Button { m.export(true) } label: {
          Label("Xuất CSV", systemImage: "square.and.arrow.up").padding(5)
        }.help("Xuất dữ liệu của tất cả các ngày")
        Spacer(minLength: 0)
        Button { saveArchive() } label: {
          Label("Lưu JSON", systemImage: "externaldrive").padding(5)
        }.help("Lưu toàn bộ lịch sử để chuyển máy").disabled(busy)
        Button { openArchive() } label: {
          Label("Nhập JSON", systemImage: "square.and.arrow.down").padding(5)
        }.help("Ghép lịch sử từ Nghỉ Mắt trên Mac hoặc Windows").disabled(busy)
      }.buttonStyle(SurfaceButton(radius: 7)).font(.system(size: 13, weight: .medium))
        .foregroundStyle(palette.jade)
      Text(archiveNotice.isEmpty ? trackingNote : archiveNotice)
        .font(.system(size: 12)).foregroundStyle(palette.muted)
        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 5)
    }
  }
  private var trackingNote: String {
    if m.actions.since == m.breaks.since {
      return "Lượt nghỉ và các thao tác được ghi nhận từ \(m.breaks.sinceDisplay)."
    }
    let since = m.actions.since.split(separator: "-").reversed().joined(separator: "/")
    return "Ghi nhận lượt nghỉ từ \(m.breaks.sinceDisplay), thao tác hoãn và bỏ qua từ \(since)."
  }
  private var annual: Bool { count == 12 }
  private func saveArchive() {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "NghiMat-\(day()).json"
    panel.begin { response in
      guard response == .OK, let url = panel.url else { return }
      let root = m.db.root.resolvingSymlinksInPath().path + "/"
      guard !url.resolvingSymlinksInPath().path.hasPrefix(root) else {
        archiveNotice = HistoryError.protected.localizedDescription
        return
      }
      busy = true
      archiveNotice = "Đang lưu bản chuyển máy…"
      let archive = m.archive()
      DispatchQueue.global(qos: .userInitiated).async {
        let result = Result { try archive.write(url) }
        DispatchQueue.main.async {
          busy = false
          switch result {
          case .success: archiveNotice = "Đã lưu và kiểm tra \(archive.rows.count) đoạn cùng số lượt nghỉ."
          case .failure(let error): archiveNotice = "Chưa lưu được tệp. " + error.localizedDescription
          }
        }
      }
    }
  }
  private func openArchive() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.begin { response in
      guard response == .OK, let url = panel.url else { return }
      busy = true
      archiveNotice = "Đang kiểm tra tệp…"
      DispatchQueue.global(qos: .userInitiated).async {
        let result = Result { try HistoryArchive.read(url) }
        DispatchQueue.main.async {
          busy = false
          switch result {
          case .success(let archive):
            importing = archive
            confirmingImport = true
          case .failure(let error):
            archiveNotice = "Chưa nhập tệp. " + error.localizedDescription
          }
        }
      }
    }
  }
  private func commitImport() {
    guard let archive = importing else { return }
    defer { importing = nil }
    do {
      let n = try m.importHistory(archive)
      archiveNotice = "Đã ghép \(n) đoạn. Bỏ qua \(archive.rows.count - n) đoạn trùng hoặc chồng lấn."
      selection = nil
    } catch {
      archiveNotice = "Chưa nhập xong. " + error.localizedDescription
    }
  }

  private func axisDate(_ item: DayStats) -> String {
    annual ? item.id.split(separator: "-").reversed().joined(separator: "/") : item.shortDate
  }
}

// Keep hover local. Scrubbing across the plot must not rebuild a year of daily
// records. A click pins the selection, so leaving the chart restores it.
private struct HistoryPlot: View {
  let days: [DayStats]
  let metric: HistoryMetric
  let palette: ReviewColors
  let annual: Bool
  @Binding var selection: String?
  @LocalState private var hovered: String?

  private let plotHeight: CGFloat = 112

  var body: some View {
    let values = days.compactMap { metric.value($0) }
    let peak = values.max() ?? 0
    let mean = Double(values.reduce(0, +)) / Double(max(1, values.count))
    let pinned = days.firstIndex { $0.id == selection } ?? days.count - 1
    let index = days.firstIndex { $0.id == hovered } ?? pinned
    VStack(spacing: 10) {
      HStack {
        Text(metric.title + (annual ? " theo tháng" : " theo ngày"))
          .font(.system(size: 14, weight: .semibold))
        Spacer(minLength: 4)
        if peak > 0 {
          Line().stroke(palette.ochre, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
            .frame(width: 22, height: 1).accessibilityHidden(true)
          Text("Trung bình \(metric.average(mean))/\(annual ? "tháng" : "ngày")")
            .foregroundStyle(palette.ochre).font(.system(size: 12, weight: .medium))
            .monospacedDigit().multilineTextAlignment(.trailing)
            .help("Chỉ tính trung bình trên những \(annual ? "tháng" : "ngày") có ghi nhận chỉ số này.")
        }
      }
      if peak > 0 {
        chart(step: metric.step(peak), mean: mean, index: index, pinned: pinned)
      } else {
        empty
      }
      if days.indices.contains(index) { detail(index) }
    }
  }

  private var empty: some View {
    VStack(spacing: 8) {
      Image(systemName: metric.symbol).font(.system(size: 24, weight: .light))
        .foregroundStyle(palette.jade).accessibilityHidden(true)
      Text("Chưa có dữ liệu trong khoảng này").font(.system(size: 14, weight: .semibold))
      Group {
        switch metric {
        case .work: Text("Thời gian làm việc sẽ hiện ở đây khi đồng hồ chạy.")
        case .sessions: Text("Một phiên được ghi nhận khi bạn làm việc đủ thời gian của phiên.")
        case .rests: Text("Biểu đồ sẽ hiện sau khi bạn hoàn tất lượt nghỉ đầu tiên.")
        }
      }.font(.system(size: 12.5)).foregroundStyle(palette.muted)
    }.frame(maxWidth: .infinity).frame(height: plotHeight + 35)
      .background(palette.jade.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
  }

  private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
      Path { path in
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
      }
    }
  }

  private func chart(step: Int, mean: Double, index: Int, pinned: Int) -> some View {
    let ceiling = 3 * step
    return HStack(alignment: .top, spacing: 9) {
      VStack(alignment: .trailing, spacing: 0) {
        ForEach([3, 2, 1, 0], id: \.self) { n in
          Text(metric.tick(n * step)).font(.system(size: 11.5)).foregroundStyle(palette.muted)
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(height: 14)
          if n > 0 { Spacer(minLength: 0) }
        }
      }.frame(width: 51, height: plotHeight + 14, alignment: .trailing)
        .accessibilityHidden(true)
      GeometryReader { proxy in
        let width = proxy.size.width / CGFloat(days.count)
        ZStack(alignment: .topLeading) {
          VStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { n in
              Rectangle().fill(palette.rule).frame(height: 1)
              if n < 3 { Spacer(minLength: 0) }
            }
          }.frame(height: plotHeight).padding(.top, 7)
          HStack(spacing: 0) {
            ForEach(days.indices, id: \.self) { j in
              bar(j, width: width, ceiling: ceiling, active: j == index, selected: j == pinned)
            }
          }
          Line().stroke(palette.ochre, style: StrokeStyle(lineWidth: 1, dash: [5, 3]))
            .frame(height: 1).offset(y: 7 + plotHeight * (1 - CGFloat(mean) / CGFloat(ceiling)))
            .allowsHitTesting(false)
        }
      }.frame(height: plotHeight + 35)
    }
  }

  private func bar(_ index: Int, width: CGFloat, ceiling: Int, active: Bool, selected: Bool) -> some View {
    let item = days[index]
    let weekly = days.count == 7
    let showLabel = weekly || annual || index % 5 == 0 || index == days.count - 1
    let label = weekly ? item.weekday : String(workCalendar.component(annual ? .month : .day, from: item.date))
    let value = metric.value(item)
    let height = plotHeight * CGFloat(value ?? 0) / CGFloat(ceiling)
    let barWidth = min(weekly ? 34 : annual ? 23 : 11, width * 0.58)
    let tint = active ? palette.jade : palette.jade.opacity(palette.contrast == .increased ? 0.84 : 0.61)
    let rest = item.breaks.map { "\($0.total) lượt nghỉ đủ" } ?? "Chưa ghi nhận lượt nghỉ"
    let caption = "\(title(index)) · \(item.workClock) làm việc · \(item.sessions) phiên đủ · \(rest)"
    return Button {
      selection = item.id
    } label: {
      VStack(spacing: 5) {
        ZStack(alignment: .bottom) {
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(palette.jade.opacity(active ? 0.09 : 0))
            .frame(width: width * 0.92, height: plotHeight + 7)
          if value == nil {
            Image(systemName: "minus").font(.system(size: 10)).foregroundStyle(palette.muted)
              .padding(.bottom, 4)
          } else {
            RoundedRectangle(cornerRadius: weekly ? 6 : 3, style: .continuous)
              .fill(height == 0 ? palette.rule : tint)
              .frame(width: barWidth, height: height == 0 ? 2 : max(3, height))
          }
        }
        Text(showLabel ? label : " ")
          .font(.system(size: weekly ? 12 : 11, weight: active ? .bold : .regular))
          .foregroundStyle(active ? palette.jade : palette.muted)
          .lineLimit(1).monospacedDigit().frame(height: 15)
        Capsule().fill(selected ? palette.jade : .clear).frame(width: min(15, width * 0.72), height: 2)
      }.frame(width: width).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .onHover { inside in
        if inside { hovered = item.id } else if hovered == item.id { hovered = nil }
      }
      .help(caption).accessibilityLabel(caption)
      .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func title(_ index: Int) -> String {
    let item = days[index]
    if annual { return "Tháng " + item.id.split(separator: "-").reversed().joined(separator: "/") }
    return "\(index == days.count - 1 ? "Hôm nay" : item.weekday) · \(item.shortDate)"
  }

  private func detail(_ index: Int) -> some View {
    let item = days[index]
    return VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 6) {
        Button {
          if index > 0 { hovered = nil; selection = days[index - 1].id }
        } label: {
          Image(systemName: "chevron.left").frame(width: 26, height: 26)
        }.disabled(index == 0).accessibilityLabel(annual ? "Tháng trước" : "Ngày trước")
          .keyboardShortcut(.leftArrow, modifiers: .option)
        Text(title(index)).fontWeight(.semibold).monospacedDigit().frame(minWidth: 116)
        Button {
          if index + 1 < days.count { hovered = nil; selection = days[index + 1].id }
        } label: {
          Image(systemName: "chevron.right").frame(width: 26, height: 26)
        }.disabled(index == days.count - 1).accessibilityLabel(annual ? "Tháng sau" : "Ngày sau")
          .keyboardShortcut(.rightArrow, modifiers: .option)
        Spacer(minLength: 0)
        Text("\(item.workClock) làm việc   ·   \(item.sessions) phiên đủ")
          .monospacedDigit().multilineTextAlignment(.trailing)
      }.buttonStyle(SurfaceButton(fill: palette.surface, radius: 8))
      if let b = item.breaks {
        HStack {
          Text("\(b.total) lượt nghỉ đủ").foregroundStyle(palette.jade).fontWeight(.medium)
          Spacer(minLength: 4)
          Text("Giữa phiên \(b.midpoint)  ·  Ngắn \(b.short)  ·  Vừa \(b.medium)  ·  Dài \(b.long)  ·  Trưa \(b.lunch)")
            .multilineTextAlignment(.trailing).foregroundStyle(palette.muted).monospacedDigit()
        }
      } else {
        Text("Chưa ghi nhận lượt nghỉ trong \(annual ? "tháng" : "ngày") này.").foregroundStyle(palette.muted)
      }
    }.font(.system(size: 13)).padding(.horizontal, 14).padding(.vertical, 11)
      .background(palette.jade.opacity(0.065), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
}
