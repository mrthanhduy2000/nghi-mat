import SwiftUI

// The artwork is sampled from the bundled chime rather than a playback timer.
// Keep only a small amplitude envelope per sound. A missing file never blocks settings.
struct ChimeEnvelope: View {
  let tone: Int
  static let bins = 42
  static let samples: [[Float]] = ["Mist", "Wood", "Bell"].map { name in
    (try? Chime(name).envelope(bins: bins)) ?? []
  }
  var body: some View {
    let data = Self.samples[tone]
    Canvas { context, size in
      let step = size.width / CGFloat(Self.bins)
      for (i, sample) in data.enumerated() {
        let height = max(2, CGFloat(sample) * size.height)
        let w = step * 0.57
        let rect = CGRect(
          x: step * (CGFloat(i) + 0.5) - w / 2, y: (size.height - height) / 2, width: w,
          height: height)
        context.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: .foreground)
      }
    }.accessibilityHidden(true)
  }
}

struct PreferenceGroup<Content: View>: View {
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.colorScheme) private var scheme
  @ViewBuilder let content: () -> Content
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
    VStack(alignment: .leading, spacing: 0, content: content)
      .padding(.horizontal, 17).padding(.vertical, 5)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(scheme == .dark ? Color(red: 0.112, green: 0.175, blue: 0.18) : .white, in: shape)
      .overlay(
        shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.4 : 0.105))
          .allowsHitTesting(false))
  }
}

struct NavScene: View {
  let theme: Int
  var body: some View {
    ZStack(alignment: .bottom) {
      panelBase
      PanelScene(theme: theme, resolution: .sample).frame(height: 258).opacity(0.53)
        .overlay(
          LinearGradient(
            colors: [panelBase, .clear, panelBase.opacity(0.53)], startPoint: .top,
            endPoint: .bottom))
    }.accessibilityHidden(true)
  }
}
