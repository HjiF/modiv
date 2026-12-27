import Foundation
import ServiceManagement

public struct SelfUninstallReport: Sendable, Equatable {
    public let bundleID: String
    public let loginItemUnregistered: Bool
    public let cfprefsdDomainCleared: Bool
    public let vaultTrashed: Bool
    public let tccResetCommand: String

    public init(
        bundleID: String,
        loginItemUnregistered: Bool,
        cfprefsdDomainCleared: Bool,
        vaultTrashed: Bool,
        tccResetCommand: String
    ) {
        self.bundleID = bundleID
        self.loginItemUnregistered = loginItemUnregistered
        self.cfprefsdDomainCleared = cfprefsdDomainCleared
        self.vaultTrashed = vaultTrashed
        self.tccResetCommand = tccResetCommand
    }
}

/// Host app clean self-uninstaller (SMAppService unregister, cfprefsd domain purge, vault trash, TCC reset guidance).
public final class SelfUninstaller: Sendable {
    public static let defaultBundleID = "app.ezbuilder.modiv"

    public let bundleID: String

    public init(bundleID: String = SelfUninstaller.defaultBundleID) {
        self.bundleID = bundleID
    }

    public var tccResetSnippet: String {
        "tccutil reset All \(bundleID)"
    }

    public func unregisterLoginItem() -> Bool {
        if #available(macOS 13.0, *) {
            do {
                try SMAppService.mainApp.unregister()
                return true
            } catch {
                return false
            }
        }
        return false
    }

    public func clearCFPrefsCache() -> Bool {
        UserDefaults.standard.removePersistentDomain(forName: bundleID)
        return UserDefaults.standard.synchronize()
    }

    public func prepareCleanUninstall(vaultRootURL: URL, dryRun: Bool = false) -> SelfUninstallReport {
        let unregistered = dryRun ? true : unregisterLoginItem()
        let prefsCleared = dryRun ? true : clearCFPrefsCache()
        var trashed = false
        if !dryRun && FileManager.default.fileExists(atPath: vaultRootURL.path) {
            var outURL: NSURL?
            trashed = (try? FileManager.default.trashItem(at: vaultRootURL, resultingItemURL: &outURL)) != nil
        }
        return SelfUninstallReport(
            bundleID: bundleID,
            loginItemUnregistered: unregistered,
            cfprefsdDomainCleared: prefsCleared,
            vaultTrashed: trashed,
            tccResetCommand: tccResetSnippet
        )
    }
}
