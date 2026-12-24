import CoreGraphics
import Foundation
import IOKit.pwr_mgt

enum IdleMonitor {
    /// Seconds since the last keyboard, mouse or trackpad input anywhere on the system.
    static var idleSeconds: TimeInterval {
        // kCGAnyInputEventType, which Swift does not import.
        let anyInput = CGEventType(rawValue: ~0)!
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    /// True while any app keeps the display awake, as video players and calls do.
    static var displayIsKeptAwake: Bool {
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let levels = status?.takeRetainedValue() as? [String: Int] else { return false }
        return (levels[kIOPMAssertPreventUserIdleDisplaySleep as String] ?? 0) > 0
    }
}
