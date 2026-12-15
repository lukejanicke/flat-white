import Foundation
import Darwin

public struct Preferences {
    public static let batteryThresholds = [0, 10, 20, 30, 40, 50]
    public var keepDisplayAwake: Bool
    public var batteryThreshold: Int
    public var activateOnLaunch: Bool
    public var deactivateOnLowPowerMode: Bool

    public init(defaults: UserDefaults) {
        keepDisplayAwake = defaults.bool(forKey: "keepDisplayAwake")
        let saved = defaults.object(forKey: "batteryThreshold") as? Int ?? 20
        batteryThreshold = Self.batteryThresholds.contains(saved) ? saved : 20
        activateOnLaunch = defaults.bool(forKey: "activateOnLaunch")
        deactivateOnLowPowerMode = defaults.object(forKey: "deactivateOnLowPowerMode") as? Bool ?? true
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(keepDisplayAwake, forKey: "keepDisplayAwake")
        defaults.set(batteryThreshold, forKey: "batteryThreshold")
        defaults.set(activateOnLaunch, forKey: "activateOnLaunch")
        defaults.set(deactivateOnLowPowerMode, forKey: "deactivateOnLowPowerMode")
    }
}

public struct PowerState {
    public var hasBattery: Bool
    public var onBattery: Bool
    public var batteryPercent: Int?
    public var lowPowerMode: Bool

    public init(hasBattery: Bool, onBattery: Bool, batteryPercent: Int?, lowPowerMode: Bool) {
        self.hasBattery = hasBattery
        self.onBattery = onBattery
        self.batteryPercent = batteryPercent
        self.lowPowerMode = lowPowerMode
    }

    public func blockingReason(for preferences: Preferences) -> String? {
        if preferences.deactivateOnLowPowerMode && lowPowerMode {
            return "Low Power Mode is on"
        }
        if hasBattery, onBattery, preferences.batteryThreshold > 0,
           let percent = batteryPercent, percent < preferences.batteryThreshold {
            return "Battery below \(preferences.batteryThreshold)%"
        }
        return nil
    }
}

/// Continuous time includes sleep and is unaffected by wall-clock corrections.
public enum SessionClock {
    private static let scale: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom) / 1_000_000_000
    }()
    public static var now: TimeInterval { Double(mach_continuous_time()) * scale }
}

public struct Session {
    public static let durations: [(title: String, seconds: TimeInterval?)] = [
        ("15 minutes", 900), ("30 minutes", 1800), ("1 hour", 3600),
        ("2 hours", 7200), ("4 hours", 14400), ("8 hours", 28800), ("Indefinitely", nil)
    ]
    public private(set) var isActive = false
    public private(set) var deadline: TimeInterval?
    public private(set) var selectedDuration: TimeInterval?
    public private(set) var inactiveReason: String?

    public init() {}

    @discardableResult
    public mutating func activate(for seconds: TimeInterval?, now: TimeInterval,
                                  power: PowerState, preferences: Preferences) -> Bool {
        if let reason = power.blockingReason(for: preferences) {
            deactivate(reason: "Last activation blocked: \(reason)")
            return false
        }
        isActive = true
        selectedDuration = seconds
        deadline = seconds.map { now + $0 }
        inactiveReason = nil
        return true
    }

    public mutating func deactivate(reason: String? = nil) {
        isActive = false
        deadline = nil
        selectedDuration = nil
        inactiveReason = reason
    }

    public mutating func reconcile(now: TimeInterval, power: PowerState, preferences: Preferences) {
        // Ending a session is one-way: improving power conditions never resumes it.
        guard isActive else { return }
        if let reason = power.blockingReason(for: preferences) {
            deactivate(reason: "Session ended: \(reason)")
        } else if let deadline, now >= deadline {
            deactivate(reason: "Timer finished")
        }
    }

    public func remaining(at now: TimeInterval) -> TimeInterval? {
        deadline.map { max(0, $0 - now) }
    }
}

/// Holds an explicitly requested update installation until the session ends.
public final class UpdateGate {
    public private(set) var isInstalling = false
    private var pending: (() -> Void)?
    public init() {}

    public func postpone(isActive: Bool, install: @escaping () -> Void) -> Bool {
        guard isActive else {
            isInstalling = true
            return false
        }
        pending = install
        return true
    }

    public func sessionEnded() {
        guard let install = pending else { return }
        pending = nil
        isInstalling = true
        install()
    }

    public func reset() {
        pending = nil
        isInstalling = false
    }
}
