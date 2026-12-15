import Foundation

/// Owns exactly one child. `-w` also releases assertions if this app is killed.
public final class Caffeinate {
    private var process: Process?
    public var onUnexpectedExit: (() -> Void)?
    public var isRunning: Bool { process?.isRunning == true }
    public var processIdentifier: Int32? { process?.processIdentifier }

    public init() {}

    public func start(keepDisplayAwake: Bool, executable: String = "/usr/bin/caffeinate") throws {
        let next = Process()
        next.executableURL = URL(fileURLWithPath: executable)
        next.arguments = ["-i"] + (keepDisplayAwake ? ["-d"] : []) + ["-w", String(ProcessInfo.processInfo.processIdentifier)]
        next.standardOutput = FileHandle.nullDevice
        next.standardError = FileHandle.nullDevice
        next.terminationHandler = { [weak self] exited in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.process === exited else { return }
                self.process = nil
                self.onUnexpectedExit?()
            }
        }
        // Start the replacement before releasing the previous assertion.
        try next.run()
        stop()
        process = next
    }

    public func stop() {
        let previous = process
        process = nil
        previous?.terminationHandler = nil
        if previous?.isRunning == true { previous?.terminate() }
    }

    deinit { stop() }
}
