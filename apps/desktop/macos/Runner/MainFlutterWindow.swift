import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    self.minSize = NSSize(width: 900, height: 640)
    if let screenFrame = self.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
      self.setFrame(screenFrame, display: true)
    }
  }
}
