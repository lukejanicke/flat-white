import Foundation
import IOKit.ps
import FlatWhiteCore

final class PowerMonitor {
    private var source: CFRunLoopSource?
    var onChange: (() -> Void)?

    init() {
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue().onChange?()
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    func read() -> PowerState {
        var state = PowerState(hasBattery: false, onBattery: false, batteryPercent: nil,
                               lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled)
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return state }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            state.hasBattery = true
            state.onBattery = description[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
            if let current = description[kIOPSCurrentCapacityKey] as? Int,
               let maximum = description[kIOPSMaxCapacityKey] as? Int, maximum > 0 {
                state.batteryPercent = max(0, min(100, current * 100 / maximum))
            }
            break
        }
        return state
    }

    deinit {
        if let source { CFRunLoopSourceInvalidate(source) }
    }
}
