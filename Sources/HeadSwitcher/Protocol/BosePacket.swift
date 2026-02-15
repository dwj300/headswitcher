import Foundation

enum BosePacket {
    /// Verify response starts with expected ack bytes
    static func verifyAck(_ response: Data, expected: [UInt8]) -> Bool {
        guard response.count >= expected.count else { return false }
        return response.prefix(expected.count).elementsEqual(expected)
    }

    /// Format 6-byte address as "XX-XX-XX-XX-XX-XX" (IOBluetooth uses dashes)
    static func formatAddress(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined(separator: "-")
    }

    /// Parse "XX-XX-XX-XX-XX-XX" or "XX:XX:XX:XX:XX:XX" address string to 6 bytes
    static func parseAddressString(_ string: String) -> [UInt8] {
        let cleaned = string.replacingOccurrences(of: ":", with: "-")
        return cleaned.split(separator: "-").compactMap { UInt8($0, radix: 16) }
    }
}
