import SwiftUI

struct StatusHeader: View {
    let state: HeadphoneState

    @State private var sliderVolume: Double = 0
    @State private var isDragging = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "headphones")
                    .font(.title2)
                Text(state.deviceName)
                    .font(.headline)
                Spacer()
            }

            HStack {
                Image(systemName: batteryIcon)
                Text("\(state.batteryLevel)%")
                    .foregroundStyle(state.batteryLevel < 20 ? .red : .primary)

                Spacer()

                if !state.firmwareVersion.isEmpty {
                    Text("FW: \(state.firmwareVersion)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // Volume slider
            HStack(spacing: 6) {
                Image(systemName: "speaker.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Slider(value: $sliderVolume, in: 0...1) { dragging in
                    isDragging = dragging
                    if !dragging {
                        Task { await state.setVolume(sliderVolume) }
                    }
                }

                Image(systemName: "speaker.wave.3.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .onChange(of: state.volume) { _, newValue in
                if !isDragging {
                    sliderVolume = newValue
                }
            }
            .onAppear {
                sliderVolume = state.volume
            }
        }
        .padding(.horizontal, 8)
    }

    private var batteryIcon: String {
        switch state.batteryLevel {
        case 0..<13: "battery.0percent"
        case 13..<38: "battery.25percent"
        case 38..<63: "battery.50percent"
        case 63..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}
