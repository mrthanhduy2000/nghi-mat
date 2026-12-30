import SwiftUI

extension Model {
  var todayBrief: String {
    let (work, sessions) = currentTotal
    let total = work + Int(segment * 1000)
    return "\(duration(total))  ·  \(sessions) phiên"
  }
  var spokenTime: String {
    let remaining = max(0, Int(ceil(untilCue)))
    return "Còn \(remaining / 60) phút \(remaining % 60) giây"
  }
  var hasQuickWarning: Bool { !db.problem.isEmpty || feedback.hasPrefix("Không") }
  var slotName: String {
    guard let c = cycle else { return cycleTitle }
    return (resting || delayed || phase == .notice ? "Sau phiên " : "Phiên ") + c.ratio
  }
  var horizon: String {
    guard let c = cycle, c.number != c.count else { return cycleHint }
    let work =
      normal || phase == .midpoint
      ? Int(ceil(slotRemaining / 60)) : (phase == .wait || phase == .welcome) ? settings.work : 0
    return "Nghỉ dài sau \(c.nextLongIn + work) phút làm việc"
  }
  // Project only the next event, never through a pause or a manual start.
  var nextEventDelay: Double? {
    guard online, !paused, testing == 0, phase == .work || phase == .notice else { return nil }
    return max(0, untilCue)
  }
  var timerHelp: String {
    guard let delay = nextEventDelay else { return nextCaption }
    let action = firstHalf || phase == .notice ? "Nghỉ" : "Báo trước"
    let time = Date().addingTimeInterval(delay).formatted(date: .omitted, time: .standard)
    return "\(action) lúc \(time)\n" + nextCaption
  }
  var nextCaption: String {
    if phase == .wait || phase == .welcome { return "Phiên mới · \(settings.work) phút" }
    if phase == .midpoint {
      return previousDayMidpoint
        ? "Sau lượt nghỉ · Bắt đầu ngày mới" : "Tiếp tục sau khi nghỉ · Cùng phiên"
    }
    if guidedShort {
      return left > 20 ? "Chớp mắt nhẹ nhàng · Sau đó nhìn xa 20 giây" : "Nhìn ra xa · Thả lỏng vai"
    }
    if firstHalf {
      return "Nghỉ giữa phiên " + String(settings.midpoint) + " giây   ·   Còn "
        + clock(slotRemaining) + " trong phiên"
    }
    return normal || delayed
      ? "Tiếp theo   ·   " + nextCue.replacingOccurrences(of: " · ", with: " ") : summary
  }
}

extension Model {
  // The arc measures time to the next cue. The strip below always measures the entire slot.
  var cueFraction: Double {
    if phase == .wait { return 0 }
    if normal && settings.midpoint > 0 {
      return min(1, max(0, untilCue / max(1, settings.halfWork)))
    }
    return 1 - progress
  }
  var slotFraction: Double {
    if phase == .midpoint { return 0.5 }
    if cycle == nil || normal { return progress }
    return resting || delayed || phase == .notice ? 1 : 0
  }
  var dialHeading: String {
    guard normal && !paused && online else { return title }
    guard settings.midpoint > 0 else { return title }
    return firstHalf ? "Nửa đầu phiên" : "Nửa sau phiên"
  }
  var dialCaption: String {
    if phase == .wait || phase == .welcome { return "Phiên mới · \(settings.work) phút" }
    if phase == .midpoint {
      return previousDayMidpoint
        ? "Bắt đầu ngày mới sau nghỉ" : "Nhìn ra xa · \(settings.midpoint) giây"
    }
    if resting && guidedShort { return left > 20 ? "Tiếp theo · Nhìn xa 20 giây" : "Thả lỏng vai" }
    if firstHalf { return "Nghỉ giữa phiên · \(settings.midpoint) giây" }
    if resting && kind != .short {
      return automatic ? "Tự bắt đầu sau nghỉ" : "Chờ bạn bắt đầu sau nghỉ"
    }
    return summary
  }
}

// A single, non-animated dial avoids independent clocks or motion while reading.
struct CueDial: View {
  let fraction: Double
  let tint: Color
  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    let sweep = 0.8
    let thick = contrast == .increased
    ZStack {
      Circle().trim(from: 0, to: sweep)
        .stroke(.white.opacity(thick ? 0.55 : 0.23),
                style: StrokeStyle(lineWidth: thick ? 2 : 1.5, lineCap: .round))
      if fraction > 0 {
        Circle().trim(from: 0, to: sweep * min(1, fraction))
          .stroke(LinearGradient(colors: [tint, thick ? tint : sky, tint],
                                 startPoint: .topTrailing, endPoint: .bottomLeading),
                  style: StrokeStyle(lineWidth: thick ? 3.5 : 2.4, lineCap: .round))
      }
    }
    .rotationEffect(.degrees(126))
    .accessibilityHidden(true).allowsHitTesting(false)
  }
}

struct PanelScene: View {
  let theme: Int
  var resolution: Landscape.Size = .panel
  var clockWidth: CGFloat? = nil
  @Environment(\.colorSchemeContrast) var contrast
  @Environment(\.accessibilityReduceTransparency) var reduce
  var body: some View {
    GeometryReader { g in
      ZStack {
        panelBase
        if theme != 3 && contrast != .increased && !reduce {
          LandscapeLayers(theme: theme, size: resolution)
            .frame(width: g.size.width, height: g.size.height, alignment: .trailing)
          LinearGradient(
            stops: [
              .init(color: panelBase.opacity(0.84), location: 0),
              .init(color: ink.opacity(0.28), location: 0.38),
              .init(color: ink.opacity(0.39), location: 0.59),
              .init(color: panelBase.opacity(0.9), location: 0.84),
              .init(color: panelBase, location: 1),
            ], startPoint: .top, endPoint: .bottom)
          if let clockWidth {
            if clockWidth == 0 {
              LinearGradient(colors: [.clear, ink.opacity(0.6), ink.opacity(0.6), .clear],
                             startPoint: .top, endPoint: .bottom)
            } else {
              RadialGradient(colors: [ink.opacity(0.93), ink.opacity(0.73), .clear],
                             center: UnitPoint(x: 0.5, y: 0.46), startRadius: 35, endRadius: clockWidth)
            }
          }
        }
      }.frame(width: g.size.width, height: g.size.height).clipped()
    }.accessibilityHidden(true)
  }
}

struct Quick: View {
  @ObservedObject var m: Model
  @ObservedObject private var clock: ViewPulse
  init(m: Model) {
    self.m = m
    self.clock = m.clockPulse
  }
  private var accent: Color {
    if m.paused || m.phase == .notice || m.delayed { return gold }
    return m.resting || m.phase == .midpoint ? sky : mint
  }
  private var digits: Bool { m.prefs.numbersOnly }
  private var waiting: Bool { m.phase == .wait }
  private var compact: Bool { m.prefs.compactPanel }
  @Environment(\.colorSchemeContrast) private var contrast
  private var soft: Color { .white.opacity(contrast == .increased ? 1 : 0.79) }

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 0) {
        header.frame(height: 34).padding(.top, 10)
        if compact { smallTimer.frame(height: 94) } else {
          timer.frame(maxWidth: .infinity).frame(height: 218)
        }
        progress.frame(height: compact ? 49 : 72)
      }.padding(.horizontal, 20).background(
        PanelScene(theme: m.prefs.theme, clockWidth: compact ? 0 : digits ? 191 : 152))
      actions.padding(.horizontal, 18).padding(.top, compact ? 6 : 4)
      if !compact { footer }
      if m.hasQuickWarning {
        Text(m.db.problem + " " + m.feedback).foregroundStyle(gold).fixedSize(
          horizontal: false, vertical: true
        )
        .padding(.horizontal, 20).padding(.vertical, 12)
      }
    }.frame(
      maxWidth: .infinity, minHeight: compact ? Layout.compactHeight : Layout.height,
      alignment: .top
    )
    .background(panelBase).foregroundStyle(contrast == .increased ? Color.white : paper)
  }
  private var footer: some View {
    VStack(spacing: 0) {
      Button {
        m.openSettings(5)
      } label: {
        HStack(spacing: 9) {
          rowLabel("Hôm nay", "chart.bar")
          Spacer(minLength: 4)
          Text(m.todayBrief).foregroundStyle(soft).monospacedDigit().lineLimit(1)
            .minimumScaleFactor(0.8)
          Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
            .foregroundStyle(soft)
        }.padding(.horizontal, 6).frame(height: 44).contentShape(Rectangle())
      }.buttonStyle(SurfaceButton(radius: 9)).accessibilityLabel("Lịch sử. " + m.report)
        .help(m.report + "\nXem lịch sử (⌘6)").keyboardShortcut("6")
      Rectangle().fill(.white.opacity(0.12)).frame(height: 0.5).padding(.horizontal, 7)
      Toggle(isOn: Binding(get: { m.automatic }, set: { _ in m.toggleAuto() })) {
        rowLabel("Tự bắt đầu sau nghỉ", "arrow.triangle.2.circlepath")
      }.toggleStyle(JadeSwitch()).padding(.horizontal, 6).frame(height: 45)
        .help("Khi tắt, chọn Bắt đầu phiên mới sau khi nghỉ.")
    }.font(.system(size: 13)).padding(.horizontal, 16).padding(.top, 9)
  }
  private func rowLabel(_ text: String, _ symbol: String) -> some View {
    HStack(spacing: 10) {
      Image(systemName: symbol).frame(width: 16).foregroundStyle(mint).accessibilityHidden(true)
      Text(text).fontWeight(.medium)
    }
  }
  private func icon(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(
        width: 30, height: 30)
    }.buttonStyle(SurfaceButton(radius: 15)).accessibilityLabel(label).help(label)
  }
  private var header: some View {
    HStack(spacing: 2) {
      HStack(spacing: 8) {
        HorizonMark().frame(width: 25, height: 19).foregroundStyle(mint)
        Text("NGHỈ MẮT").tracking(1.65).font(.system(size: 11.5, weight: .semibold))
      }.accessibilityElement(children: .ignore).accessibilityLabel("Nghỉ Mắt")
      Spacer(minLength: 2)
      icon(m.prefs.sound ? "bell" : "bell.slash", m.prefs.sound ? "Tắt chuông" : "Bật chuông") {
        m.pref(\.sound).wrappedValue.toggle()
      }
      icon(
        compact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left",
        compact ? "Mở rộng (⌘⇧M)" : "Thu gọn (⌘⇧M)"
      ) {
        m.pref(\.compactPanel).wrappedValue.toggle()
      }.keyboardShortcut("m", modifiers: [.command, .shift])
      icon("gearshape", "Cài đặt (⌘,)") { m.openSettings(0) }.keyboardShortcut(",")
      icon("ellipsis", "Tác vụ khác") { m.showCommands(pauseMenu: false) }
      icon("xmark", "Đóng (Esc)") { m.closeQuick() }.keyboardShortcut(.cancelAction)
    }.padding(.trailing, -7)
  }
  private var reading: some View {
    Text(waiting ? "Sẵn sàng" : m.cueTime)
      .font(
        .system(
          size: waiting ? (compact ? 27 : 34) : (compact ? 42 : digits ? 66 : 55),
          weight: waiting ? .medium : .light, design: waiting ? .serif : .default)
      )
      .tracking(waiting ? -0.5 : -1.3).monospacedDigit()
      .lineLimit(1).minimumScaleFactor(0.7).accessibilityLabel(waiting ? "Sẵn sàng" : m.spokenTime)
  }
  private var timer: some View {
    let toggle = digits ? "Hiện vòng đếm" : "Chỉ hiện số"
    return Button {
      m.pref(\.numbersOnly).wrappedValue.toggle()
    } label: {
      ZStack {
        if !digits {
          CueDial(fraction: m.cueFraction, tint: accent).frame(width: 204, height: 204)
        }
        VStack(spacing: 0) {
          Text(m.dialHeading).font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
            .frame(width: digits ? 246 : 156).lineLimit(1).minimumScaleFactor(0.8)
          reading.frame(width: digits ? 240 : 174, height: digits ? 80 : 68)
          Text(m.dialCaption).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
            .minimumScaleFactor(0.79).frame(width: digits ? 272 : 166)
        }.offset(y: digits ? -6 : -2)
        Text(m.settings.profile).font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(soft).frame(width: 110).lineLimit(1).minimumScaleFactor(0.82)
          .offset(y: digits ? 73 : 82)
      }
      .frame(width: digits ? 282 : 208, height: 210)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(m.dialHeading + ". " + (waiting ? "Sẵn sàng" : m.spokenTime) + ". " + m.dialCaption)
    .accessibilityHint(toggle)
    .keyboardShortcut("d", modifiers: [.command, .shift])
    .help(m.timerHelp + "\n" + toggle + " (⌘⇧D)")
  }
  private var smallTimer: some View {
    HStack(spacing: 10) {
      reading.frame(width: 123, alignment: .leading)
      VStack(alignment: .leading, spacing: 5) {
        Text(m.dialHeading).fontWeight(.semibold).foregroundStyle(accent)
        Text(m.dialCaption)
      }.lineLimit(1).minimumScaleFactor(0.78).font(.system(size: 13))
      Spacer(minLength: 0)
    }.frame(maxWidth: .infinity)
      .help(m.timerHelp)
  }
  private var progress: some View {
    Button {
      m.openSettings(0)
    } label: {
      VStack(spacing: compact ? 7 : 9) {
        HStack(spacing: 6) {
          Text(m.slotName).fontWeight(.semibold)
          Spacer(minLength: 2)
          Text(m.resetNote ?? m.horizon).foregroundStyle(soft)
          Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
            .foregroundStyle(soft)
        }.font(.system(size: 12.5)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        if let cycle = m.cycle, cycle.count <= 8 {
          HStack(spacing: 6) {
            ForEach(Array(cycle.kinds.enumerated()), id: \.offset) { i, kind in
              let current = i + 1 == cycle.number
              let done = i + 1 < cycle.number
              let seconds = m.settings.seconds(kind)
              VStack(spacing: 4) {
                bar(current ? m.slotFraction : done ? 1 : 0, active: current)
                if !compact {
                  Text(
                    cycle.count <= 6
                      ? (seconds % 60 == 0 ? "\(seconds/60) phút" : "\(seconds) giây")
                      : (seconds % 60 == 0 ? "\(seconds/60)′" : "\(seconds)″")
                  )
                  .font(.system(size: 11.5, weight: current ? .bold : .medium))
                  .foregroundStyle(current ? accent : soft).lineLimit(1).minimumScaleFactor(0.8)
                }
              }
            }
          }.accessibilityHidden(true)
        } else {
          bar(
            m.cycle.map { (Double($0.number - 1) + m.slotFraction) / Double($0.count) }
              ?? m.progress, active: true)
        }
      }.frame(maxWidth: .infinity).padding(.vertical, 4).contentShape(Rectangle())
    }.buttonStyle(SurfaceButton(radius: 8)).help(
      "Xem lịch và thời gian nghỉ sau từng phiên\n" + m.horizon
    )
    .accessibilityLabel(m.slotName + ". " + (m.resetNote ?? m.horizon) + ". Xem lịch nghỉ")
    .accessibilityValue("\(Int(m.slotFraction * 100)) phần trăm")
  }
  private func bar(_ part: Double, active: Bool) -> some View {
    GeometryReader { g in
      let x = g.size.width * part
      ZStack(alignment: .leading) {
        Capsule().fill(active ? accent.opacity(0.35) : .white.opacity(0.2))
        Capsule().fill(active ? accent : mint.opacity(0.83)).frame(width: x)
      }.frame(height: active ? 5 : 3)
        .frame(height: 8)
    }.frame(height: 8)
  }
  private var actions: some View {
    HStack(spacing: 10) {
      if m.phase == .midpoint && !m.paused {
        Button {
          m.closeQuick()
          m.hidden = false
          m.snapshot()
          m.objectWillChange.send()
        } label: {
          Label("Hiện lời nhắc", systemImage: "eye").foregroundStyle(panelBase).frame(
            maxWidth: .infinity
          ).frame(height: 41)
        }.buttonStyle(SurfaceButton(fill: mint, radius: 24))
        Button {
          m.resumeMidpoint(completed: false)
        } label: {
          Label("Bỏ qua", systemImage: "forward.end.fill").foregroundStyle(.white).frame(
            maxWidth: .infinity
          ).frame(height: 41)
        }.buttonStyle(SurfaceButton(fill: .white.opacity(0.09), radius: 24))
      } else if waiting && !m.paused {
        primary.keyboardShortcut(.defaultAction)
      } else {
        if !m.paused { primary }
        HStack(spacing: 0) {
          Button {
            m.pause()
          } label: {
            HStack(spacing: 8) {
              Image(systemName: m.paused ? "play.fill" : "pause.fill").font(.system(size: 11))
              Text(m.paused ? "Tiếp tục" : "Tạm dừng")
            }.frame(maxWidth: .infinity).frame(height: 41)
          }.buttonStyle(SurfaceButton(radius: 12)).disabled(m.testing > 0)
          if m.canTimePause {
            Rectangle().fill(m.paused ? panelBase.opacity(0.25) : .white.opacity(0.18)).frame(
              width: 1, height: 16)
            icon("chevron.down", "Hẹn giờ tiếp tục") { m.showCommands(pauseMenu: true) }.padding(
              .horizontal, 3)
          }
        }.frame(maxWidth: .infinity)
          .foregroundStyle(m.paused ? panelBase : .white)
          .background(m.paused ? mint : .white.opacity(0.085), in: Capsule())
      }
    }.font(.system(size: 13.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.82)
  }
  private var primary: some View {
    Button {
      if waiting {
        m.startNext()
      } else if m.resting {
        m.revealRest()
      } else {
        m.closeQuick()
        m.rest()
      }
    } label: {
      HStack(spacing: 8) {
        Image(
          systemName: waiting ? "play.fill" : m.resting ? "rectangle.on.rectangle" : "leaf.fill")
        Text(waiting ? "Bắt đầu phiên mới" : m.resting ? "Hiện giờ nghỉ" : "Nghỉ ngay")
      }.foregroundStyle(panelBase).frame(maxWidth: .infinity).frame(height: 41)
    }.buttonStyle(SurfaceButton(fill: mint, radius: 24)).disabled(m.paused || !m.online)
      .help(
        waiting
          ? "Bắt đầu phiên tiếp theo"
          : m.resting
            ? "Mở lại cửa sổ nghỉ"
            : m.normal ? "Nghỉ ngắn ngay · \(m.settings.seconds(.short)) giây" : m.summary)
  }
}
