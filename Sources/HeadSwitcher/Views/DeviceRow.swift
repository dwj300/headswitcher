import SwiftUI

struct DeviceRow: View {
    let device: PairedDevice
    let isActiveSource: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack {
                Circle()
                    .fill(isActiveSource ? Color.green
                          : device.isConnected ? Color.blue
                          : Color.gray.opacity(0.3))
                    .frame(width: 8, height: 8)

                VStack(alignment: .leading, spacing: 2) {
                    Text(device.name)
                        .fontWeight(isActiveSource ? .semibold : .regular)
                    Text(device.addressString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isActiveSource {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else if device.isConnected {
                    Image(systemName: "link.circle")
                        .foregroundStyle(.blue)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
