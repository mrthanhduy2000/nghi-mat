import ImageIO
import SwiftUI

// Keep a decoded image only as long as a visible SwiftUI view needs it.
// The key space is bounded (two scenes, three sizes). No NSImage(named:) cache.
enum Landscape {
  enum Size: Int { case sample = 360, panel = 912, reminder = 1536 }
  private final class Entry { weak var image: CGImage? }
  private static var entries = [String: Entry]()
  private static let lock = NSLock()

  static func image(night: Bool, size: Size) -> CGImage? {
    let scene = night ? "Dusk" : "Dawn"
    let key = scene + String(size.rawValue)
    lock.lock()
    defer { lock.unlock() }
    if let loaded = entries[key]?.image { return loaded }
    let decoded = autoreleasepool { () -> CGImage? in
      let asset = Bundle.main.url(forResource: scene, withExtension: "png")
      guard let url = asset,
        let source = CGImageSourceCreateWithURL(
          url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
      else { return nil }
      let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: size.rawValue,
      ]
      return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
    let entry = Entry()
    entry.image = decoded
    entries[key] = entry
    return decoded
  }

  static func mix(_ theme: Int, at date: Date = Date()) -> Double {
    guard theme == 0 else { return theme == 2 ? 1 : 0 }
    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
    return shade(Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60)
  }
}

struct LandscapeLayers: View {
  let theme: Int
  let size: Landscape.Size
  var body: some View {
    let t = Landscape.mix(theme)
    ZStack(alignment: .trailing) {
      if theme != 3 && t < 1, let day = Landscape.image(night: false, size: size) {
        Image(decorative: day, scale: 1).resizable().scaledToFill()
      }
      if theme != 3 && t > 0, let night = Landscape.image(night: true, size: size) {
        Image(decorative: night, scale: 1).resizable().scaledToFill().opacity(t)
      }
    }.accessibilityHidden(true)
  }
}
