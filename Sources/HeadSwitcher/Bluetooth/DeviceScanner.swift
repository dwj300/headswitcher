import IOBluetooth

enum DeviceScanner {
    /// Find Bose NC 700 headphones among already-paired Bluetooth devices.
    /// Matches names like "NC700", "Bose NC 700", "NC 700", etc.
    static func findBoseNC700() -> IOBluetoothDevice? {
        guard let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return nil
        }

        return paired.first { device in
            guard let name = device.name else { return false }
            let lower = name.lowercased()
            // Match "NC700", "NC 700", "Bose NC 700", etc.
            return lower.contains("nc") && lower.contains("700")
        }
    }
}
