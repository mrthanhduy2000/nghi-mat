import SwiftUI

typealias LocalState<Value> = SwiftUI.State<Value>

let tabs = ["Lịch nghỉ", "Hiển thị", "Chăm sóc mắt", "Âm báo", "Hệ thống", "Lịch sử"]
let symbols = ["calendar", "sun.max", "eye", "bell", "macbook", "chart.bar"]
let themes = ["Tự động", "Ban ngày", "Ban đêm", "Nền trơn"]
let tones = ["Sương mai", "Mộc", "Ngân dài"]
// Pastel foregrounds on dark surfaces. Light surfaces use deeper text inks.
let mint = Color(red: 182/255, green: 231/255, blue: 212/255)
let sky = Color(red: 190/255, green: 221/255, blue: 250/255)
let gold = Color(red: 1, green: 202/255, blue: 181/255)
let ink = Color(red: 9/255, green: 25/255, blue: 35/255)
let paper = Color(red: 247/255, green: 250/255, blue: 247/255)

struct LiveSection<Content: View>: View {
  @ObservedObject var pulse: ViewPulse
  private let content: () -> Content

  init(_ pulse: ViewPulse, @ViewBuilder content: @escaping () -> Content) {
    self.pulse = pulse
    self.content = content
  }
  var body: some View { content() }
}

struct SettingsView: View {
  @ObservedObject var m: Model
  @LocalState var page: Int
  @LocalState var draft: [String]
  @LocalState private var midpoint: Int
  @LocalState private var showDetails = false
  @LocalState private var confirmClose = false
  @LocalState var issue: (Int, String)?
  @FocusState var focus: Int?
  var dismiss: () -> Void
  init(m: Model, page: Int, dismiss: @escaping () -> Void) {
    self.m = m
    self.dismiss = dismiss
    _page = LocalState(initialValue: page)
    _draft = LocalState(initialValue: m.settings.values.map(String.init))
    _midpoint = LocalState(initialValue: m.settings.midpoint)
  }
  private func closeRequested() {
    if changed { confirmClose = true } else { dismiss() }
  }
  func save() {
    guard changed else { return }
    if let error = Schedule.error(draft) {
      issue = error
      showDetails = true
      focus = error.0
      DispatchQueue.main.async { (NSApp.keyWindow?.firstResponder as? NSTextView)?.selectAll(nil) }
    } else if let value = parsed {
      if m.apply(value) {
        m.hasDraft = false
        dismiss()
      } else {
        issue = (0, m.db.problem)
      }
    }
  }
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  private var jade: Color { scheme == .dark ? mint : Color(red: 0.025, green: 0.37, blue: 0.31) }
  private var onJade: Color { scheme == .dark ? panelBase : .white }
  private var muted: Color { Color.primary.opacity(contrast == .increased ? 0.90 : 0.67) }
  private var rule: Color { Color.primary.opacity(contrast == .increased ? 0.32 : 0.095) }
  private var canvas: Color {
    scheme == .dark
      ? Color(red: 0.081, green: 0.126, blue: 0.129) : paper
  }
  private var pageIntro: String {
    switch page {
    case 0: return "Chọn nhịp làm việc và xem trước các khoảng nghỉ."
    case 1: return "Chọn khung cảnh, kiểu bảng nhanh và thông tin trên thanh menu."
    case 2: return "Lời nhắc nhẹ trong lúc làm việc và hướng dẫn khi nghỉ."
    case 3: return "Chọn tiếng chuông và nghe thử ở âm lượng mong muốn."
    case 4: return "Khởi động, khóa màn hình và trạng thái của máy."
    default: return "Chọn một chỉ số để xem thay đổi theo ngày hoặc tháng."
    }
  }
  private var parsed: Schedule? { Schedule.parse(draft, midpoint: midpoint) }
  private var changed: Bool { parsed != m.settings }
  // ImageRenderer cannot draw AppKit scroll views or the native text editor.
  private var printing: Bool { args.contains("--history-only") }
  private var separator: some View { Rectangle().fill(rule).frame(height: 1) }

  var body: some View {
    GeometryReader { g in
      let narrow = g.size.width < 818
      HStack(spacing: 0) {
        sidebar(compact: narrow)
        Rectangle().fill(rule).frame(width: 0.5)
        VStack(alignment: .leading, spacing: 0) {
          HStack {
            VStack(alignment: .leading, spacing: 5) {
              Text(tabs[page]).font(.system(size: 33, weight: .medium, design: .serif))
                .accessibilityAddTraits(.isHeader)
              Text(pageIntro).font(.system(size: 13)).foregroundStyle(muted)
                .lineLimit(2).minimumScaleFactor(0.9)
            }
            Spacer()
            if changed {
              Text("Lịch chưa lưu").font(.system(size: 12, weight: .medium)).foregroundStyle(jade)
            }
            Button(action: closeRequested) {
              Image(systemName: "xmark").font(.system(size: 13, weight: .medium))
                .frame(width: 30, height: 30)
            }.buttonStyle(SurfaceButton(fill: Color.primary.opacity(0.05), radius: 16))
              .accessibilityLabel("Đóng cài đặt").keyboardShortcut(.cancelAction).help("Đóng (Esc)")
          }.padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 20)
          if printing {
            content.frame(maxHeight: .infinity, alignment: .top)
          } else {
            ScrollViewReader { proxy in
              ScrollView([.horizontal, .vertical]) {
                content.frame(width: max(595, g.size.width - (narrow ? 65 : 204) - 0.5))
              }.id(page).onChange(of: showDetails) { showing in
                if showing && page == 0 {
                  proxy.scrollTo("schedule-fields", anchor: .bottom)
                }
              }
            }
          }
          if page == 0 { saveBar }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }.background(canvas).tint(jade)
        .onChange(of: changed) { m.hasDraft = $0 }
        .onReceive(m.requestCloseSettings) { _ in closeRequested() }
        .alert("Lưu lịch nghỉ trước khi đóng?", isPresented: $confirmClose) {
          Button("Lưu lịch") {
            page = 0
            save()
          }
          Button("Bỏ thay đổi", role: .destructive) {
            m.hasDraft = false
            dismiss()
          }
          Button("Tiếp tục chỉnh sửa", role: .cancel) { page = 0 }
        } message: {
          Text("Lưu lịch sẽ bắt đầu lại từ phiên đầu. Lịch sử đã ghi vẫn được giữ.")
        }
        .onReceive(m.selectSettingsPage) { requested in
          focus = nil
          page = requested
        }
    }
  }

  private func sidebar(compact: Bool) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 10) {
        HorizonMark().frame(width: 28, height: 21).foregroundStyle(mint)
        if !compact {
          Text("NGHỈ MẮT").tracking(1.8).font(.system(size: 12.5, weight: .bold))
        }
      }.padding(.leading, compact ? 6 : 11).frame(height: 36).padding(.top, 22).padding(.bottom, 19)
        .accessibilityElement(children: .ignore).accessibilityLabel("Nghỉ Mắt")
      ForEach(tabs.indices, id: \.self) { i in
        let current = page == i
        if i == 5 {
          Rectangle().fill(.white.opacity(0.15)).frame(height: 1)
            .padding(.vertical, 10).padding(.horizontal, 10)
        }
        Button {
          focus = nil
          page = i
        } label: {
          HStack(spacing: 10) {
            Image(systemName: symbols[i]).font(.system(size: 15, weight: .medium))
              .foregroundStyle(current ? mint : .white.opacity(0.78)).frame(width: 20)
            if !compact {
              Text(tabs[i]).font(.system(size: 13.5, weight: current ? .semibold : .regular))
                .lineLimit(1).minimumScaleFactor(0.89)
              Spacer(minLength: 0)
              if i == 0 && changed {
                Circle().fill(gold).frame(width: 6, height: 6)
              } else if current && i != 2 {
                Text("⌘\(i+1)").font(.system(size: 11, weight: .medium)).foregroundStyle(
                  mint.opacity(0.85)
                )
                .accessibilityHidden(true)
              }
            }
          }.foregroundStyle(current ? mint : .white.opacity(0.93))
            .padding(.horizontal, compact ? 9 : 12).frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 41).contentShape(Rectangle())
        }.buttonStyle(SurfaceButton(fill: current ? mint.opacity(0.15) : .clear, radius: 11))
          .keyboardShortcut(KeyEquivalent(Character(String(i + 1))))
          .help("\(tabs[i]) (⌘\(i+1))").accessibilityLabel(tabs[i])
          .accessibilityAddTraits(current ? .isSelected : [])
      }
      Spacer(minLength: 8)
      if !compact {
        ViewThatFits(in: .vertical) {
          VStack(alignment: .leading, spacing: 6) {
            Text(m.settings.profile).font(.system(size: 12, weight: .semibold)).foregroundStyle(
              mint)
            LiveSection(m.clockPulse) {
              Text(m.phase == .wait ? "Sẵn sàng" : m.cueTime)
                .font(.system(size: 30, weight: .light)).monospacedDigit()
                .accessibilityLabel(m.phase == .wait ? "Sẵn sàng" : m.spokenTime)
              Text(m.slotName + " · " + (m.paused ? "Tạm dừng" : m.dialHeading))
                .font(.system(size: 12)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Rectangle().fill(.white.opacity(0.23)).frame(height: 1).padding(.vertical, 10)
            version
          }.padding(.horizontal, 12).padding(.bottom, 24)
          version.padding(.leading, 12).padding(.bottom, 18)
          Color.clear.frame(height: 0)
        }
      }
    }.padding(.horizontal, 12).frame(width: compact ? 65 : 204).frame(maxHeight: .infinity)
      .foregroundStyle(.white).background(NavScene(theme: m.prefs.theme)).environment(
        \.colorScheme, .dark)
  }
  private var version: some View {
    let number =
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    let version = Bundle.main.object(forInfoDictionaryKey: "NghiMatRelease") as? String ?? ""
    return Text("Nghỉ Mắt \(version)  ·  \(number)").font(.system(size: 12)).foregroundStyle(
      .white.opacity(0.77))
  }
  private var content: some View {
    VStack(alignment: .leading, spacing: 18) {
      switch page {
      case 0: schedule
      case 1: appearance
      case 2: care
      case 3: audio
      case 4: smart
      default: HistoryView(m: m)
      }
      if !m.db.problem.isEmpty { Text(m.db.problem).foregroundStyle(.orange) }
    }.font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 32).padding(.bottom, 20)
  }

  private func heading(_ text: String) -> some View {
    Text(text).font(.system(size: 16, weight: .semibold)).accessibilityAddTraits(.isHeader)
  }

  private func note(_ text: String) -> some View {
    Text(text).font(.system(size: 13)).foregroundStyle(muted).lineSpacing(3)
      .fixedSize(horizontal: false, vertical: true)
  }

  private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 6) {
        if selected { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
        Text(title).lineLimit(1).minimumScaleFactor(0.9)
      }.font(.system(size: 13, weight: .medium)).padding(.horizontal, 15).frame(height: 33)
        .foregroundStyle(selected ? onJade : Color.primary)
    }.buttonStyle(SurfaceButton(fill: selected ? jade : Color.primary.opacity(0.065), radius: 18))
      .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func load(_ s: Schedule) {
    focus = nil
    draft = s.values.map(String.init)
    midpoint = s.midpoint
    issue = nil
  }
  private func preset(_ title: String, _ s: Schedule, _ symbol: String) -> some View {
    let current = parsed == s
    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    return Button {
      load(s)
    } label: {
      VStack(alignment: .leading, spacing: 7) {
        HStack(spacing: 8) {
          Image(systemName: symbol).frame(width: 17)
          Text(title).lineLimit(1).minimumScaleFactor(0.82)
          Spacer(minLength: 0)
          if current { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
        }.font(.system(size: 14, weight: .semibold))
        Text(
          s.midpoint > 0
            ? "Nghỉ sau \(s.work / 2) phút" + (s.work % 2 == 0 ? "" : " 30 giây")
            : "Nghỉ sau \(s.work) phút"
        )
        .font(.system(size: 12.5)).opacity(current ? 0.9 : 0.82).lineLimit(1).minimumScaleFactor(
          0.85)
      }.foregroundStyle(current ? onJade : Color.primary)
        .padding(.horizontal, 13).frame(maxWidth: .infinity, alignment: .leading).frame(height: 75)
        .overlay(shape.strokeBorder(current ? Color.clear : rule))
    }.buttonStyle(SurfaceButton(fill: current ? jade : Color.primary.opacity(0.035), radius: 14))
      .accessibilityAddTraits(current ? .isSelected : [])
      .help("\(s.work) phút mỗi phiên · \(s.seconds(.short)) giây nghỉ ngắn")
  }
  private var saveBar: some View {
    VStack(spacing: 0) {
      separator
      HStack(spacing: 14) {
        if let err = Schedule.error(draft) ?? issue {
          Text("\(Schedule.names[err.0]) · \(err.1)").font(.system(size: 12, weight: .medium))
            .foregroundStyle(scheme == .dark ? gold : Color(red: 0.70, green: 0.21, blue: 0.10))
        } else {
          note(
            changed
              ? "Lưu sẽ đặt lại chu kỳ hôm nay và giữ lịch sử."
              : "Chọn một mẫu hoặc nhập thời lượng riêng.")
        }
        Spacer(minLength: 0)
        if changed {
          Button("Hoàn tác") { load(m.settings) }.buttonStyle(.plain).foregroundStyle(muted)
          Button(action: save) {
            Text("Lưu và bắt đầu lại").foregroundStyle(onJade).font(
              .system(size: 13, weight: .semibold)
            )
            .padding(.horizontal, 18).frame(height: 36)
          }.buttonStyle(SurfaceButton(fill: jade, radius: 20)).keyboardShortcut(.defaultAction)
        } else {
          Label("Đã lưu", systemImage: "checkmark.circle").foregroundStyle(jade).fontWeight(.medium)
        }
      }.padding(.horizontal, 32).frame(height: 68)
    }
  }
  private let fieldNames = [
    "Phiên làm việc", "Tổng nghỉ ngắn", "Nghỉ vừa sau", "Thời gian nghỉ vừa",
    "Nghỉ dài sau", "Thời gian nghỉ dài", "Báo trước", "Trong đó, nhắm mắt",
  ]
  private func valueField(_ i: Int) -> some View {
    let bounds = Schedule.bounds[i]
    let unit = [1, 6, 7].contains(i) ? "giây" : "phút"
    let border: Color = issue?.0 == i ? .orange : (focus == i ? jade : rule)
    return HStack(spacing: 6) {
      Text(fieldNames[i]).lineLimit(1).minimumScaleFactor(0.85)
      Spacer(minLength: 4)
      HStack(spacing: 6) {
        Group {
          if printing {
            Text(draft[i]).frame(maxWidth: .infinity, alignment: .trailing)
          } else {
            TextField(Schedule.names[i], text: $draft[i]).labelsHidden()
              .textFieldStyle(.plain).multilineTextAlignment(.trailing)
              .focused($focus, equals: i).onSubmit(save)
              .onChange(of: draft[i]) { _ in issue = nil }
          }
        }.frame(width: 37).monospacedDigit().fontWeight(.medium)
        Text(unit).foregroundStyle(muted).font(.system(size: 12)).frame(
          width: 30, alignment: .leading)
      }.padding(.horizontal, 9).frame(height: 34)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
        .overlay(
          RoundedRectangle(cornerRadius: 9).strokeBorder(border, lineWidth: focus == i ? 1.5 : 1)
            .allowsHitTesting(false)
        )
        .contentShape(Rectangle()).onTapGesture { focus = i }
        .help("\(Schedule.names[i]) · \(bounds.lowerBound)–\(bounds.upperBound)")
    }.frame(maxWidth: .infinity).frame(height: 53)
  }

  private var schedule: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 9) {
        preset("Đang phục hồi", .recovery, "leaf")
        preset("Khô mắt nhiều", .dryEyes, "drop")
        preset("Bình thường", .standard, "sun.max")
      }
      midpointSetting.padding(.horizontal, 4).padding(.vertical, 2)
      if let s = parsed {
        RhythmPreview(schedule: s)
      } else {
        RhythmPreview(schedule: m.settings).hidden().overlay {
          Label(
            "Kiểm tra lại thời lượng để xem trước lịch nghỉ.", systemImage: "exclamationmark.circle"
          )
          .foregroundStyle(muted)
        }
      }
      HStack(spacing: 9) {
        Button {
          focus = nil
          showDetails.toggle()
        } label: {
          HStack(spacing: 8) {
            Image(systemName: showDetails ? "chevron.down" : "chevron.right")
              .font(.system(size: 11, weight: .bold)).frame(width: 12)
            Text("Tùy chỉnh thời lượng").fontWeight(.medium)
          }.foregroundStyle(jade).frame(height: 34)
        }.buttonStyle(SurfaceButton(radius: 9))
          .accessibilityValue(showDetails ? "Đã mở rộng" : "Đã thu gọn")
        Spacer(minLength: 0)
        alternatePreset("20–20–20", Schedule(far: 20, midpoint: 0))
        alternatePreset("Phiên 15 phút", Schedule(work: 15, medium: 45, longer: 90, midpoint: 0))
      }
      if showDetails { PreferenceGroup { fields }.id("schedule-fields") }
    }
  }
  private func alternatePreset(_ title: String, _ s: Schedule) -> some View {
    choice(title, selected: parsed == s) { load(s) }
  }
  private var midpointSetting: some View {
    let enabled = Binding<Bool>(
      get: { midpoint > 0 },
      set: {
        midpoint = $0 ? 20 : 0
        issue = nil
      })
    return Toggle(isOn: enabled) {
      VStack(alignment: .leading, spacing: 4) {
        Text("Nghỉ 20 giây giữa mỗi phiên").font(.system(size: 15, weight: .semibold))
        if let s = parsed, s.midpoint > 0 {
          let half = Int(s.halfWork)
          let when = half < 60 ? "30 giây" : "\(half / 60) phút" + (half % 60 > 0 ? " 30 giây" : "")
          note("Sau \(when) làm việc, đồng hồ tạm dừng để bạn nhìn xa.")
        } else if midpoint > 0 {
          note("Đồng hồ tạm dừng ở giữa phiên để bạn nhìn xa.")
        } else {
          note("Bật để tạm dừng đồng hồ và nhìn xa khi làm được nửa phiên.")
        }
      }
    }.toggleStyle(
      JadeSwitch(tint: scheme == .dark ? mint : Color(red: 0.29, green: 0.76, blue: 0.6)))
  }
  private var fields: some View {
    VStack(spacing: 0) {
      HStack(spacing: 36) {
        valueField(0)
        valueField(6)
      }
      separator
      HStack(spacing: 36) {
        valueField(1)
        valueField(7)
      }
      separator
      HStack(spacing: 36) {
        valueField(2)
        valueField(3)
      }
      separator
      HStack(spacing: 36) {
        valueField(4)
        valueField(5)
      }
    }
  }
  private func setting(_ text: String, _ symbol: String, _ isOn: Binding<Bool>) -> some View {
    Toggle(isOn: isOn) {
      HStack(spacing: 12) {
        Image(systemName: symbol).frame(width: 22).foregroundStyle(jade).accessibilityHidden(true)
        Text(text)
      }
    }.toggleStyle(
      JadeSwitch(tint: scheme == .dark ? mint : Color(red: 0.29, green: 0.76, blue: 0.6))
    )
    .frame(height: 50)
  }

  private func sceneChoice(_ i: Int) -> some View {
    let selected = m.prefs.theme == i
    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    return Button {
      m.pref(\.theme).wrappedValue = i
    } label: {
      VStack(spacing: 0) {
        PanelScene(theme: i, resolution: .sample).frame(height: 82).overlay {
          Image(
            systemName: [
              "circle.lefthalf.filled", "sun.max.fill", "moon.stars.fill", "square.fill",
            ][i]
          )
          .font(.system(size: 22, weight: .regular)).foregroundStyle(.white)
          .shadow(color: .black.opacity(0.7), radius: 4).accessibilityHidden(true)
        }
        HStack(spacing: 6) {
          Text(themes[i])
          if selected { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
        }.foregroundStyle(selected ? jade : Color.primary)
          .font(.system(size: 13, weight: .semibold)).frame(height: 39)
      }.clipShape(shape).overlay(
        shape.strokeBorder(selected ? jade : rule, lineWidth: selected ? 2 : 1))
    }.buttonStyle(
      SurfaceButton(fill: selected ? jade.opacity(0.095) : Color.primary.opacity(0.035), radius: 14)
    )
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
  private var reminderChoices: some View {
    VStack(alignment: .leading, spacing: 10) {
      heading("Thông báo nghỉ ngơi")
      HStack(spacing: 7) {
        ForEach(ReminderPlacement.allCases, id: \.self) { placement in
          let selected = m.prefs.reminderPlacement == placement
          let center = placement == .center
          Button {
            m.pref(\.reminderPlacement).wrappedValue = placement
          } label: {
            VStack(spacing: 8) {
              ZStack {
                RoundedRectangle(cornerRadius: 5).strokeBorder(selected ? jade : muted, lineWidth: 1)
                RoundedRectangle(cornerRadius: center ? 3 : 2)
                  .fill(selected ? jade : muted)
                  .frame(width: center ? 30 : 20, height: center ? 18 : 7)
                  .offset(x: center ? 0 : placement.left ? -12 : 12,
                          y: center ? 0 : placement.bottom ? 9 : -9)
              }.frame(width: 54, height: 36).accessibilityHidden(true)
              Text(center ? "Giữa" : placement.label).lineLimit(1).minimumScaleFactor(0.75)
                .font(.system(size: 12, weight: .medium))
            }.frame(maxWidth: .infinity).padding(.vertical, 11)
              .foregroundStyle(selected ? jade : Color.primary)
              .overlay(RoundedRectangle(cornerRadius: 13)
                .strokeBorder(selected ? jade : rule, lineWidth: selected ? 2 : 1))
          }.buttonStyle(SurfaceButton(fill: selected ? jade.opacity(0.10) : Color.primary.opacity(0.035), radius: 13))
            .accessibilityLabel(center ? "Màn hình lớn ở giữa" : "Thanh nhỏ ở góc " + placement.label.lowercased())
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
      }
      note(m.prefs.reminderPlacement == .center
        ? "Mở cửa sổ lớn ở giữa cho cả nghỉ giữa phiên và nghỉ cuối phiên."
        : "Hiện thanh nhỏ ở góc đã chọn, giữ nguyên tiêu điểm bàn phím.")
    }
  }
  @ViewBuilder private var appearance: some View {
    reminderChoices
    HStack(spacing: 10) {
      ForEach(themes.indices, id: \.self) { i in sceneChoice(i) }
    }
    note(
      "Tự động đổi cảnh từ 6–8 giờ và 17–19 giờ. Nền trơn không tải ảnh khi đếm giờ."
    )
    PreferenceGroup {
      setting("Đồng hồ chỉ hiện số", "textformat.123", m.pref(\.numbersOnly))
        .help("Trong bảng đầy đủ, bấm vào giờ để ẩn hoặc hiện vòng đếm.")
      separator
      setting("Thu gọn bảng nhanh", "arrow.down.right.and.arrow.up.left", m.pref(\.compactPanel))
      separator
      setting("Hiện nhãn cạnh biểu tượng mắt", "menubar.rectangle", m.pref(\.label))
      separator
      setting("Hiện số phiên trên thanh menu", "number", m.pref(\.showCycle)).disabled(
        !m.prefs.label)
    }
    PreferenceGroup {
      setting(
        "Báo thời lượng phiên trong 3 giây khi mở máy", "sunrise",
        Binding(get: { m.wake }, set: { _ in m.toggleWake() }))
      separator
      setting(
        "Tự bắt đầu phiên mới sau nghỉ", "arrow.triangle.2.circlepath",
        Binding(get: { m.automatic }, set: { _ in m.toggleAuto() }))
    }
    note(
      "Bấm vào giờ để đổi kiểu đồng hồ. Nhấn ⌘⇧M để thu gọn hoặc mở rộng bảng."
    )
  }
  private func article(_ title: String, _ text: String) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      heading(title)
      note(text)
    }
  }
  private func careItem(_ icon: String, _ title: String, _ text: String) -> some View {
    HStack(alignment: .top, spacing: 14) {
      Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(jade)
        .frame(width: 37, height: 37).background(jade.opacity(0.10), in: Circle())
        .accessibilityHidden(true)
      article(title, text)
    }
  }
  private var blinkNote: String {
    if !m.prefs.blink { return "Lời nhắc chớp mắt đã tắt. Lịch nghỉ vẫn hoạt động." }
    if !m.prefs.label { return "Bật nhãn trên thanh menu ở mục Hiển thị để thấy lời nhắc." }
    if m.settings.work < 5 {
      return "Lời nhắc chỉ hoạt động khi phiên làm việc dài ít nhất 5 phút."
    }

    if m.settings.midpoint > 0
      && (m.prefs.blinkEvery == 0 || m.prefs.blinkEvery * 2 == m.settings.work)
    {
      return "Giữa phiên đã có 20 giây nghỉ. Ứng dụng bỏ qua lời nhắc chớp mắt trùng giờ."
    }
    if m.prefs.blinkEvery >= m.settings.work {
      return "Khoảng nhắc phải ngắn hơn phiên làm việc. Hãy chọn Giữa phiên."
    }
    return "Lời nhắc hiện 7 giây và không phát âm thanh."
      + (m.settings.midpoint > 0 ? " Mốc trùng với giờ nghỉ giữa phiên sẽ được bỏ qua." : "")
  }
  @ViewBuilder private var care: some View {
    PreferenceGroup {
      setting("Nhắc chớp mắt trên thanh menu", "eye", m.pref(\.blink))
      HStack(spacing: 9) {
        ForEach([0, 5, 10], id: \.self) { n in
          choice(n == 0 ? "Giữa phiên" : "Mỗi \(n) phút", selected: m.prefs.blinkEvery == n) {
            m.pref(\.blinkEvery).wrappedValue = n
          }.disabled(n >= m.settings.work)
        }
      }.disabled(!m.prefs.blink || !m.prefs.label || m.settings.work < 5)
      note(blinkNote).padding(.vertical, 12)
    }
    careItem(
      "eye",
      "Sau SMILE Pro",
      "Nếu mắt khó chịu, hãy nghỉ sớm bằng nút Nghỉ ngay. Dùng thuốc nhỏ mắt và tái khám theo hướng dẫn của bác sĩ. Nếu đau nhiều hoặc thị lực giảm đột ngột, hãy đi khám mắt khẩn cấp."
    )
    careItem(
      "mountain.2",
      "Nhìn xa và chớp mắt",
      "Thử nhìn một vật thật ở cách khoảng 6 m. Chớp mắt nhẹ và chậm vài lần. Khi nghỉ dài, hãy đứng dậy và đi lại."
    )
    careItem(
      "desktopcomputer",
      "Góc làm việc",
      "Đặt màn hình cách khoảng một cánh tay, hơi thấp hơn tầm mắt. Xoay màn hình để giảm phản chiếu từ đèn hoặc cửa sổ."
    )
    note(
      "Bạn có thể điều chỉnh lịch nhắc theo nhu cầu. Ứng dụng không cam kết ngăn tái cận. Sau phẫu thuật, hãy theo hướng dẫn của bác sĩ."
    )
    references
  }
  @Environment(\.openURL) private var openURL
  private func reference(_ title: String, destination: URL) -> some View {
    Button {
      openURL(destination)
    } label: {
      HStack(spacing: 7) {
        Text(title)
        Image(systemName: "arrow.up.right").font(.system(size: 11))
      }.foregroundStyle(jade)
    }.buttonStyle(.plain).accessibilityAddTraits(.isLink).help(destination.absoluteString)
  }
  private var references: some View {
    VStack(alignment: .leading, spacing: 12) {
      separator
      Text("Tài liệu tham khảo").font(.headline)
      reference(
        "ZEISS · Chăm sóc sau SMILE Pro",
        destination: URL(
          string:
            "https://www.zeiss.com/vision-care/en/eye-surgery/vision-correction-surgery/smile-pro-laser-eye-surgery/recovery.html"
        )!)
      reference(
        "American Optometric Association · Sử dụng màn hình",
        destination: URL(
          string:
            "https://www.aoa.org/healthy-eyes/eye-and-vision-conditions/computer-vision-syndrome")!)
      reference(
        "Talens-Estarelles và cộng sự · Nhắc nghỉ",
        destination: URL(string: "https://pubmed.ncbi.nlm.nih.gov/35963776/")!)
      reference(
        "Johnson và Rosenfield · Nghỉ 20 giây",
        destination: URL(string: "https://pubmed.ncbi.nlm.nih.gov/36473088/")!)
      reference(
        "International Myopia Institute · Cận thị ở người trưởng thành",
        destination: URL(
          string:
            "https://myopiainstitute.org/imi-whitepaper/imi-onset-and-progression-of-myopia-in-young-adults/"
        )!)
    }.font(.system(size: 13))
  }

  private func adjustVolume(_ delta: Int) {
    m.pref(\.volume).wrappedValue = min(100, max(10, m.prefs.volume + delta))
  }
  private func volumeButton(_ delta: Int, _ icon: String, _ label: String) -> some View {
    Button {
      adjustVolume(delta)
    } label: {
      Image(systemName: icon).foregroundStyle(muted).frame(width: 35, height: 35)
    }.buttonStyle(SurfaceButton()).accessibilityLabel(label).help(label)
      .disabled(delta > 0 ? m.prefs.volume == 100 : m.prefs.volume == 10)
  }

  private func chimeChoice(_ i: Int) -> some View {
    let selected = m.prefs.tone == i
    let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
    return Button {
      m.pref(\.tone).wrappedValue = i
    } label: {
      VStack(alignment: .leading, spacing: 14) {
        ChimeEnvelope(tone: i).frame(height: 41).foregroundStyle(selected ? jade : muted)
        HStack {
          Text(tones[i]).font(.system(size: 14, weight: .medium))
          Spacer()
          if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(jade) }
        }
      }.padding(16).overlay(
        shape.strokeBorder(selected ? jade : rule, lineWidth: selected ? 1.6 : 1))
    }.buttonStyle(
      SurfaceButton(fill: selected ? jade.opacity(0.08) : Color.primary.opacity(0.03), radius: 15)
    )
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
  @ViewBuilder private var audio: some View {
    PreferenceGroup {
      setting("Phát chuông khi nghỉ xong", "bell", m.pref(\.sound))
      separator
      setting("Thêm một nốt khi bắt đầu nghỉ", "music.note", m.pref(\.start)).disabled(
        !m.prefs.sound)
    }
    HStack {
      heading("Tiếng chuông")
      Spacer()
      Button {
        m.play(false, sample: true)
      } label: {
        Label("Nghe thử", systemImage: "play.fill").font(.system(size: 13, weight: .semibold))
          .padding(.horizontal, 16).frame(height: 35).foregroundStyle(onJade)
      }.buttonStyle(SurfaceButton(fill: jade, radius: 18)).accessibilityLabel(
        "Nghe thử " + tones[m.prefs.tone])
    }
    HStack(spacing: 10) {
      ForEach(tones.indices, id: \.self) { i in chimeChoice(i) }
    }
    separator
    HStack {
      heading("Âm lượng trong ứng dụng")
      Spacer()
      Text("\(m.prefs.volume)%").monospacedDigit().foregroundStyle(jade)
    }
    HStack(spacing: 9) {
      volumeButton(-10, "speaker.wave.1", "Giảm âm lượng")
      HStack(spacing: 3) {
        ForEach(1...10, id: \.self) { step in
          Button {
            m.pref(\.volume).wrappedValue = step * 10
          } label: {
            Capsule().fill(step * 10 <= m.prefs.volume ? jade : Color.primary.opacity(0.15))
              .frame(height: 7).frame(maxWidth: .infinity).frame(height: 32).contentShape(
                Rectangle())
          }.buttonStyle(SurfaceButton(radius: 6)).help("\(step * 10)%")
            .accessibilityLabel("Âm lượng \(step * 10)%")
        }
      }.accessibilityElement(children: .ignore).accessibilityLabel("Âm lượng chuông")
        .accessibilityValue("\(m.prefs.volume)%")
        .accessibilityAdjustableAction { direction in
          adjustVolume(direction == .increment ? 10 : -10)
        }
      volumeButton(10, "speaker.wave.3", "Tăng âm lượng")
    }
    note(
      "Chuông vẫn hoạt động khi thu gọn. Âm thanh phụ thuộc vào đầu ra và chế độ tắt tiếng của máy."
    )
    if !m.feedback.isEmpty { Text(m.feedback).foregroundStyle(jade) }
  }

  @ViewBuilder private var smart: some View {
    PreferenceGroup {
      setting(
        "Tự chạy khi đăng nhập", "power",
        Binding(
          get: { m.login },
          set: { m.setLogin($0) }))
      separator
      setting(
        "Về phiên đầu khi khóa màn hình", "lock.laptopcomputer",
        m.pref(\.resetOnDarkLock))
    }
    note(
      "Khóa máy sẽ kết thúc cả lượt nghỉ đang diễn ra. Lịch sử và trạng thái tạm dừng được giữ lại. Gập nắp, cho máy ngủ hoặc tắt màn hình khi tạm dừng luôn đưa về phiên đầu."
    )
    separator
    heading("Trạng thái máy")
    LiveSection(m.sensorPulse) {
      VStack(alignment: .leading, spacing: 9) {
        Text(m.sensor).font(.system(size: 16, weight: .medium)).foregroundStyle(jade)
        note("Lần đọc được nắp gần nhất · " + m.checked)
        if let (stamp, reason) = m.lastReset {
          separator
          Text("Lần gần nhất về phiên đầu").fontWeight(.medium)
          note(stamp.formatted(date: .abbreviated, time: .standard) + " · " + reason)
        }
      }.padding(20).frame(maxWidth: .infinity, alignment: .leading).background(
        jade.opacity(0.075), in: RoundedRectangle(cornerRadius: 15))
    }
    HStack(spacing: 10) {
      choice("Kiểm tra lại", selected: false) { m.verify() }
      choice("Báo cáo chẩn đoán", selected: false) { m.diagnose() }
    }
    LiveSection(m.sensorPulse) {
      if !m.sensorFeedback.isEmpty { Text(m.sensorFeedback).foregroundStyle(jade) }
    }
    note("Chủ đề · " + themes[m.prefs.theme] + ". Chế độ tự động dùng giờ địa phương để đổi cảnh.")
  }
}
