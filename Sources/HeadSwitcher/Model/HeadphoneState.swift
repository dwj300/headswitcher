import SwiftUI
import IOBluetooth
import os

private let logger = Logger(subsystem: "com.headswitcher.app", category: "State")

@MainActor
@Observable
class HeadphoneState {
    var isConnected = false
    var batteryLevel: UInt8 = 0
    var firmwareVersion: String = ""
    var deviceName: String = "Bose NC 700"
    var pairedDevices: [PairedDevice] = []
    var activeDeviceAddress: String?
    var volume: Double = 0  // 0.0-1.0 for the slider
    var errorMessage: String?
    var isLoading = false
    var isSwitching = false

    private var connection = BoseConnection()
    private var pollTimer: Timer?
    private var volumePollTimer: Timer?
    private var isSettingVolume = false

    func connectToHeadphones() async {
        isLoading = true
        errorMessage = nil

        guard let device = DeviceScanner.findBoseNC700() else {
            errorMessage = "No Bose NC 700 found in paired devices"
            isLoading = false
            return
        }

        guard let address = device.addressString else {
            errorMessage = "Could not get device address"
            isLoading = false
            return
        }

        deviceName = device.name ?? "Bose NC 700"

        do {
            connection.onDisconnect = { [weak self] in
                Task { @MainActor [weak self] in
                    self?.handleDisconnect()
                }
            }

            try await connection.connect(toAddress: address)
            isConnected = true
            await refreshAll()
            startPolling()
        } catch {
            errorMessage = "Connection failed: \(error.localizedDescription)"
        }

        isLoading = false
    }

    func refreshAll() async {
        do {
            batteryLevel = try await connection.getBatteryLevel()
        } catch {
            logger.error("Battery query failed: \(error)")
        }

        do {
            firmwareVersion = try await connection.getFirmwareVersion()
        } catch {
            logger.error("Firmware query failed: \(error)")
        }

        do {
            let activeAddr = try await connection.getActiveDevice()
            activeDeviceAddress = BosePacket.formatAddress(activeAddr)
        } catch {
            logger.error("Active device query failed: \(error)")
        }

        if !isSettingVolume {
            do {
                let vol = try await connection.getVolume()
                volume = Double(vol) / Double(boseMaxVolume)
            } catch {
                logger.error("Volume query failed: \(error)")
            }
        }

        await refreshPairedDevices()
    }

    func refreshPairedDevices() async {
        do {
            let (addresses, _) = try await connection.getPairedDevices()
            var devices: [PairedDevice] = []
            for addr in addresses {
                if let device = try? await connection.getDeviceInfo(address: addr) {
                    devices.append(device)
                }
            }
            pairedDevices = devices
        } catch {
            errorMessage = "Failed to get paired devices: \(error.localizedDescription)"
        }
    }

    func switchToDevice(_ device: PairedDevice) async {
        guard !isSwitching else { return }
        isSwitching = true

        do {
            try await connection.connectDevice(address: device.address)
            activeDeviceAddress = device.addressString
            try? await Task.sleep(for: .seconds(1))
            await refreshPairedDevices()
        } catch {
            errorMessage = "Switch failed: \(error.localizedDescription)"
        }

        isSwitching = false
    }

    func setVolume(_ newVolume: Double) async {
        isSettingVolume = true
        let boseLevel = UInt8(newVolume * Double(boseMaxVolume))
        do {
            try await connection.setVolume(boseLevel)
            volume = newVolume
        } catch {
            logger.error("Set volume failed: \(error)")
        }
        isSettingVolume = false
    }

    func disconnectFromHeadphones() {
        pollTimer?.invalidate()
        pollTimer = nil
        volumePollTimer?.invalidate()
        volumePollTimer = nil
        connection.disconnect()
        isConnected = false
        pairedDevices = []
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isConnected, !self.isSwitching else { return }
                await self.refreshAll()
            }
        }

        volumePollTimer?.invalidate()
        volumePollTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isConnected, !self.isSwitching, !self.isSettingVolume else { return }
                do {
                    let vol = try await self.connection.getVolume()
                    self.volume = Double(vol) / Double(boseMaxVolume)
                } catch {
                    // Volume poll failures are expected occasionally
                }
            }
        }
    }

    private func handleDisconnect() {
        isConnected = false
        pairedDevices = []
        pollTimer?.invalidate()
        pollTimer = nil
        volumePollTimer?.invalidate()
        volumePollTimer = nil
        errorMessage = "Connection lost"
    }
}
