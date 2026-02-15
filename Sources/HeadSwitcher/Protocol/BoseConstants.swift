import Foundation

let boseRFCOMMChannelID: UInt8 = 8
let btAddrLength = 6
let boseMaxVolume: UInt8 = 0x18  // 24

enum BoseDeviceID: UInt16 {
    case qc35 = 0x4014
    case qc35II = 0x4020
    case soundLink = 0x400c
    case nc700 = 0x4024
}

enum DeviceConnectionStatus: UInt8 {
    case thisDevice = 0x03     // The device running the RFCOMM control channel
    case connectedAlt = 0x02   // Connected (alternate status byte)
    case connected = 0x01
    case disconnected = 0x00
}

enum BoseCommand {
    static let initHandshake: [UInt8] = [0x00, 0x01, 0x01, 0x00]
    static let getDeviceId: [UInt8] = [0x00, 0x03, 0x01, 0x00]
    static let getBattery: [UInt8] = [0x02, 0x02, 0x01, 0x00]
    static let getFirmware: [UInt8] = [0x00, 0x05, 0x01, 0x00]
    static let getSerial: [UInt8] = [0x00, 0x07, 0x01, 0x00]
    static let getPairedDevices: [UInt8] = [0x04, 0x04, 0x01, 0x00]
    static let getDeviceInfo: [UInt8] = [0x04, 0x05, 0x01, 0x06]
    static let connectDevice: [UInt8] = [0x04, 0x01, 0x05, 0x07, 0x00]
    static let disconnectDevice: [UInt8] = [0x04, 0x02, 0x05, 0x06]
    static let setVolume: [UInt8] = [0x05, 0x05, 0x02, 0x01]
    static let getActiveDevice: [UInt8] = [0x05, 0x01, 0x01, 0x00]
    static let getMusicStatus: [UInt8] = [0x05, 0x02, 0x05, 0x00]
}

enum HeadSwitcherError: LocalizedError {
    case deviceNotFound
    case rfcommOpenFailed(Int32)
    case handshakeFailed
    case notConnected
    case writeFailed(Int32)
    case connectionLost
    case invalidResponse
    case commandFailed
    case timeout

    var errorDescription: String? {
        switch self {
        case .deviceNotFound: "Bose NC 700 not found in paired devices"
        case .rfcommOpenFailed(let code): "RFCOMM open failed (code: \(code))"
        case .handshakeFailed: "Bose handshake failed"
        case .notConnected: "Not connected to headphones"
        case .writeFailed(let code): "Write failed (code: \(code))"
        case .connectionLost: "Connection to headphones lost"
        case .invalidResponse: "Invalid response from headphones"
        case .commandFailed: "Command failed"
        case .timeout: "Operation timed out"
        }
    }
}
