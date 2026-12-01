// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import UIKit

extension VMViewModel {
    private static var pairingFile: URL {
        URL.applicationSupportDirectory.appendingPathComponent("StikJIT/pairingFile.plist")
    }

    var hasLocalPairingFile: Bool {
        FileManager.default.fileExists(atPath: Self.pairingFile.path)
    }

    var needsLocalMachine: Bool {
        !WinIOSBridge.shared.hasProvisionedMachine() && !isImportingLocalMachine
    }

    var defaultLocalMachineURL: URL? {
        let setting = Bundle.main.object(forInfoDictionaryKey: "WindowsMachineManifestURL") as? String
        return setting.flatMap { LocalMachineDownload.webURL($0) }
    }

    private nonisolated static var machineRoot: URL {
        URL.documentsDirectory.appendingPathComponent("Machines", isDirectory: true)
    }

    private static var downloadStage: URL {
        URL.applicationSupportDirectory.appendingPathComponent("WindowsMachineDownload", isDirectory: true)
    }

    func importLocalPairingFile(_ source: URL) {
        LocalDevicePairing.shared.clearStatus()
        let accessed = source.startAccessingSecurityScopedResource()
        defer { if accessed { source.stopAccessingSecurityScopedResource() } }

        do {
            let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0, size <= 1_048_576 else {
                throw SetupError.message("Choose this device’s pairing record.")
            }
            let data = try Data(contentsOf: source)
            _ = try PropertyListSerialization.propertyList(from: data, format: nil)
            try storeLocalPairing(data)
            startLocalJIT()
        } catch {
            localSetupStatus = "Could not import pairing file. " + error.localizedDescription
        }
    }

    func pairThisDevice() {
        localSetupStatus = ""
        LocalDevicePairing.shared.start { data in
            try self.storeLocalPairing(data)
            self.didTryLocalJIT = false
            self.localSetupStatus = "Paired. Return to Windows iOS to enable JIT."
            Task {
                if UIApplication.shared.applicationState == .active {
                    self.startLocalJIT()
                }
            }
        }
    }

    private func storeLocalPairing(_ data: Data) throws {
        let destination = Self.pairingFile
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: destination, options: [.atomic, .completeFileProtection])
    }

    func startLocalJIT() {
        let bridge = WinIOSBridge.shared
        guard !bridge.isJITLive, localJITTask == nil, !LocalDevicePairing.shared.isRunning else { return }
        guard JITHelperSession.isAvailable else {
            localSetupStatus = ""
            requestStikDebugJIT { opened in
                if !opened {
                    self.localSetupStatus = "Install and set up StikDebug, then try again."
                }
            }
            return
        }
        LocalDevicePairing.shared.clearStatus()
        guard hasLocalPairingFile else {
            if #available(iOS 27.0, *), !bridge.isDebuggerAttached {
                pairThisDevice()
            } else {
                localSetupStatus = "Import this device’s pairing record to enable JIT."
            }
            return
        }
        didTryLocalJIT = true
        localSetupStatus = "Starting JIT…"
        localJITTask = Task {
            defer {
                localJITTask = nil
                syncFromBridge()
                bootProvisionedMachineIfReady()
            }
            do {
                #if WINDOWSIOS_EMBEDDED_VPN
                localSetupStatus = "Connecting the local VPN…"
                try await LocalTunnel.connect()
                #endif

                localSetupStatus = "Starting the JIT helper…"
                let pairingData = try Data(contentsOf: Self.pairingFile)
                let session = try await JITHelperSession(pairingData: pairingData) { status in
                    self.localSetupStatus = status
                }
                defer { session.close() }

                let clock = ContinuousClock()
                let deadline = clock.now + .seconds(480)
                var finishDeadline: ContinuousClock.Instant?
                while clock.now < deadline {
                    if session.attached && bridge.isDebuggerAttached && !bridge.isJITLive {
                        localSetupStatus = "Preparing JIT memory…"
                        guard bridge.tryAcquireJIT(true) else {
                            throw SetupError.message(bridge.jitStatusText)
                        }
                        finishDeadline = clock.now + .seconds(2)
                    }

                    if let result = session.result {
                        if bridge.isJITLive { break }
                        switch result {
                        case .failed(let message):
                            throw SetupError.message(message)
                        case .finished:
                            throw SetupError.message("The helper exited before JIT was ready.")
                        }
                    }

                    if let finishDeadline, clock.now >= finishDeadline { break }
                    try await Task.sleep(for: .milliseconds(150))
                }
                guard bridge.isJITLive else {
                    throw SetupError.message("JIT setup timed out. Check the VPN and try again.")
                }
                localSetupStatus = ""
            } catch {
                localSetupStatus = error.localizedDescription
            }
        }
    }

    #if !WINDOWSIOS_EMBEDDED_VPN
    func connectLocalDevVPN() {
        guard localJITTask == nil else { return }
        let url = URL(string: "localdevvpn://enable?scheme=windowsioslocal")!
        awaitingLocalVPN = true
        UIApplication.shared.open(url) { [weak self] opened in
            guard let self, !opened else { return }
            self.awaitingLocalVPN = false
            self.localSetupStatus = "Install LocalDevVPN, then connect and try again."
        }
    }
    #endif

    func handleLocalVPNReturn(_ url: URL) {
        guard url.scheme == "windowsioslocal", awaitingLocalVPN else { return }
        awaitingLocalVPN = false
        startLocalJIT()
    }

    func importLocalMachine(_ source: URL) {
        guard needsLocalMachine else { return }
        isImportingLocalMachine = true
        localMachineStatus = "Copying Windows files…"
        Task {
            defer { isImportingLocalMachine = false }
            do {
                let staging = try await Task.detached(priority: .userInitiated) {
                    try Self.copyLocalMachine(from: source)
                }.value
                defer { try? FileManager.default.removeItem(at: staging) }
                try installLocalMachine(staging)
            } catch {
                localMachineStatus = "Could not import Windows files. " + error.localizedDescription
            }
        }
    }

    func downloadLocalMachine(from url: URL) {
        guard needsLocalMachine else { return }
        isImportingLocalMachine = true
        localMachineStatus = "Reading Windows download information…"
        localMachineDownloadTask = Task {
            let wasIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
            defer {
                UIApplication.shared.isIdleTimerDisabled = wasIdleTimerDisabled
                localMachineDownloadTask = nil
                localMachineDownloadProgress = nil
                isImportingLocalMachine = false
            }
            do {
                let staging = try await LocalMachineDownload().stage(from: url, in: Self.downloadStage) { [weak self] update in
                    guard let self else { return }
                    Task { @MainActor in self.updateLocalMachineDownload(update) }
                }
                try Task.checkCancellation()
                try installLocalMachine(staging)
            } catch {
                if Task.isCancelled {
                    localMachineStatus = "Download canceled."
                } else {
                    localMachineStatus = "Could not download Windows. " + error.localizedDescription
                }
            }
        }
    }

    private func updateLocalMachineDownload(_ update: LocalMachineDownload.Update) {
        guard let task = localMachineDownloadTask, !task.isCancelled else { return }
        switch update {
        case .preparing:
            localMachineStatus = "Reading Windows download information…"
        case .downloading(let fraction, let bytes):
            let size = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            localMachineStatus = "Downloading Windows (\(size))…"
            localMachineDownloadProgress = fraction
        case .verifying:
            localMachineStatus = "Verifying Windows files…"
        }
    }

    private func installLocalMachine(_ staging: URL) throws {
        let files = FileManager.default
        let parent = Self.machineRoot
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        let destination = parent.appendingPathComponent("Win11", isDirectory: true)
        if files.fileExists(atPath: destination.path) {
            guard try files.contentsOfDirectory(atPath: destination.path).isEmpty else {
                throw SetupError.message("Windows files already exist in this app’s Machines/Win11 folder.")
            }
            try files.removeItem(at: destination)
        }
        try files.moveItem(at: staging, to: destination)
        try? files.removeItem(at: Self.downloadStage)
        localMachineStatus = ""
        bootProvisionedMachineIfReady()
    }

    private nonisolated static func copyLocalMachine(from source: URL) throws -> URL {
        let accessed = source.startAccessingSecurityScopedResource()
        defer { if accessed { source.stopAccessingSecurityScopedResource() } }

        let files = FileManager.default
        let parent = Self.machineRoot
        let staging = parent.appendingPathComponent(".import-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: true)
        do {
            var coordinationError: NSError?
            var copyError: Error?
            NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinationError) { folder in
                do {
                    let rawDisk = folder.appendingPathComponent("windows11.img")
                    let diskName = files.fileExists(atPath: rawDisk.path) ? "windows11.img" : "windows11.hvsparse"
                    for name in ["code.fd", "vars.fd", diskName] {
                        let file = folder.appendingPathComponent(name)
                        guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                            throw SetupError.message("Choose the folder containing the Windows disk and firmware.")
                        }
                        try files.copyItem(at: file, to: staging.appendingPathComponent(name))
                    }
                } catch {
                    copyError = error
                }
            }
            if let error = coordinationError { throw error }
            if let error = copyError { throw error }
            return staging
        } catch {
            try? files.removeItem(at: staging)
            throw error
        }
    }
}
