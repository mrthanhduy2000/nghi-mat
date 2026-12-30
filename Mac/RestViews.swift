import SwiftUI

struct RestView: View {
  @ObservedObject var m: Model
  var body: some View { RestScene(m: m, welcome: false) }
}

struct Welcome: View {
  @ObservedObject var m: Model
  var body: some View { RestScene(m: m, welcome: true) }
}

extension Model {
  func foldReminder() {
    guard resting || phase == .wait || phase == .midpoint else { return }
    hidden = true
    snapshot()
    objectWillChange.send()
  }
}

// Keeping one image under the circular opening aligns the horizon across the
// whole panel. Only the progress arc and countdown change as the clock ticks.
private struct RestLandscape: View {
  let theme: Int
  let opening: CGRect
  var body: some View {
    GeometryReader { g in
      let w = g.size.width, h = g.size.height
      ZStack {
        panelBase
        LandscapeLayers(theme: theme, size: .reminder)
          .frame(width: w, height: h, alignment: .trailing)
        Path { path in
          path.addRect(CGRect(origin: .zero, size: g.size))
          path.addEllipse(in: opening)
        }
        .fill(
          LinearGradient(colors: [panelBase.opacity(0.94), ink.opacity(0.72), panelBase.opacity(0.69)],
                         startPoint: .leading, endPoint: .trailing),
          style: FillStyle(eoFill: true))
        LinearGradient(stops: [
          .init(color: panelBase.opacity(0.55), location: 0),
          .init(color: .clear, location: 0.34),
          .init(color: .clear, location: 0.58),
          .init(color: panelBase.opacity(0.69), location: 1)
        ], startPoint: .top, endPoint: .bottom)
      }.frame(width: w, height: h).clipped()
    }
    .accessibilityHidden(true)
  }
}

private struct RestArc: View {
  let progress: Double
  let accent: Color
  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    let value = min(1, max(0, progress))
    let weight: CGFloat = contrast == .increased ? 4 : 2.75
    ZStack {
      Circle().stroke(.white.opacity(contrast == .increased ? 0.62 : 0.27), lineWidth: 1.5)
      Circle().trim(from: 0, to: value)
        .stroke(accent, style: StrokeStyle(lineWidth: weight, lineCap: .round))
        .rotationEffect(.degrees(-90))
    }
    .allowsHitTesting(false)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Tiến độ")
    .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
  }
}

private struct RestScene: View {
  @ObservedObject var m: Model
  let welcome: Bool
  @ObservedObject private var clockPulse: ViewPulse
  init(m: Model, welcome: Bool) {
    self.m = m
    self.welcome = welcome
    self.clockPulse = m.clockPulse
  }
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceTransparency) private var solid

  private var midpoint: Bool { !welcome && m.phase == .midpoint }
  private var notice: Bool { !welcome && m.phase == .notice }
  private var waiting: Bool { !welcome && m.phase == .wait }
  private var accent: Color { notice ? gold : mint }
  private var plain: Bool { m.prefs.theme == 3 || contrast == .increased || solid }
  private var displayClock: Bool { welcome || notice || midpoint || (m.resting && m.showTime) }
  private var step: Int? {
    guard !welcome && m.resting && m.kind == .short && m.testing == 0 else { return nil }
    if m.guidedShort { return m.left > 20 ? 1 : 2 }
    if m.settings.closed > 0 { return m.phase == .eyes ? 2 : 1 }
    return nil
  }
  private var caption: String {
    if welcome { return "Phiên làm việc" }
    if midpoint { return "Nghỉ giữa phiên · \(m.settings.midpoint) giây" }
    if waiting { return "Đã nghỉ xong" }
    if m.testing > 0 { return m.kind.title }
    return m.summary
  }
  private var title: (String, String) {
    if welcome { return ("\(m.settings.work) phút", "tập trung") }
    if midpoint { return ("Nhìn", "ra xa") }
    if waiting { return ("Trở lại khi", "sẵn sàng") }
    if notice { return ("Sắp đến", "giờ nghỉ") }
    if m.phase == .eyes { return ("Nhắm mắt", "nhẹ nhàng") }
    if m.guidedShort && step == 1 { return ("Chớp mắt", "nhẹ nhàng") }
    switch m.kind {
    case .short: return ("Nhìn", "ra xa")
    case .medium: return ("Đứng dậy,", "đi vài bước")
    case .long: return ("Rời xa", "màn hình")
    case .lunch: return ("Đến giờ", "nghỉ trưa")
    }
  }
  private var hint: String {
    if welcome {
      let seconds = m.settings.seconds(m.next)
      let duration = seconds % 60 == 0 ? "\(seconds / 60) phút" : "\(seconds) giây"
      let middle = m.settings.midpoint > 0 ? "Nghỉ \(m.settings.midpoint) giây giữa phiên.\n" : ""
      return middle + "Nghỉ \(duration) cuối phiên."
    }
    if midpoint {
      return m.previousDayMidpoint ? "Thả lỏng mắt trước khi sang phiên mới."
        : "Chớp mắt nhẹ, thả lỏng vai và nhìn về một điểm ở xa."
    }
    if waiting { return "Phiên tiếp theo kéo dài \(m.settings.work) phút." }
    if notice { return "Hoàn tất việc đang làm trước khi nghỉ." }
    if m.phase == .eyes { return "Thả lỏng vai và hít thở tự nhiên." }
    if m.guidedShort {
      return m.left > 20
        ? "Chớp chậm trong 10 giây.\nSau đó, nhìn xa trong 20 giây."
        : "Chọn một vật cách bạn khoảng 6 m.\nNhìn vào đó trong 20 giây."
    }
    switch m.kind {
    case .short: return "Chọn một vật cách bạn khoảng 6 m và chớp mắt nhẹ."
    case .medium: return "Uống một ngụm nước và để mắt nghỉ ngơi."
    case .long: return "Cất điện thoại, đi dạo vài phút và uống chút nước."
    case .lunch: return m.kind.hint
    }
  }

  private var stripTitle: String {
    if welcome { return "Làm việc \(m.settings.work) phút" }
    if waiting { return "Đã nghỉ xong" }
    if notice { return "Sắp đến giờ nghỉ" }
    return title.0 + " " + title.1
  }
  private var strip: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Text(welcome || waiting ? m.cycleTitle : caption)
          .font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
        Spacer()
        if !waiting && !welcome {
          Text(m.time).font(.system(size: 17, weight: .medium, design: .rounded)).monospacedDigit()
        }
      }
      Text(stripTitle).font(.system(size: 21, weight: .medium, design: .serif))
      HStack(spacing: 12) {
        if welcome {
          Text("Tự bắt đầu sau \(Int(ceil(m.left))) giây").foregroundStyle(mint)
        } else if notice {
          Button("Nghỉ ngay") { m.rest() }
          Button("Hoãn 5 phút") { m.snooze() }.disabled(m.testing > 0)
        } else {
          if waiting {
            Button("Bắt đầu phiên mới") { m.startNext() }
          } else {
            Text(m.cycleTitle).foregroundStyle(mint)
          }
          Spacer()
          Button("Thu gọn") { m.foldReminder() }
        }
      }.font(.system(size: 13, weight: .medium)).buttonStyle(.bordered).controlSize(.small)
      GeometryReader { bar in
        Capsule().fill(.white.opacity(0.18))
          .overlay(alignment: .leading) {
            Capsule().fill(accent).frame(width: bar.size.width * CGFloat(waiting ? 1 : m.progress))
          }
      }.frame(height: 3)
    }
    .lineLimit(1).minimumScaleFactor(0.78)
    .padding(.horizontal, 18).frame(width: 366, height: 112)
    .background(panelBase).foregroundStyle(.white)
    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(mint.opacity(0.38)))
    .environment(\.colorScheme, .dark)
  }

  var body: some View {
    if m.prefs.reminderPlacement == .center {
      fullScene
    } else {
      GeometryReader { bounds in
        strip.scaleEffect(min(1, bounds.size.width / 366, bounds.size.height / 112), anchor: .topLeading)
      }
    }
  }
  private var fullScene: some View {
    GeometryReader { g in
      let w = g.size.width, h = g.size.height
      let compact = h < 465 || w < 765
      let inset = min(90, max(22, w * 0.064))
      let pad = min(60, max(14, h * 0.058))
      let diameter = min(w * 0.385, h * 0.61)
      let center = CGPoint(x: w * 0.725, y: h * 0.535)
      let frame = CGRect(x: center.x - diameter/2, y: center.y - diameter/2,
                         width: diameter, height: diameter)
      let font = max(29, min(92, w * 0.071, h * 0.117))
      ZStack(alignment: .topLeading) {
        if plain { panelBase }
        else { RestLandscape(theme: m.prefs.theme, opening: frame.insetBy(dx: 9, dy: 9)) }
        dial(diameter).position(center)
        VStack(alignment: .leading, spacing: 0) {
          header
          Spacer(minLength: 4)
          VStack(alignment: .leading, spacing: compact ? 9 : 17) {
            HStack(spacing: compact ? 8 : 12) {
              Capsule().fill(accent).frame(width: compact ? 20 : 31, height: 2)
              Text(caption).fontWeight(.semibold)
              if let step {
                Text("·").accessibilityHidden(true)
                Text("Bước \(step)/2").monospacedDigit()
              }
            }
            .foregroundStyle(accent)
            .font(.system(size: compact ? 14 : 16))
            .lineLimit(1).minimumScaleFactor(0.8)
            VStack(alignment: .leading, spacing: -font * 0.09) {
              Text(title.0)
              Text(title.1).italic().foregroundStyle(accent)
            }
            .font(.system(size: font, weight: .medium, design: .serif))
            .lineLimit(1).minimumScaleFactor(0.67)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title.0 + " " + title.1).accessibilityAddTraits(.isHeader)
            Text(hint).font(.system(size: compact ? 16 : min(23, max(18, w * 0.019))))
              .foregroundStyle(.white.opacity(contrast == .increased ? 1 : 0.89))
              .lineSpacing(compact ? 3 : 5)
              .fixedSize(horizontal: false, vertical: true)
          }
          .frame(maxWidth: max(0, w * 0.49 - inset), alignment: .leading)
          Spacer(minLength: 7)
          footer(compact)
        }
        .padding(.horizontal, inset).padding(.vertical, pad)
      }
      .frame(width: w, height: h)
      .clipped()
    }
    .foregroundStyle(.white)
    .environment(\.colorScheme, .dark)
  }

  private var header: some View {
    HStack(spacing: 14) {
      HStack(spacing: 10) {
        HorizonMark().frame(width: 30, height: 22).accessibilityHidden(true)
        Text("NGHỈ MẮT").tracking(2.4).font(.system(size: 13, weight: .bold))
      }
      .foregroundStyle(mint).accessibilityLabel("Nghỉ Mắt")
      Spacer(minLength: 8)
      VStack(alignment: .trailing, spacing: 6) {
        Text(midpoint && m.previousDayMidpoint ? "Phiên mới sắp bắt đầu" : m.cycleTitle)
          .font(.system(size: 15, weight: .medium)).monospacedDigit()
          .lineLimit(1).minimumScaleFactor(0.8)
        if let cycle = m.cycle, !m.previousDayMidpoint, (2...10).contains(cycle.count) {
          HStack(spacing: 4) {
            ForEach(1..<(cycle.count + 1), id: \.self) { i in
              let part = i < cycle.number ? 1.0 : i == cycle.number ? m.slotFraction : 0.0
              Capsule().fill(.white.opacity(0.24))
                .overlay(alignment: .leading) {
                  Capsule().fill(accent).frame(width: 14 * CGFloat(part))
                }
                .frame(width: 14, height: 4)
            }
          }.accessibilityHidden(true)
        }
      }
      if !welcome && (midpoint || m.resting || waiting) {
        Button { m.foldReminder() } label: { Image(systemName: "minus") }
          .buttonStyle(RestPill(iconOnly: true))
          .keyboardShortcut(.cancelAction)
          .help(waiting ? "Thu gọn và chờ bắt đầu" : "Thu gọn và tiếp tục đếm giờ")
          .accessibilityLabel("Thu gọn")
      }
    }.frame(height: 38)
  }

  private func dial(_ diameter: CGFloat) -> some View {
    ZStack {
      if displayClock {
        Circle().fill(panelBase.opacity(0.72)).padding(9)
        VStack(spacing: 6) {
          Text(welcome ? "Bắt đầu sau" : notice ? "Nghỉ sau" :
            step != nil && !m.guidedShort ? "Bước này còn" : "Còn lại")
            .font(.system(size: min(18, max(13, diameter * 0.06)), weight: .medium))
          Text(m.time).font(.system(size: diameter * 0.185, weight: .medium, design: .rounded))
            .monospacedDigit()
        }.accessibilityElement(children: .combine)
      } else if plain {
        Image(systemName: waiting ? "checkmark" : m.phase == .eyes ? "eye.slash" : "eye")
          .font(.system(size: diameter * 0.25, weight: .light))
          .foregroundStyle(accent).accessibilityHidden(true)
      }
      if !waiting {
        RestArc(progress: m.progress, accent: accent)
      } else {
        Circle().stroke(accent.opacity(0.65), lineWidth: 1)
      }
    }.frame(width: diameter, height: diameter)
  }

  @ViewBuilder private func footer(_ compact: Bool) -> some View {
    if welcome {
      HStack(spacing: 9) {
        Image(systemName: "clock").accessibilityHidden(true)
        Text(m.cycleHint)
      }.font(.system(size: 15, weight: .medium)).foregroundStyle(mint)
    } else {
      HStack(spacing: compact ? 10 : 14) {
        if notice {
          Button("Nghỉ ngay") { m.rest() }
            .buttonStyle(RestPill(fill: gold)).keyboardShortcut(.defaultAction)
          Button("Hoãn 5 phút") { m.snooze() }
            .buttonStyle(RestPill()).keyboardShortcut(.cancelAction).disabled(m.testing > 0)
        } else if midpoint {
          Button("Bỏ qua") { m.resumeMidpoint(completed: false) }
            .buttonStyle(RestPill())
          if !compact {
            Text(m.previousDayMidpoint ? "Hết giờ, bắt đầu phiên mới."
                 : "Sau khi nghỉ · Còn \(clock(m.settings.halfWork)) làm việc")
              .font(.system(size: 14)).monospacedDigit().foregroundStyle(.white.opacity(0.82))
          }
        } else if waiting {
          Button { m.startNext() } label: {
            HStack(spacing: 12) {
              Text("Bắt đầu phiên mới")
              Image(systemName: "return").accessibilityHidden(true)
            }
          }.buttonStyle(RestPill(fill: mint)).keyboardShortcut(.defaultAction)
        } else {
          Button {
            guard m.resting else { return }
            m.showTime.toggle()
            m.snapshot()
            m.objectWillChange.send()
          } label: {
            HStack(spacing: 9) {
              Image(systemName: "clock").accessibilityHidden(true)
              Text(m.showTime ? "Ẩn đồng hồ" : "Hiện đồng hồ")
            }
          }.buttonStyle(RestPill())
          if !compact && m.testing == 0 {
            Text(m.automatic ? "Hết giờ nghỉ, phiên mới tự bắt đầu." : "Hết giờ nghỉ, bạn chọn lúc bắt đầu phiên mới.")
              .font(.system(size: 14))
              .foregroundStyle(.white.opacity(0.82))
          }
        }
      }
    }
  }
}

private struct RestPill: ButtonStyle {
  @LocalState private var hovered = false
  @Environment(\.isEnabled) private var enabled
  @Environment(\.colorSchemeContrast) private var contrast
  var fill: Color?
  var iconOnly = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 15, weight: .semibold))
      .foregroundStyle(fill == nil ? .white : ink)
      .padding(.horizontal, iconOnly ? 0 : 22)
      .frame(width: iconOnly ? 38 : nil, height: iconOnly ? 38 : 46)
      .background(fill ?? .white.opacity(0.10), in: Capsule())
      .overlay {
        Capsule().fill(.white.opacity(hovered && enabled ? 0.12 : 0)).allowsHitTesting(false)
        if fill == nil {
          Capsule().strokeBorder(.white.opacity(contrast == .increased ? 0.8 : 0.28))
        }
      }
      .contentShape(Capsule())
      .onHover { hovered = $0 }
      .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
  }
}
