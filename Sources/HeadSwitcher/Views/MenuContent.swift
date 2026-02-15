import SwiftUI

struct MenuContent: View {
    let state: HeadphoneState

    private var sortedDevices: [PairedDevice] {
        // Show connected devices first, then disconnected
        state.pairedDevices.sorted { a, b in
            if a.isConnected != b.isConnected { return a.isConnected }
            return false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if state.isConnected {
                StatusHeader(state: state)
                Divider()

                if !sortedDevices.isEmpty {
                    Text("Audio Source")
                        .font(.headline)
                        .padding(.horizontal, 8)

                    ForEach(sortedDevices) { device in
                        DeviceRow(
                            device: device,
                            isActiveSource: device.addressString == state.activeDeviceAddress
                        ) {
                            Task { await state.switchToDevice(device) }
                        }
                    }
                }

                if state.isSwitching {
                    HStack {
                        ProgressView()
                            .controlSize(.small)
                        Text("Switching...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                }

                if let error = state.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding(.horizontal, 8)
                }

                Divider()

                Button("Refresh") {
                    Task { await state.refreshAll() }
                }
                .keyboardShortcut("r")

            } else if state.isLoading {
                ProgressView("Connecting...")
                    .padding()

            } else {
                if let error = state.errorMessage {
                    Text(error)
                        .foregroundStyle(.secondary)
                        .padding()
                } else {
                    Text("Not connected")
                        .foregroundStyle(.secondary)
                        .padding()
                }

                Button("Connect") {
                    Task { await state.connectToHeadphones() }
                }
            }

            Divider()

            Button("Quit HeadSwitcher") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(12)
        .frame(width: 300)
        .task {
            if !state.isConnected && !state.isLoading {
                await state.connectToHeadphones()
            }
        }
    }
}
