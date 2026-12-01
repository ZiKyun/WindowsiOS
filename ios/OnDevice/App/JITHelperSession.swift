// SPDX-License-Identifier: GPL-2.0-or-later
import ExtensionFoundation
import Foundation

extension AppExtensionPoint {
    @Definition
    static var windowsiOSJIT: AppExtensionPoint {
        Name("WindowsiOSJIT")
        UserInterface(false)
        Scope(restriction: .application)
    }
}

@MainActor
final class JITHelperSession {
    enum Result {
        case finished
        case failed(String)
    }

    private let process: AppExtensionProcess
    private let connection: NSXPCConnection
    private(set) var attached = false
    private(set) var result: Result?

    private static let helperBundleIdentifier = Bundle(
        url: Bundle.main.bundleURL.appendingPathComponent("Extensions/WindowsiOSJITHelper.appex")
    )?.bundleIdentifier

    static var isAvailable: Bool { helperBundleIdentifier != nil }

    init(pairingData: Data, update: @escaping @MainActor (String) -> Void) async throws {
        guard let helperID = Self.helperBundleIdentifier else {
            throw SetupError.message("The JIT helper is missing. Enable JIT using StikDebug.")
        }
        let monitor = try await AppExtensionPoint.Monitor(appExtensionPoint: .windowsiOSJIT)
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(5)
        while !monitor.identities.contains(where: { $0.bundleIdentifier == helperID }), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        guard let helper = monitor.identities.first(where: { $0.bundleIdentifier == helperID }) else {
            throw SetupError.message("iOS could not find the JIT helper. Install the app and extensions with their original bundle identifiers.")
        }
        let process = try await AppExtensionProcess(configuration: .init(appExtensionIdentity: helper))
        let connection: NSXPCConnection
        do {
            connection = try process.makeXPCConnection()
        } catch {
            process.invalidate()
            throw error
        }
        self.process = process
        self.connection = connection

        connection.exportedInterface = NSXPCInterface(with: WindowsiOSJITClient.self)
        connection.exportedObject = Callbacks(
            update: update,
            attached: { [weak self] in self?.attached = true }
        )
        connection.remoteObjectInterface = NSXPCInterface(with: WindowsiOSJITService.self)
        connection.invalidationHandler = { [weak self] in
            Task { @MainActor in
                guard let self, self.result == nil else { return }
                self.result = .failed("The JIT helper disconnected. Try again.")
            }
        }
        connection.activate()

        guard let proxy = connection.remoteObjectProxyWithErrorHandler({ [weak self] error in
            Task { @MainActor in self?.result = .failed(error.localizedDescription) }
        }) as? WindowsiOSJITService else {
            close()
            throw SetupError.message("The JIT helper is unavailable. Try again.")
        }
        proxy.enableJIT(pairingData: pairingData) { [weak self] error in
            Task { @MainActor in
                self?.result = error.map(Result.failed) ?? .finished
            }
        }
    }

    func close() {
        connection.invalidate()
        process.invalidate()
    }

    private final class Callbacks: NSObject, WindowsiOSJITClient {
        private let update: @MainActor (String) -> Void
        private let attached: @MainActor () -> Void

        init(update: @escaping @MainActor (String) -> Void, attached: @escaping @MainActor () -> Void) {
            self.update = update
            self.attached = attached
        }

        func updateJITStatus(_ status: String) {
            Task { @MainActor in update(status) }
        }

        func debuggerDidAttach() {
            Task { @MainActor in attached() }
        }
    }
}

enum SetupError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let description): return description
        }
    }
}
