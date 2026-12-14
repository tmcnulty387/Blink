import CoreGraphics
import Foundation

/// Serialized IOHID gesture record required for Dock swipes on macOS 27.
/// The format was documented by https://github.com/joshuarli/iss.
enum DockSwipeHIDPayload {
    private static let serializedField: UInt16 = 4205

    static func attach(
        to event: CGEvent, phase: UInt8, positionX: Double, progress: Double,
        velocityX: Double
    ) -> CGEvent? {
        guard let data = event.data else { return nil }
        var serialized = data as Data
        guard serialized.starts(with: [0, 0, 0, 2]) else { return nil }

        let payload = encode(
            timestamp: event.timestamp == 0 ? mach_absolute_time() : event.timestamp,
            phase: phase, positionX: positionX, progress: progress, velocityX: velocityX
        )
        Swift.withUnsafeBytes(of: UInt16(payload.count).bigEndian) {
            serialized.append(contentsOf: $0)
        }
        Swift.withUnsafeBytes(of: serializedField.bigEndian) {
            serialized.append(contentsOf: $0)
        }
        serialized.append(payload)
        return CGEvent(withDataAllocator: nil, data: serialized as CFData)
    }

    private static func encode(
        timestamp: UInt64, phase: UInt8, positionX: Double, progress: Double,
        velocityX: Double
    ) -> Data {
        var payload = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            Swift.withUnsafeBytes(of: value.littleEndian) { payload.append(contentsOf: $0) }
        }

        let hasVelocity = velocityX != 0
        // Queue header
        append(timestamp)
        append(UInt64(0)) // Sender ID
        append(UInt32(0)) // Queue options
        append(UInt32(0)) // Attribute length
        append(UInt32(hasVelocity ? 2 : 1)) // Record count

        // Fluid-touch gesture record
        append(UInt32(40)) // Record size
        append(UInt32(23)) // Fluid touch event type
        append(UInt32(phase) << 24)
        append(UInt32(0)) // Depth and reserved bytes
        append(fixed1616(positionX))
        append(Int32(0)) // Y position
        append(Int32(0)) // Z position
        append(UInt32(0)) // Swipe mask
        append(UInt16(1)) // Horizontal motion
        append(UInt16(3)) // Dock primary gesture
        append(fixed1616(progress))

        if hasVelocity {
            append(UInt32(28)) // Record size
            append(UInt32(9)) // Velocity event type
            append(UInt32(0)) // Record options
            append(UInt32(1)) // Child depth and reserved bytes
            append(fixed1616(velocityX))
            append(Int32(0)) // Y velocity
            append(Int32(0)) // Z velocity
        }
        return payload
    }

    private static func fixed1616(_ value: Double) -> Int32 {
        let encoded = Int32(value * 65_536)
        if encoded == 0 && value != 0 {
            return value > 0 ? 1 : -1
        }
        return encoded
    }
}
