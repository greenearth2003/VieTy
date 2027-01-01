/// The version of the stored form, and the steps from older ones. Migrations run forward only.
struct SettingsSchema: Sendable {
    typealias Migration = @Sendable (inout [String: Any]) -> Void

    static let versionKey = "schemaVersion"
    static let current = SettingsSchema(version: 1, migrations: [:])

    let version: Int
    /// The migration under `n` turns version `n` into `n + 1`.
    let migrations: [Int: Migration]

    /// Values without a readable version count as version 1, the first one.
    func storedVersion(_ stored: [String: Any]) -> Int {
        max(1, stored[Self.versionKey] as? Int ?? 1)
    }

    /// A newer version is left as it is: known keys are read, and nothing is rewritten.
    func migrated(_ stored: [String: Any]) -> [String: Any] {
        let from = storedVersion(stored)
        guard from < version else { return stored }
        var values = stored
        for step in from..<version { migrations[step]?(&values) }
        values[Self.versionKey] = version
        return values
    }
}
