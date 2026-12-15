import Foundation
import Darwin
import IOKit.pwr_mgt
import FlatWhiteCore

// A separate parent lets the main check kill it without touching the actual app.
if CommandLine.arguments.contains("--crash-parent") {
    let child = Caffeinate()
    try child.start(keepDisplayAwake: false)
    print(child.processIdentifier!)
    fflush(stdout)
    RunLoop.main.run()
    exit(0)
}

struct Failure: Error, CustomStringConvertible {
    var description: String
    init(_ description: String) { self.description = description }
}
func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw Failure(message) }
}
func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 3) -> Bool {
    let until = Date().addingTimeInterval(timeout)
    while Date() < until {
        if condition() { return true }
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
    return condition()
}
func assertionTypes(_ pid: Int32) -> Set<String> {
    var value: Unmanaged<CFDictionary>?
    guard IOPMCopyAssertionsByProcess(&value) == kIOReturnSuccess,
          let dictionary = value?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }
    return Set((dictionary[NSNumber(value: pid)] ?? []).compactMap { $0[kIOPMAssertionTypeKey] as? String })
}
let suite = "local.flatwhite.checks.\(UUID().uuidString)"
let defaults = UserDefaults(suiteName: suite)!
let healthy = PowerState(hasBattery: true, onBattery: true, batteryPercent: 80, lowPowerMode: false)
var passed = 0
var failed = 0
func check(_ name: String, _ body: () throws -> Void) {
    do { try body(); passed += 1; print("PASS \(name)") }
    catch { failed += 1; print("FAIL \(name): \(error)") }
}

check("defaults and preference persistence") {
    var prefs = Preferences(defaults: defaults)
    try expect(!prefs.keepDisplayAwake && !prefs.activateOnLaunch, "activation defaults must be off")
    try expect(prefs.batteryThreshold == 20 && prefs.deactivateOnLowPowerMode, "power defaults")
    prefs.keepDisplayAwake = true
    prefs.batteryThreshold = 40
    prefs.activateOnLaunch = true
    prefs.deactivateOnLowPowerMode = false
    prefs.save(to: defaults)
    let saved = Preferences(defaults: defaults)
    try expect(saved.keepDisplayAwake && saved.activateOnLaunch && saved.batteryThreshold == 40 && !saved.deactivateOnLowPowerMode, "round trip")
    defaults.set(99, forKey: "batteryThreshold")
    try expect(Preferences(defaults: defaults).batteryThreshold == 20, "invalid stored threshold")
    defaults.removePersistentDomain(forName: suite)
}

check("every battery boundary, AC power, Never and batteryless Macs") {
    var prefs = Preferences(defaults: defaults)
    for threshold in Preferences.batteryThresholds where threshold > 0 {
        prefs.batteryThreshold = threshold
        var power = healthy
        power.batteryPercent = threshold
        try expect(power.blockingReason(for: prefs) == nil, "exactly at threshold must be allowed")
        power.batteryPercent = threshold - 1
        try expect(power.blockingReason(for: prefs) != nil, "below threshold must block")
        power.onBattery = false
        try expect(power.blockingReason(for: prefs) == nil, "AC must bypass battery cutoff")
        power.onBattery = true
        power.hasBattery = false
        try expect(power.blockingReason(for: prefs) == nil, "no battery must bypass cutoff")
    }
    prefs.batteryThreshold = 0
    var power = healthy
    power.batteryPercent = 1
    try expect(power.blockingReason(for: prefs) == nil, "Never must bypass cutoff")
    power.batteryPercent = nil
    try expect(power.blockingReason(for: prefs) == nil, "unknown battery capacity")
}

check("Low Power Mode blocks on AC as well as battery and can be disabled") {
    var prefs = Preferences(defaults: defaults)
    var power = healthy
    power.lowPowerMode = true
    for onBattery in [false, true] {
        power.onBattery = onBattery
        try expect(power.blockingReason(for: prefs) != nil, "Low Power Mode must block")
    }
    prefs.deactivateOnLowPowerMode = false
    try expect(power.blockingReason(for: prefs) == nil, "disabled rule")
}

check("all duration presets and replacement from now") {
    let prefs = Preferences(defaults: defaults)
    var session = Session()
    for preset in Session.durations {
        session.activate(for: preset.seconds, now: 100, power: healthy, preferences: prefs)
        try expect(session.isActive, "activation")
        try expect(session.deadline == preset.seconds.map { $0 + 100 }, "deadline")
        session.activate(for: preset.seconds, now: 200, power: healthy, preferences: prefs)
        try expect(session.deadline == preset.seconds.map { $0 + 200 }, "replacement must start now")
    }
}

check("timer expires at its deadline, including a simulated sleep gap") {
    let prefs = Preferences(defaults: defaults)
    var session = Session()
    session.activate(for: 900, now: 10, power: healthy, preferences: prefs)
    session.reconcile(now: 909, power: healthy, preferences: prefs)
    try expect(session.isActive && session.remaining(at: 909) == 1, "before deadline")
    session.reconcile(now: 910, power: healthy, preferences: prefs)
    try expect(!session.isActive && session.inactiveReason == "Timer finished", "deadline")
    session.activate(for: 900, now: 1000, power: healthy, preferences: prefs)
    session.reconcile(now: 10000, power: healthy, preferences: prefs)
    try expect(!session.isActive, "elapsed sleep must count")
}

check("next ordinary activation is indefinite") {
    let prefs = Preferences(defaults: defaults)
    var session = Session()
    session.activate(for: 900, now: 0, power: healthy, preferences: prefs)
    session.deactivate()
    session.activate(for: nil, now: 1, power: healthy, preferences: prefs)
    session.reconcile(now: 9999999, power: healthy, preferences: prefs)
    try expect(session.isActive && session.deadline == nil, "no remembered duration")
}

check("power rules end a session, block activation and never resume it") {
    let prefs = Preferences(defaults: defaults)
    for lowPower in [false, true] {
        var power = healthy
        power.lowPowerMode = lowPower
        power.batteryPercent = lowPower ? 80 : 19
        var session = Session()
        session.activate(for: nil, now: 0, power: healthy, preferences: prefs)
        session.reconcile(now: 10, power: power, preferences: prefs)
        try expect(!session.isActive && session.inactiveReason != nil, "rule must end session")
        session.reconcile(now: 11, power: healthy, preferences: prefs)
        try expect(!session.isActive, "must not resume")
        try expect(!session.activate(for: 900, now: 12, power: power, preferences: prefs), "must block new session")
    }
}

check("changing a power preference applies immediately") {
    var prefs = Preferences(defaults: defaults)
    var power = healthy
    power.batteryPercent = 35
    var session = Session()
    session.activate(for: nil, now: 0, power: power, preferences: prefs)
    prefs.batteryThreshold = 40
    session.reconcile(now: 1, power: power, preferences: prefs)
    try expect(!session.isActive, "new threshold ends existing session")
}

check("update installation waits for inactivity and runs once") {
    let gate = UpdateGate()
    var installed = 0
    try expect(gate.postpone(isActive: true) { installed += 1 }, "active must postpone")
    try expect(installed == 0 && !gate.isInstalling, "must not install while active")
    gate.sessionEnded()
    gate.sessionEnded()
    try expect(installed == 1 && gate.isInstalling, "exactly one deferred installation")
    gate.reset()
    try expect(!gate.postpone(isActive: false) { installed += 1 } && gate.isInstalling, "inactive can proceed")
}

check("caffeinate launch failure creates no active child") {
    let child = Caffeinate()
    do {
        try child.start(keepDisplayAwake: false, executable: "/flatwhite-nonexistent-caffeinate")
        throw Failure("missing executable should throw")
    } catch is Failure { throw Failure("missing executable should throw") }
    catch { try expect(!child.isRunning, "failed launch cannot be active") }
}

check("real assertion flags, replacing and stopping only owned children") {
    let child = Caffeinate()
    let unrelated = Caffeinate()
    defer { child.stop(); unrelated.stop() }
    try unrelated.start(keepDisplayAwake: false)
    try child.start(keepDisplayAwake: false)
    let first = child.processIdentifier!
    try expect(waitUntil { assertionTypes(first).contains("PreventUserIdleSystemSleep") }, "system idle assertion")
    try expect(!assertionTypes(first).contains("PreventUserIdleDisplaySleep"), "display should sleep by default")
    try child.start(keepDisplayAwake: true)
    let second = child.processIdentifier!
    try expect(waitUntil { assertionTypes(second).isSuperset(of: ["PreventUserIdleSystemSleep", "PreventUserIdleDisplaySleep"]) }, "display option")
    try expect(waitUntil { assertionTypes(first).isEmpty && kill(first, 0) != 0 }, "replaced process must exit")
    child.stop()
    try expect(waitUntil { assertionTypes(second).isEmpty && kill(second, 0) != 0 }, "stop releases process and assertions")
    try expect(unrelated.isRunning, "another child must be untouched")
}

check("unexpected child exit is reported") {
    let child = Caffeinate()
    defer { child.stop() }
    var notified = false
    child.onUnexpectedExit = { notified = true }
    try child.start(keepDisplayAwake: false)
    kill(child.processIdentifier!, SIGKILL)
    try expect(waitUntil { notified && !child.isRunning }, "unexpected exit must reach the UI owner")
}

check("app-parent crash releases caffeinate and its assertion") {
    let parent = Process()
    parent.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
    parent.arguments = ["--crash-parent"]
    let pipe = Pipe()
    parent.standardOutput = pipe
    try parent.run()
    defer { if parent.isRunning { parent.terminate() } }
    let data = pipe.fileHandleForReading.availableData
    guard let text = String(data: data, encoding: .utf8),
          let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)) else { throw Failure("missing child PID") }
    try expect(waitUntil { !assertionTypes(pid).isEmpty }, "crash fixture must assert first")
    kill(parent.processIdentifier, SIGKILL)
    parent.waitUntilExit()
    try expect(waitUntil { assertionTypes(pid).isEmpty && kill(pid, 0) != 0 }, "-w must clean up after parent SIGKILL")
}

defaults.removePersistentDomain(forName: suite)
print("\n\(passed) checks passed; \(failed) failed.")
exit(failed == 0 ? 0 : 1)
