/// Built-in rules for exact bundle IDs.
public struct ProfileTable: Sendable {
    private var profiles: [String: ClientProfile]

    public init(_ profiles: [String: ClientProfile]) { self.profiles = profiles }

    func profile(for app: BundleID?) -> ClientProfile {
        guard let id = app?.rawValue else { return ClientProfile(.unknown) }
        if let profile = profiles[id] { return profile }
        // The only pattern: every Safari web app gets its own ID.
        if id.hasPrefix("com.apple.Safari.WebApp."), let safari = profiles["com.apple.Safari"] { return safari }
        return ClientProfile(.unknown)
    }

    /// Apps without an entry have to prove themselves. The reasons are in docs/architecture.md, section 6.2.
    public static let builtIn = ProfileTable(
        entries(ClientProfile(.proven), [
            "com.apple.TextEdit", "com.apple.Notes", "com.apple.mail", "com.apple.MobileSMS", "com.apple.Safari",
            "com.apple.iWork.Pages", "com.apple.iWork.Keynote", "com.apple.iWork.Numbers",
            "com.apple.Pages", "com.apple.Keynote", "com.apple.Numbers",
            "com.apple.Spotlight", "com.apple.campo",
        ])
        .merging(entries(ClientProfile(.marked), ["com.microsoft.Excel"])) { $1 }
        // Direct replacement did not show up there (docs/field-results.md).
        .merging(entries(ClientProfile(.marked, provesEveryWord: true, coversSuggestion: false), [
            "com.microsoft.VSCode",
        ])) { $1 }
        .merging(entries(ClientProfile(.marked, joinsSpace: true), [
            "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable",
            "net.kovidgoyal.kitty",
        ])) { $1 }
        // They forward physical keys.
        .merging(entries(ClientProfile(.passThrough), [
            "com.philandro.anydesk", "com.carriez.rustdesk", "com.parallels.desktop.console", "com.microsoft.rdc.macos",
        ])) { $1 }
    )

    private static func entries(_ profile: ClientProfile, _ ids: [String]) -> [String: ClientProfile] {
        Dictionary(uniqueKeysWithValues: ids.map { ($0, profile) })
    }
}
