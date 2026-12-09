import Foundation
import MacPerfMonitorCore
import Security
import ServiceManagement

protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

struct MainAppLoginItemService: LoginItemService {
    private let service = SMAppService.mainApp

    var status: SMAppService.Status { service.status }

    func register() throws {
        try service.register()
    }

    func unregister() throws {
        try service.unregister()
    }
}

/// Owns the app's open-at-login state via `SMAppService.mainApp`.
///
/// Registration is opt-in. The service status is observed separately from the
/// user's decision so a pending System Settings approval is not shown as a
/// generic failure.
final class LoginItemManager: ObservableObject {
    static let startMinimisedKey = "startup.startMinimised"

    @Published var startMinimised: Bool {
        didSet { defaults.set(startMinimised, forKey: Self.startMinimisedKey) }
    }

    /// True when registration is enabled or waiting for user approval.
    @Published private(set) var isEnabled = false
    /// The last status reported by Background Task Management.
    @Published private(set) var status: SMAppService.Status = .notRegistered
    /// Whether the user needs to approve the item in System Settings.
    @Published private(set) var needsApproval = false
    /// Whether the current app bundle is unsuitable for Service Management.
    @Published private(set) var needsSignedInstall = false
    /// Last register/unregister error, surfaced in Settings; nil when healthy.
    @Published private(set) var lastError: String?

    private let service: any LoginItemService
    private let decidedKey = "loginItem.decisionMade"
    private let defaults: UserDefaults
    private let bundleHasTeamIdentifier: () -> Bool

    init(
        defaults: UserDefaults = .standard,
        service: any LoginItemService = MainAppLoginItemService(),
        bundleHasTeamIdentifier: @escaping () -> Bool =
            LoginItemManager.currentBundleHasTeamIdentifier
    ) {
        self.defaults = defaults
        self.service = service
        self.bundleHasTeamIdentifier = bundleHasTeamIdentifier
        startMinimised = defaults.object(forKey: Self.startMinimisedKey) as? Bool ?? true
    }

    func shouldPresentMainWindow(menuBarEnabled: Bool) -> Bool {
        !menuBarEnabled || !startMinimised
    }

    /// Whether the user has been asked at least once, so the one-time prompt is
    /// shown only once. The actual choice is the service registration state.
    private(set) var hasDecided: Bool {
        get { defaults.bool(forKey: decidedKey) }
        set { defaults.set(newValue, forKey: decidedKey) }
    }

    /// Surface the one-time first-launch prompt only when the user has not
    /// decided yet and the app is not already registered or awaiting approval.
    var shouldOfferFirstRunPrompt: Bool {
        !hasDecided && !isEnabled
    }

    /// Re-read the registration state. Call on launch and whenever the app
    /// reactivates, since System Settings can change it out of process.
    func refresh() {
        apply(service.status)
    }

    /// Reads the status off the main thread because Background Task Management
    /// can block while System Settings is changing the registration.
    func refreshInBackground() {
        let service = service
        DispatchQueue.global(qos: .userInitiated).async {
            let status = service.status
            DispatchQueue.main.async { self.apply(status) }
        }
    }

    private func apply(_ status: SMAppService.Status) {
        self.status = status
        isEnabled = status == .enabled || status == .requiresApproval
        needsApproval = status == .requiresApproval
        if status == .enabled || status == .requiresApproval {
            lastError = nil
            needsSignedInstall = false
        }
        AppLog.ui.notice("login item status: \(String(describing: status), privacy: .public)")
    }

    /// Register the app as a login item so it opens at sign-in.
    func enable() {
        hasDecided = true
        lastError = nil
        needsSignedInstall = false
        do {
            try service.register()
            AppLog.ui.notice("registered login item")
        } catch {
            let statusAfterAttempt = service.status
            if statusAfterAttempt == .enabled || statusAfterAttempt == .requiresApproval {
                AppLog.ui.notice(
                    "login item registration is pending or enabled after reported error: \(String(describing: statusAfterAttempt), privacy: .public)"
                )
            } else {
                needsSignedInstall = isPermissionError(error) && !bundleHasTeamIdentifier()
                lastError = registrationMessage(for: error, status: statusAfterAttempt)
            }
            AppLog.ui.error(
                "login item register failed: \(error.localizedDescription, privacy: .public), status: \(String(describing: statusAfterAttempt), privacy: .public)"
            )
        }
        refresh()
    }

    /// Unregister the login item so the app no longer opens at sign-in.
    func disable() {
        hasDecided = true
        lastError = nil
        needsSignedInstall = false
        do {
            try service.unregister()
            AppLog.ui.notice("unregistered login item")
        } catch {
            AppLog.ui.error(
                "login item unregister failed: \(error.localizedDescription, privacy: .public)")
            lastError = error.localizedDescription
        }
        refresh()
    }

    /// Record that the user declined the one-time prompt without enabling.
    func declineFirstRunPrompt() {
        hasDecided = true
    }

    var guidance: String? {
        if needsSignedInstall {
            return
                "Open at Login requires a signed app installed in /Applications. Install a signed release build, then try again."
        }
        if needsApproval {
            return "Approve Mac Performance Monitor in System Settings > General > Login Items."
        }
        return lastError
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func registrationMessage(
        for error: Error, status: SMAppService.Status
    ) -> String {
        if status == .requiresApproval {
            return "macOS needs approval in System Settings before this item can run."
        }
        return
            "\(error.localizedDescription) (Service Management status: \(String(describing: status)))"
    }

    private func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.localizedDescription.localizedCaseInsensitiveContains(
            "operation not permitted")
            || nsError.code == 1
    }

    private static func currentBundleHasTeamIdentifier() -> Bool {
        var code: SecStaticCode?
        guard
            SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &code) == errSecSuccess,
            let code
        else { return false }

        var info: CFDictionary?
        guard
            SecCodeCopySigningInformation(
                code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
            let info = info as? [String: Any],
            let team = info[kSecCodeInfoTeamIdentifier as String] as? String
        else { return false }
        return !team.isEmpty
    }
}
