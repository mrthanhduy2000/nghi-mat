import Foundation

// Run the shipping layout and preferences without a graphical desktop.
@main struct ReminderLayoutTests {
  static func main() throws {
    let decoder = JSONDecoder()
    for json in [#"{"sound":false}"#, #"{"sound":false,"reminderPlacement":"future"}"#] {
      let old = try decoder.decode(Comfort.self, from: Data(json.utf8))
      precondition(old.reminderPlacement == .center && !old.sound)
    }
    let screens = [
      CGRect(x: 0, y: 40, width: 1440, height: 802),
      CGRect(x: -1920, y: 0, width: 1920, height: 1080),
      CGRect(x: 10, y: -820, width: 1280, height: 820),
      CGRect(x: 0, y: 0, width: 300, height: 104)
    ]
    for place in ReminderPlacement.allCases {
      var prefs = Comfort()
      prefs.reminderPlacement = place
      let copy = try decoder.decode(Comfort.self, from: JSONEncoder().encode(prefs))
      precondition(copy.reminderPlacement == place)
      for screen in screens {
        if place == .center {
          for welcome in [false, true] {
            let rect = Layout.alert(screen, welcome: welcome)
            precondition(screen.contains(rect) && abs(rect.midX - screen.midX) < 0.01
              && abs(rect.midY - screen.midY) < 0.01)
          }
        } else {
          let rect = Layout.midpoint(screen, placement: place)
          precondition(screen.contains(rect) && rect.width <= 366 && rect.height <= 112)
          if screen.width > 400 && screen.height > 150 {
            let left = place == .topLeft || place == .bottomLeft
            let top = place == .topLeft || place == .topRight
            precondition(left ? rect.minX == screen.minX + 16 : rect.maxX == screen.maxX - 16)
            precondition(top ? rect.maxY == screen.maxY - 16 : rect.minY == screen.minY + 16)
          }
        }
      }
      print("PASS", place.rawValue)
    }
  }
}
