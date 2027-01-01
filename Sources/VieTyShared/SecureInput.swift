import Carbon
import IOKit

/// Secure Input hides keys from other programs. macOS turns it on for password fields.
/// See docs/architecture.md, section 7.
public enum SecureInput {
    /// True when any process has turned it on. It does not mean that the current field is a password.
    public static var isOn: Bool { IsSecureEventInputEnabled() }

    /// The process that macOS names as the holder. Reported holders can be wrong.
    public static func holderProcessID() -> pid_t? {
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        defer { IOObjectRelease(root) }
        let users = IORegistryEntryCreateCFProperty(root, "IOConsoleUsers" as CFString, kCFAllocatorDefault, 0)
        return holderProcessID(inConsoleUsers: users?.takeRetainedValue())
    }

    static func holderProcessID(inConsoleUsers users: Any?) -> pid_t? {
        guard let sessions = users as? [[String: Any]] else { return nil }
        let holders = sessions.compactMap { ($0["kCGSSessionSecureInputPID"] as? Int).flatMap(pid_t.init(exactly:)) }
        return holders.first { $0 > 0 }
    }
}
