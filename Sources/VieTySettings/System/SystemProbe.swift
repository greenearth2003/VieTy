import AppKit
import Carbon
import VieTyShared

struct SystemStatus: Equatable {
    struct Source: Equatable { var isEnabled: Bool, isSelected: Bool }
    enum Holder: Equatable { case unknown, app(String) }

    /// nil when macOS does not list VieTy.
    var source: Source?
    /// Folders that hold a copy, with `~` for the home folder.
    var installFolders: [String] = []
    /// nil while Secure Input is off.
    var secureInputHolder: Holder?
    var otherInputApps: [String] = []
}

/// What the window asks macOS. It only reads; tests put in fixed answers.
struct SystemProbe {
    var status: () -> SystemStatus
    var systemShortcuts: () -> Set<Shortcut>
}

extension SystemProbe {
    static let live = SystemProbe(status: readStatus, systemShortcuts: readSystemShortcuts)

    private static func readStatus() -> SystemStatus {
        let holder = SecureInput.holderProcessID().flatMap(NSRunningApplication.init(processIdentifier:))?.localizedName
        return SystemStatus(
            source: readSource(), installFolders: readInstallFolders(),
            secureInputHolder: SecureInput.isOn ? holder.map { .app($0) } ?? .unknown : nil,
            otherInputApps: NSWorkspace.shared.runningApplications.compactMap(\.localizedName).filter(isVietnameseInputApp))
    }

    private static func readSource() -> SystemStatus.Source? {
        let filter = [kTISPropertyInputSourceID as String: VieTyIdentifiers.inputMethod] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource],
              let source = list.first else { return nil }
        func flag(_ key: CFString) -> Bool {
            guard let value = TISGetInputSourceProperty(source, key) else { return false }
            return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(value).takeUnretainedValue())
        }
        return .init(isEnabled: flag(kTISPropertyInputSourceIsEnabled), isSelected: flag(kTISPropertyInputSourceIsSelected))
    }

    private static func readInstallFolders() -> [String] {
        ["~/Library/Input Methods", "/Library/Input Methods"].filter {
            FileManager.default.fileExists(atPath: NSString(string: $0).expandingTildeInPath + "/VieTy.app")
        }
    }

    /// By name, because bundle IDs differ between releases of these apps.
    static func isVietnameseInputApp(_ name: String) -> Bool {
        let known = ["openkey", "evkey", "gotiengviet", "gõ tiếng việt", "unikey", "xkey", "phtv", "viettelex", "funput"]
        let name = name.lowercased()
        return known.contains { name.hasPrefix($0) }
    }

    private static func readSystemShortcuts() -> Set<Shortcut> {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
              let entries = list?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return Set(entries.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled] as? Bool == true,
                  let code = (entry[kHISymbolicHotKeyCode] as? Int).flatMap(UInt16.init(exactly:)),
                  let carbon = entry[kHISymbolicHotKeyModifiers] as? Int else { return nil }
            return Shortcut(keyCode: code, modifiers: modifiers(fromCarbon: carbon))
        })
    }

    static func modifiers(fromCarbon flags: Int) -> Shortcut.Modifiers {
        let pairs: [(Int, Shortcut.Modifiers)] = [
            (controlKey, .control), (optionKey, .option), (shiftKey, .shift), (cmdKey, .command),
        ]
        return pairs.reduce(into: []) { if flags & $1.0 != 0 { $0.insert($1.1) } }
    }
}
