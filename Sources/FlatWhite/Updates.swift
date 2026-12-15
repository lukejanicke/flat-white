import AppKit
import Sparkle
import FlatWhiteCore

final class Updates: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController?
    let gate = UpdateGate()
    var restartRequested = false
    var isActive: () -> Bool = { false }
    var isConfigured: Bool { controller != nil }
    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    func start() {
        // No fake feed and no network activity in an unconfigured local build.
        guard let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String,
              let url = URL(string: feed), url.scheme == "https", url.host != nil,
              let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
              Data(base64Encoded: key)?.count == 32 else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }

    func check() {
        guard let controller else {
            let alert = NSAlert()
            alert.messageText = "In-app updates aren’t configured in this build."
            alert.informativeText = "Download new versions from github.com/lukejanicke/flat-white/releases."
            alert.runModal()
            return
        }
        controller.checkForUpdates(nil)
    }

    func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                 untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        gate.postpone(isActive: isActive(), install: installHandler)
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        // Sparkle can bypass the postponement hook on a retry. The app delegate
        // also refuses updater-initiated termination during an active session.
        restartRequested = true
        if !isActive() { _ = gate.postpone(isActive: false, install: {}) }
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        restartRequested = false
        gate.reset()
    }
}
