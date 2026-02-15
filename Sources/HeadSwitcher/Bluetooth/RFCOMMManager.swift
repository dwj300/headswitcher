import Foundation
import IOBluetooth
import os

private let logger = Logger(subsystem: "com.headswitcher.app", category: "RFCOMM")

/// Manages the RFCOMM connection to the Bose headphones.
///
/// IOBluetooth delivers data via delegate callbacks on the main run loop.
/// This class bridges that to Swift async/await using a buffer + continuation pattern.
///
/// IMPORTANT: `openRFCOMMChannelSync` blocks the calling thread, so it must be
/// called from a background thread. Once open, `writeSync` is fast (just hands
/// data to the hardware) and delegate callbacks arrive on the main run loop.
class RFCOMMManager: NSObject, @unchecked Sendable {
    private var device: IOBluetoothDevice?
    private var rfcommChannel: IOBluetoothRFCOMMChannel?

    private var receiveBuffer = Data()
    private var pendingContinuation: CheckedContinuation<Data, any Error>?
    private var expectedMinBytes: Int = 0

    private(set) var isConnected = false
    var onDisconnect: (() -> Void)?

    /// Open RFCOMM channel 8 to the given Bluetooth address (e.g. "xx-xx-xx-xx-xx-xx").
    /// Must NOT be called from the main thread.
    func connect(toAddress addressString: String) throws {
        assert(!Thread.isMainThread, "connect() must not be called on main thread")

        guard let btDevice = IOBluetoothDevice(addressString: addressString) else {
            throw HeadSwitcherError.deviceNotFound
        }
        self.device = btDevice

        logger.info("Opening channel 8 to \(addressString)")
        var channel: IOBluetoothRFCOMMChannel?
        let result = btDevice.openRFCOMMChannelSync(
            &channel,
            withChannelID: BluetoothRFCOMMChannelID(boseRFCOMMChannelID),
            delegate: self
        )

        guard result == kIOReturnSuccess, let channel else {
            logger.error("Open failed with code: \(result)")
            throw HeadSwitcherError.rfcommOpenFailed(result)
        }

        logger.info("Channel open, MTU: \(channel.getMTU())")
        self.rfcommChannel = channel
        self.isConnected = true
    }

    /// Write bytes and wait for at least `minResponseBytes` in response.
    func sendAndReceive(_ bytes: [UInt8], minResponseBytes: Int) async throws -> Data {
        guard let channel = rfcommChannel else {
            throw HeadSwitcherError.notConnected
        }

        // Clear the buffer for a fresh command/response cycle
        receiveBuffer.removeAll()
        expectedMinBytes = minResponseBytes

        // Write data
        var mutableBytes = bytes
        let writeResult = channel.writeSync(&mutableBytes, length: UInt16(bytes.count))
        guard writeResult == kIOReturnSuccess else {
            logger.error("Write failed: \(writeResult)")
            throw HeadSwitcherError.writeFailed(writeResult)
        }

        // Wait for response bytes from the delegate
        return try await withCheckedThrowingContinuation { continuation in
            self.pendingContinuation = continuation

            // Check if data already arrived (unlikely but possible)
            if receiveBuffer.count >= minResponseBytes {
                self.pendingContinuation = nil
                continuation.resume(returning: receiveBuffer)
            }
        }
    }

    /// Read more bytes from the buffer after a previous sendAndReceive.
    /// Used when a protocol response has a variable-length tail we need to read after
    /// parsing the header.
    func readMore(minBytes: Int) async throws -> Data {
        guard rfcommChannel != nil else {
            throw HeadSwitcherError.notConnected
        }

        // Data may already be in the buffer from a previous delegate callback
        if receiveBuffer.count >= minBytes {
            return receiveBuffer
        }

        expectedMinBytes = minBytes
        return try await withCheckedThrowingContinuation { continuation in
            self.pendingContinuation = continuation

            if receiveBuffer.count >= minBytes {
                self.pendingContinuation = nil
                continuation.resume(returning: receiveBuffer)
            }
        }
    }

    /// Consume `count` bytes from the front of the receive buffer.
    /// Uses Data() wrapper to rebase indices to 0 — Data.removeFirst keeps
    /// the original startIndex, which causes subscript crashes later.
    func consumeBytes(_ count: Int) {
        if count <= receiveBuffer.count {
            receiveBuffer = Data(receiveBuffer.dropFirst(count))
        } else {
            receiveBuffer.removeAll()
        }
    }

    func disconnect() {
        _ = rfcommChannel?.close()
        rfcommChannel = nil
        device?.closeConnection()
        device = nil
        isConnected = false
    }
}

// MARK: - IOBluetoothRFCOMMChannelDelegate

extension RFCOMMManager: IOBluetoothRFCOMMChannelDelegate {
    func rfcommChannelData(
        _ rfcommChannel: IOBluetoothRFCOMMChannel!,
        data dataPointer: UnsafeMutableRawPointer!,
        length dataLength: Int
    ) {
        let data = Data(bytes: dataPointer, count: dataLength)
        receiveBuffer.append(data)

        if let continuation = pendingContinuation,
           receiveBuffer.count >= expectedMinBytes {
            self.pendingContinuation = nil
            continuation.resume(returning: receiveBuffer)
        }
    }

    func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        logger.info("Channel closed")
        self.rfcommChannel = nil
        self.isConnected = false

        if let continuation = pendingContinuation {
            self.pendingContinuation = nil
            continuation.resume(throwing: HeadSwitcherError.connectionLost)
        }

        onDisconnect?()
    }
}
