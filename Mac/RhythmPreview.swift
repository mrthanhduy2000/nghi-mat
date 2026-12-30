import SwiftUI

// A preview is deliberately local to the schedule editor. Inspecting a slot
// never starts work, modifies the draft, or moves the running timer.
struct RhythmPreview: View {
  let schedule: Schedule
  @LocalState private var pinned: Int?
  @LocalState private var hovered: Int?
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  private var palette: ReviewColors { ReviewColors(scheme: scheme, contrast: contrast) }
  private var jade: Color { palette.jade }
  private var muted: Color { palette.muted }

  private func elapsed(_ seconds: Int) -> String {
    let h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60
    return [h > 0 ? "\(h) giờ" : nil, m > 0 ? "\(m) phút" : nil, s > 0 ? "\(s) giây" : nil]
      .compactMap { $0 }.joined(separator: " ")
  }

  var body: some View {
    let cycle = SessionCycle(schedule: schedule, target: schedule.work)
    let sequence = cycle.kinds
    let rest = sequence.reduce(schedule.midpoint * cycle.count) { $0 + schedule.seconds($1) }
    let work = schedule.longer * 60
    let inspection = (hovered ?? pinned).flatMap { sequence.indices.contains($0) ? $0 : nil }
    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 18) {
        metric("Làm việc", symbol: "clock", seconds: work)
        Rectangle().fill(palette.rule).frame(width: 1, height: 32)
        metric("Nghỉ mắt", symbol: "eye", seconds: rest, color: jade)
        Rectangle().fill(palette.rule).frame(width: 1, height: 32)
        metric("Một chu kỳ", symbol: "arrow.triangle.2.circlepath", seconds: work + rest)
      }
      Rectangle().fill(palette.rule).frame(height: 1)
      HStack {
        Text("\(cycle.count) phiên × \(schedule.work) phút").fontWeight(.semibold)
        Spacer(minLength: 6)
        if schedule.midpoint > 0 {
          HStack(spacing: 6) {
            Circle().fill(jade).frame(width: 6, height: 6).accessibilityHidden(true)
            Text("Sau \(elapsed(Int(schedule.halfWork))) đầu, nghỉ \(schedule.midpoint) giây")
              .foregroundStyle(muted)
          }
        } else {
          Text("Nghỉ sau mỗi phiên").foregroundStyle(muted)
        }
      }.font(.system(size: 13)).monospacedDigit()
      if sequence.count <= 8 {
        HStack(spacing: 6) {
          ForEach(sequence.indices, id: \.self) { i in
            slot(i, kind: sequence[i], inspecting: inspection == i)
          }
        }
      } else {
        // Bound the number of controls even for the 960-slot custom schedule.
        Text("Nghỉ vừa mỗi \(schedule.medium / schedule.work) phiên · Nghỉ dài mỗi \(cycle.count) phiên")
          .font(.system(size: 13, weight: .medium)).foregroundStyle(jade)
      }
      VStack(alignment: .leading, spacing: 3) {
        if sequence.count <= 8, let i = inspection {
          Text(slotDescription(i, kind: sequence[i])).foregroundStyle(jade)
        } else {
          Text(shortGuide)
        }
        Text("Tổng thời gian chưa tính báo trước và chờ bắt đầu phiên mới.")
        if schedule.longer % schedule.medium != 0 {
          Text("Mốc nghỉ vừa có thể thay đổi từ chu kỳ thứ hai.")
        }
      }.font(.system(size: 12)).foregroundStyle(muted)
        .fixedSize(horizontal: false, vertical: true)
    }.padding(.horizontal, 17).padding(.vertical, 14)
      .background(palette.surface, in: shape)
      .overlay(shape.strokeBorder(palette.rule).allowsHitTesting(false))
      .onChange(of: schedule) { _ in pinned = nil; hovered = nil }
  }

  private var shortGuide: String {
    if schedule.far == 30 && schedule.closed == 0 {
      return "Nghỉ ngắn gồm 10 giây chớp mắt nhẹ, rồi 20 giây nhìn xa."
    }
    let tail = schedule.closed > 0 ? " và \(schedule.closed) giây nhắm mắt." : "."
    return "Nghỉ ngắn gồm \(schedule.far) giây nhìn xa" + tail
  }

  private func metric(_ label: String, symbol: String, seconds: Int, color: Color = .primary) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Label(label, systemImage: symbol).font(.system(size: 12, weight: .medium))
        .foregroundStyle(muted)
      Text(elapsed(seconds)).font(.system(size: 21, weight: .medium, design: .rounded))
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.63).foregroundStyle(color)
    }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
  }

  private func slotDescription(_ i: Int, kind: Kind) -> String {
    let minutes = (i + 1) * schedule.work
    return "Hết phiên \(i + 1) · Đã làm \(minutes) phút · \(kind.title) \(elapsed(schedule.seconds(kind)))"
  }

  private func slot(_ i: Int, kind: Kind, inspecting: Bool) -> some View {
    let accent = kind == .long ? palette.ochre : jade
    let fill = inspecting ? accent.opacity(0.13)
      : kind == .short ? Color.primary.opacity(0.042) : accent.opacity(0.09)
    let time = elapsed(schedule.seconds(kind))
    let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    let mark = kind == .short ? muted.opacity(0.62) : accent
    return Button {
      pinned = pinned == i ? nil : i
    } label: {
      VStack(spacing: 5) {
        Text("Phiên \(i + 1)").font(.system(size: 12, weight: .medium))
          .foregroundStyle(muted).lineLimit(1)
        HStack(spacing: 3) {
          Capsule().fill(mark).frame(height: 3)
          if schedule.midpoint > 0 {
            Circle().fill(jade).frame(width: 6, height: 6)
            Capsule().fill(mark).frame(height: 3)
          }
        }.frame(height: 6)
        ViewThatFits(in: .horizontal) {
          Text(time).fixedSize()
          Text(clock(Double(schedule.seconds(kind)))).fixedSize()
        }.font(.system(size: 13, weight: .semibold)).monospacedDigit()
          .foregroundStyle(kind == .short ? Color.primary : accent)
      }.padding(.horizontal, 6).padding(.vertical, 7).frame(maxWidth: .infinity)
        .background(fill, in: shape)
        .overlay(shape.strokeBorder(pinned == i || inspecting ? accent : Color.clear,
                                    lineWidth: pinned == i ? 1.5 : 1))
        .contentShape(shape)
    }.buttonStyle(.plain)
      .onHover { inside in
        if inside { hovered = i } else if hovered == i { hovered = nil }
      }
      .accessibilityLabel(slotDescription(i, kind: kind))
      .accessibilityAddTraits(pinned == i ? .isSelected : [])
      .accessibilityHint("Chọn để giữ phần mô tả, chọn lại để bỏ.")
      .help(slotDescription(i, kind: kind))
  }
}
