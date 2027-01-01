import AppKit
import TypingCore
import VieTyShared

/// What VieTy reads from macOS. Tests put their own answers in.
struct SystemReads {
    /// A counter that macOS keeps. It needs no permission and says nothing about where the clicks were.
    var mouseDownCount: () -> UInt64 = {
        [CGEventType.leftMouseDown, .rightMouseDown].reduce(0) {
            $0 + UInt64(CGEventSource.counterForEventType(.combinedSessionState, eventType: $1))
        }
    }
    var isSecureInputOn: () -> Bool = { SecureInput.isOn }
    var secureInputHolder: () -> pid_t? = SecureInput.holderProcessID
    var processes: (_ bundleID: String) -> [pid_t] = {
        NSRunningApplication.runningApplications(withBundleIdentifier: $0).map(\.processIdentifier)
    }
    var path: (pid_t) -> String? = RunningProcess.path
    var frontmostProcess: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    var app: (pid_t) -> (bundleID: String?, name: String?) = {
        let app = NSRunningApplication(processIdentifier: $0)
        return (app?.bundleIdentifier, app?.localizedName)
    }

    /// Both paths come from the kernel, because other sources can spell the path of the same app differently.
    func compare(holder: pid_t, client: pid_t?) -> SecureInputHolder {
        SecureInputHolder(holderPath: path(holder), clientPath: client.flatMap(path))
    }
}

/// The real answers for TypingCore. Everything here is read while a key is handled.
final class SystemEnvironment: TypingEnvironment {
    private let reads: SystemReads

    init(reads: SystemReads = SystemReads()) { self.reads = reads }

    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    var mouseDownCount: UInt64 { reads.mouseDownCount() }
    var isSecureInputOn: Bool { reads.isSecureInputOn() }

    func secureInputHolder(forClient bundleID: String?) -> SecureInputHolder {
        guard let holder = reads.secureInputHolder(), let bundleID else { return .unknown }
        let clients = reads.processes(bundleID)
        return clients.contains(holder) ? .clientApp : reads.compare(holder: holder, client: clients.first)
    }
}

enum RunningProcess {
    static func path(_ id: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(id, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }
}

enum AppName {
    static func of(bundleID: String) -> String {
        if let name = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.localizedName {
            return name
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return url.deletingPathExtension().lastPathComponent
    }
}
