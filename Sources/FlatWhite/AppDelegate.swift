import AppKit
import ServiceManagement
import FlatWhiteCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let defaults = UserDefaults.standard
    private lazy var preferences = Preferences(defaults: defaults)
    private var session = Session()
    private let caffeinate = Caffeinate()
    private let powerMonitor = PowerMonitor()
    private let updates = Updates()
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var timer: Timer?
    private var userRequestedQuit = false
    private var observers: [NSObjectProtocol] = []

    private let stateItem = NSMenuItem(title: "Inactive", action: nil, keyEquivalent: "")
    private let toggleItem = NSMenuItem(title: "Activate", action: nil, keyEquivalent: "")
    private let durationItem = NSMenuItem(title: "Activate for duration", action: nil, keyEquivalent: "")
    private let displayItem = NSMenuItem(title: "Keep display awake", action: nil, keyEquivalent: "")
    private let batteryItem = NSMenuItem(title: "Deactivate when battery below", action: nil, keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Start at login", action: nil, keyEquivalent: "")
    private let launchItem = NSMenuItem(title: "Activate on launch", action: nil, keyEquivalent: "")
    private let lowPowerItem = NSMenuItem(title: "Deactivate on Low Power Mode", action: nil, keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let identifier = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
            NSApp.terminate(nil)
            return
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        buildMenu()
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Flat White")
            button.setAccessibilityHelp("Click to toggle. Right-click or Control-click for the menu. Press to open the menu with the keyboard.")
            button.setAccessibilityCustomActions([
                NSAccessibilityCustomAction(name: "Show menu", handler: { [weak self] in
                    self?.showMenu(); return true
                }),
                NSAccessibilityCustomAction(name: "Toggle activation", handler: { [weak self] in
                    self?.toggle(); return true
                })
            ])
        }
        caffeinate.onUnexpectedExit = { [weak self] in
            self?.session.deactivate(reason: "Sleep prevention stopped unexpectedly")
            self?.refresh()
        }
        powerMonitor.onChange = { [weak self] in self?.refresh() }
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() })
        updates.isActive = { [weak self] in self?.session.isActive == true }
        updates.start()
        if preferences.activateOnLaunch { activate(for: nil) }
        refresh()
    }

    private func buildMenu() {
        menu.autoenablesItems = false
        menu.delegate = self
        stateItem.isEnabled = false
        menu.addItem(stateItem)
        add(toggleItem, action: #selector(toggle))
        let durations = NSMenu()
        durations.autoenablesItems = false
        for (index, preset) in Session.durations.enumerated() {
            let item = NSMenuItem(title: preset.title, action: #selector(selectDuration(_:)), keyEquivalent: "")
            item.tag = index
            item.target = self
            durations.addItem(item)
        }
        durationItem.submenu = durations
        menu.addItem(durationItem)
        menu.addItem(.separator())
        add(displayItem, action: #selector(toggleDisplay))
        let battery = NSMenu()
        for value in Preferences.batteryThresholds {
            let item = NSMenuItem(title: value == 0 ? "Never" : "\(value)%", action: #selector(selectBattery(_:)), keyEquivalent: "")
            item.tag = value
            item.target = self
            battery.addItem(item)
        }
        batteryItem.submenu = battery
        menu.addItem(batteryItem)
        add(loginItem, action: #selector(toggleLogin))
        add(launchItem, action: #selector(toggleLaunch))
        add(lowPowerItem, action: #selector(toggleLowPower))
        menu.addItem(.separator())
        add(NSMenuItem(title: "Check for updates…", action: nil, keyEquivalent: ""), action: #selector(checkUpdates))
        add(NSMenuItem(title: "About Flat White…", action: nil, keyEquivalent: ""), action: #selector(about))
        add(NSMenuItem(title: "Quit Flat White", action: nil, keyEquivalent: "q"), action: #selector(quit))
    }

    private func add(_ item: NSMenuItem, action: Selector) {
        item.target = self
        item.action = action
        menu.addItem(item)
    }

    @objc private func statusClicked() {
        let event = NSApp.currentEvent
        if event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) != true {
            toggle()
        } else {
            showMenu()
        }
    }

    private func showMenu() {
        guard let button = statusItem?.button else { return }
        refresh()
        button.highlight(true)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY - 5), in: button)
        button.highlight(false)
    }

    func menuWillOpen(_ menu: NSMenu) { refresh() }

    @objc private func toggle() {
        refresh()
        if session.isActive {
            session.deactivate()
            caffeinate.stop()
            refresh()
        } else {
            activate(for: nil)
        }
    }

    @objc private func selectDuration(_ item: NSMenuItem) {
        activate(for: Session.durations[item.tag].seconds)
    }

    private func activate(for duration: TimeInterval?) {
        guard !updates.gate.isInstalling else {
            session.deactivate(reason: "Finishing update")
            refresh()
            return
        }
        guard session.activate(for: duration, now: SessionClock.now, power: powerMonitor.read(), preferences: preferences) else {
            caffeinate.stop()
            refresh()
            return
        }
        do {
            try caffeinate.start(keepDisplayAwake: preferences.keepDisplayAwake)
        } catch {
            caffeinate.stop()
            session.deactivate(reason: "Couldn’t start sleep prevention")
        }
        refresh()
    }

    private func refresh() {
        guard statusItem != nil else { return }
        let power = powerMonitor.read()
        let now = SessionClock.now
        session.reconcile(now: now, power: power, preferences: preferences)
        if session.isActive && !caffeinate.isRunning {
            session.deactivate(reason: "Sleep prevention stopped unexpectedly")
        }
        if !session.isActive { caffeinate.stop() }

        let currentBlock = power.blockingReason(for: preferences)
        let state: String
        if session.isActive, let remaining = session.remaining(at: now) {
            let deadline = Date().addingTimeInterval(remaining)
            let time = DateFormatter.localizedString(from: deadline, dateStyle: .none, timeStyle: .short)
            let minutes = max(1, Int(ceil(remaining / 60)))
            let left = remaining < 60 ? "less than 1m" : (minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m")
            state = "Active until \(time) · \(left) remaining"
        } else if session.isActive {
            state = "Active indefinitely"
        } else if let reason = currentBlock {
            state = "Inactive · \(reason)"
        } else if let reason = session.inactiveReason {
            state = "Inactive · \(reason)"
        } else {
            state = "Inactive"
        }

        stateItem.title = state
        toggleItem.title = session.isActive ? "Deactivate" : "Activate"
        let canActivate = currentBlock == nil && !updates.gate.isInstalling
        toggleItem.isEnabled = session.isActive || canActivate
        durationItem.isEnabled = canActivate
        for (index, item) in (durationItem.submenu?.items ?? []).enumerated() {
            item.isEnabled = canActivate
            item.state = session.isActive && session.selectedDuration == Session.durations[index].seconds ? .on : .off
        }
        displayItem.state = preferences.keepDisplayAwake ? .on : .off
        batteryItem.isHidden = !power.hasBattery
        for item in batteryItem.submenu?.items ?? [] {
            item.state = item.tag == preferences.batteryThreshold ? .on : .off
        }
        launchItem.state = preferences.activateOnLaunch ? .on : .off
        lowPowerItem.state = preferences.deactivateOnLowPowerMode ? .on : .off
        // Low Power Mode also exists on desktop Macs; only the battery cutoff is hidden.
        switch SMAppService.mainApp.status {
        case .enabled:
            loginItem.state = .on
            loginItem.toolTip = "Flat White will open at login."
        case .requiresApproval:
            loginItem.state = .mixed
            loginItem.toolTip = "Requires approval. Select to open Login Items in System Settings."
        default:
            loginItem.state = .off
            loginItem.toolTip = "Open Flat White at login."
        }
        if let button = statusItem.button {
            let symbol = session.isActive ? "cup.and.saucer.fill" : "cup.and.saucer"
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 17, weight: .regular))
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Flat White — \(state)"
            button.setAccessibilityValue(state)
        }
        let interval: TimeInterval = session.isActive ? 1 : 30
        if timer?.timeInterval != interval {
            timer?.invalidate()
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.refresh() }
            timer.tolerance = session.isActive ? 0.2 : 3
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        if !session.isActive { updates.gate.sessionEnded() }
    }

    private func savePreferences() {
        preferences.save(to: defaults)
        refresh()
    }

    @objc private func toggleDisplay() {
        preferences.keepDisplayAwake.toggle()
        savePreferences()
        if session.isActive {
            do { try caffeinate.start(keepDisplayAwake: preferences.keepDisplayAwake) }
            catch {
                caffeinate.stop()
                session.deactivate(reason: "Couldn’t change sleep prevention")
            }
        }
        refresh()
    }

    @objc private func selectBattery(_ item: NSMenuItem) {
        preferences.batteryThreshold = item.tag
        savePreferences()
    }

    @objc private func toggleLaunch() {
        preferences.activateOnLaunch.toggle()
        savePreferences()
    }

    @objc private func toggleLowPower() {
        preferences.deactivateOnLowPowerMode.toggle()
        savePreferences()
    }

    @objc private func toggleLogin() {
        do {
            switch SMAppService.mainApp.status {
            case .enabled: try SMAppService.mainApp.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Couldn’t change Start at login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
        refresh()
    }

    @objc private func checkUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        updates.check()
    }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Flat White"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        alert.informativeText = "Version \(version)\n\nA little coffee for your Mac.\n\nClick the cup to toggle. Right-click or Control-click for options."
        let checkbox = NSButton(checkboxWithTitle: "Check for updates automatically", target: self, action: #selector(toggleAutomaticUpdates(_:)))
        checkbox.state = updates.automaticallyChecks ? .on : .off
        checkbox.isEnabled = updates.isConfigured
        checkbox.toolTip = updates.isConfigured ? "Check in the background. Installing an update always requires your choice." : "Available once a published update feed is configured."
        checkbox.sizeToFit()
        alert.accessoryView = checkbox
        alert.runModal()
    }

    @objc private func toggleAutomaticUpdates(_ checkbox: NSButton) {
        updates.automaticallyChecks = checkbox.state == .on
    }

    @objc private func quit() {
        userRequestedQuit = true
        NSApp.terminate(nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !userRequestedQuit && session.isActive && updates.restartRequested {
            updates.restartRequested = false
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        caffeinate.stop()
    }
}
