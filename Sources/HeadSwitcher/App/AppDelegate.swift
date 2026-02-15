import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure no dock icon — belt and suspenders with Info.plist LSUIElement
        NSApp.setActivationPolicy(.accessory)
    }
}
