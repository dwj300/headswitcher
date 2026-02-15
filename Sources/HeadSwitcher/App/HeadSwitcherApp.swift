import SwiftUI

@main
struct HeadSwitcherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var headphoneState = HeadphoneState()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(state: headphoneState)
        } label: {
            Label(
                headphoneState.isConnected ? "Connected" : "Disconnected",
                systemImage: headphoneState.isConnected ? "headphones" : "headphones.circle"
            )
        }
        .menuBarExtraStyle(.window)
    }
}
