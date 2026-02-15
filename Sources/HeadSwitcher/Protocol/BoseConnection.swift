import Foundation
import os

private let logger = Logger(subsystem: "com.headswitcher.app", category: "Bose")

/// High-level async API for the Bose protocol, porting command logic from based-connect's based.c.
///
/// Protocol response format: [category][command][type][length][...payload]
/// The first 3 bytes identify the response type, byte[3] is the payload length.
/// based-connect hardcoded the length byte in acks, but NC 700 firmware returns
/// different lengths than expected. We verify only the 3-byte prefix and use
/// byte[3] dynamically.
class BoseConnection: @unchecked Sendable {
    private let rfcomm = RFCOMMManager()

    var isConnected: Bool { rfcomm.isConnected }
    var onDisconnect: (() -> Void)? {
        get { rfcomm.onDisconnect }
        set { rfcomm.onDisconnect = newValue }
    }

    // MARK: - Helpers

    /// Send a command and receive a full response (header + payload).
    /// Verifies the 3-byte ack prefix and reads the full payload based on byte[3] length.
    /// Skips unsolicited packets that don't match the expected ack prefix.
    private func sendCommand(_ command: [UInt8], ackPrefix: [UInt8]) async throws -> Data {
        var data = try await rfcomm.sendAndReceive(command, minResponseBytes: 4)

        // Try up to 5 times to find our expected response, skipping unsolicited packets
        for _ in 0..<5 {
            guard data.count >= 4 else {
                throw HeadSwitcherError.invalidResponse
            }

            if BosePacket.verifyAck(data, expected: ackPrefix) {
                let payloadLength = Int(data[3])
                let totalNeeded = 4 + payloadLength

                if data.count < totalNeeded {
                    data = try await rfcomm.readMore(minBytes: totalNeeded)
                }

                guard data.count >= totalNeeded else {
                    throw HeadSwitcherError.invalidResponse
                }

                rfcomm.consumeBytes(totalNeeded)
                return Data(data.prefix(totalNeeded))
            }

            // This packet doesn't match — it's unsolicited. Skip it.
            let unexpectedLength = 4 + Int(data[3])
            logger.debug("Skipping unsolicited packet")
            rfcomm.consumeBytes(unexpectedLength)

            data = try await rfcomm.readMore(minBytes: 4)
        }

        logger.error("Failed to find expected ack after 5 attempts")
        throw HeadSwitcherError.invalidResponse
    }

    // MARK: - Connection

    /// Connect to headphones and perform the Bose handshake.
    func connect(toAddress address: String) async throws {
        // openRFCOMMChannelSync blocks — must run on background thread
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                do {
                    try rfcomm.connect(toAddress: address)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }

        try await performHandshake()
    }

    /// Bose handshake: send 00 01 01 00, expect ack, discard initial data.
    private func performHandshake() async throws {
        _ = try await sendCommand(BoseCommand.initHandshake, ackPrefix: [0x00, 0x01, 0x03])
        logger.info("Handshake complete")
    }

    // MARK: - Queries

    /// Get battery level as a percentage (0-100).
    func getBatteryLevel() async throws -> UInt8 {
        let response = try await sendCommand(BoseCommand.getBattery, ackPrefix: [0x02, 0x02, 0x03])
        guard response.count >= 5 else {
            throw HeadSwitcherError.invalidResponse
        }
        return response[4]
    }

    /// Get firmware version string.
    func getFirmwareVersion() async throws -> String {
        let response = try await sendCommand(BoseCommand.getFirmware, ackPrefix: [0x00, 0x05, 0x03])
        let payloadLength = Int(response[3])
        guard payloadLength > 0 else { return "Unknown" }
        let versionBytes = Array(response[4..<(4 + payloadLength)])
        return String(bytes: versionBytes, encoding: .utf8)?
            .trimmingCharacters(in: .controlCharacters) ?? "Unknown"
    }

    /// Get serial number string.
    func getSerialNumber() async throws -> String {
        let response = try await sendCommand(BoseCommand.getSerial, ackPrefix: [0x00, 0x07, 0x03])
        let payloadLength = Int(response[3])
        guard payloadLength > 0 else { return "Unknown" }
        let serialBytes = Array(response[4..<(4 + payloadLength)])
        return String(bytes: serialBytes, encoding: .utf8) ?? "Unknown"
    }

    /// Get the Bose device ID (e.g. 0x4024 for NC 700).
    func getDeviceId() async throws -> UInt16 {
        let response = try await sendCommand(BoseCommand.getDeviceId, ackPrefix: [0x00, 0x03, 0x03])
        guard response.count >= 6 else {
            throw HeadSwitcherError.invalidResponse
        }
        return UInt16(response[4]) << 8 | UInt16(response[5])
    }

    /// Get list of paired device addresses.
    func getPairedDevices() async throws -> (addresses: [[UInt8]], numConnected: UInt8) {
        let response = try await sendCommand(BoseCommand.getPairedDevices, ackPrefix: [0x04, 0x04, 0x03])

        let payloadLength = Int(response[3])
        guard payloadLength >= 1 else {
            return ([], 0)
        }

        let numConnected = response[4]
        let addrDataLength = payloadLength - 1
        let numDevices = addrDataLength / btAddrLength

        var addresses: [[UInt8]] = []
        for i in 0..<numDevices {
            let offset = 5 + i * btAddrLength
            let addr = Array(response[offset..<(offset + btAddrLength)])
            addresses.append(addr)
        }

        return (addresses, numConnected)
    }

    /// Get info about a specific paired device (name, connection status).
    func getDeviceInfo(address: [UInt8]) async throws -> PairedDevice {
        let packet = BoseCommand.getDeviceInfo + address

        let response = try await sendCommand(packet, ackPrefix: [0x04, 0x05, 0x03])

        let payloadLength = Int(response[3])
        // Payload: [addr (6)] [status (1)] [garbage (2)] [name (variable)]
        guard payloadLength >= 9 else {
            throw HeadSwitcherError.invalidResponse
        }

        let deviceAddress = Array(response[4..<10])
        let statusByte = response[10]
        let status = DeviceConnectionStatus(rawValue: statusByte) ?? .disconnected

        let nameStart = 13  // 4 header + 6 addr + 1 status + 2 garbage
        let nameEnd = 4 + payloadLength
        let name: String
        if nameEnd > nameStart {
            let nameBytes = Array(response[nameStart..<nameEnd])
            name = String(bytes: nameBytes, encoding: .utf8) ?? "Unknown"
        } else {
            name = "Unknown"
        }

        return PairedDevice(
            address: deviceAddress,
            addressString: BosePacket.formatAddress(deviceAddress),
            name: name,
            status: status
        )
    }

    // MARK: - Actions

    /// Switch the headphones' active input to the given device.
    func connectDevice(address: [UInt8]) async throws {
        let packet = BoseCommand.connectDevice + address
        _ = try await sendCommand(packet, ackPrefix: [0x04, 0x01, 0x07])
    }

    /// Disconnect a specific device from the headphones.
    func disconnectDevice(address: [UInt8]) async throws {
        let packet = BoseCommand.disconnectDevice + address
        _ = try await sendCommand(packet, ackPrefix: [0x04, 0x02, 0x07])
    }

    /// Set volume (0-24 scale, where 0x18 = max).
    func setVolume(_ level: UInt8) async throws {
        let clamped = min(level, boseMaxVolume)
        let packet = BoseCommand.setVolume + [clamped]
        _ = try await sendCommand(packet, ackPrefix: [0x05, 0x05, 0x03])
    }

    /// Get the current volume from music status.
    /// The response is: 05 02 07 00 (ack, length=0) followed by sub-packets:
    ///   05 03 03 02 [play_status] ff
    ///   05 04 03 03 [status] [elapsed_hi] [elapsed_lo]
    ///   05 05 03 02 [xx] [volume]
    ///   05 06 07 00
    /// We read the full blob (~27 bytes) and scan for the volume sub-packet.
    func getVolume() async throws -> UInt8 {
        let response = try await rfcomm.sendAndReceive(BoseCommand.getMusicStatus, minResponseBytes: 20)

        guard response.count >= 4,
              BosePacket.verifyAck(response, expected: [0x05, 0x02, 0x07]) else {
            rfcomm.consumeBytes(response.count)
            throw HeadSwitcherError.invalidResponse
        }

        // Scan for volume sub-packet: 05 05 03 02 [xx] [vol]
        let count = response.count
        for i in 0..<(count - 5) {
            if response[i] == 0x05 && response[i+1] == 0x05 && response[i+2] == 0x03 {
                let vol = response[i+5]
                rfcomm.consumeBytes(count)
                return vol
            }
        }

        rfcomm.consumeBytes(count)
        throw HeadSwitcherError.invalidResponse
    }

    /// Get the address of the currently active audio source device.
    func getActiveDevice() async throws -> [UInt8] {
        let response = try await sendCommand(BoseCommand.getActiveDevice, ackPrefix: [0x05, 0x01, 0x03])
        let payloadLength = Int(response[3])
        guard payloadLength >= 3 + btAddrLength else {
            throw HeadSwitcherError.invalidResponse
        }
        let addrStart = 4 + 3  // skip header(4) + 3 prefix bytes (00 02 01)
        return Array(response[addrStart..<(addrStart + btAddrLength)])
    }

    func disconnect() {
        rfcomm.disconnect()
    }
}
