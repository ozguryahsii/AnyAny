import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Ekranın ortasında rahat bir başlangıç boyutu.
    let size = NSSize(width: 1180, height: 800)
    if let screen = NSScreen.main {
      let visible = screen.visibleFrame
      let w = min(size.width, visible.width)
      let h = min(size.height, visible.height)
      let origin = NSPoint(x: visible.midX - w / 2, y: visible.midY - h / 2)
      self.setFrame(NSRect(origin: origin, size: NSSize(width: w, height: h)), display: true)
    }
    self.minSize = NSSize(width: 420, height: 560)
    self.title = "AnyAny"

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
