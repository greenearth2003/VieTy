import Foundation

/// Who turned Secure Input on, seen from the app that receives the keys.
public enum SecureInputHolder: Sendable, Hashable {
    case clientApp, otherApp, unknown

    /// Helper processes count as the app whose bundle contains them. Takes the paths of the two executables or bundles.
    public init(holderPath: String?, clientPath: String?) {
        guard let holder = holderPath.flatMap(Self.outermostApp), let client = clientPath.flatMap(Self.outermostApp) else {
            self = .unknown
            return
        }
        self = holder == client ? .clientApp : .otherApp
    }

    private static func outermostApp(_ path: String) -> String? {
        guard !path.isEmpty else { return nil }
        let parts = path.split(separator: "/")
        guard let app = parts.firstIndex(where: { $0.hasSuffix(".app") }) else { return path }
        return "/" + parts[...app].joined(separator: "/")
    }
}

/// When keys must not be touched because a password may be typed. See docs/architecture.md, section 7.
enum PasswordPolicy {
    /// Nothing can override this.
    static func isSystemPrompt(_ app: BundleID?) -> Bool {
        switch app?.rawValue {
        case "com.apple.loginwindow", "com.apple.SecurityAgent", "com.apple.LocalAuthenticationRemoteService": true
        default: false
        }
    }

    static func allowsTyping(whileHeldBy holder: SecureInputHolder) -> Bool { holder == .otherApp }
}

/// Decides when to tell the user that a background app keeps Secure Input on.
/// Feed it every few seconds while the input source is in use.
public struct SecureInputWatch: Sendable {
    public static let patience: TimeInterval = 30
    private var heldSince: TimeInterval?
    private var holder: BundleID?

    public init() {}

    /// Returns true while the warning should be shown. `holder` is the reported bundle ID, if there is one.
    public mutating func update(isOn: Bool, holder reported: String?, holderIsInBackground: Bool,
                                now: TimeInterval) -> Bool {
        let app = BundleID(reported)
        guard isOn, holderIsInBackground else {
            heldSince = nil
            holder = nil
            return false
        }
        if heldSince == nil || app != holder {
            heldSince = now
            holder = app
        }
        return now - (heldSince ?? now) >= Self.patience
    }
}
