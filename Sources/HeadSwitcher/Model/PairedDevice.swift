import Foundation

struct PairedDevice: Identifiable {
    let id = UUID()
    let address: [UInt8]
    let addressString: String
    let name: String
    let status: DeviceConnectionStatus

    var isControlDevice: Bool { status == .thisDevice }
    var isConnected: Bool {
        status == .connected || status == .thisDevice || status == .connectedAlt
    }
}
