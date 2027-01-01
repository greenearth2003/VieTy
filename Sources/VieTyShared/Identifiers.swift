/// Names fixed by docs/architecture.md, section 8. They must not change after the first install.
public enum VieTyIdentifiers {
    public static let inputMethod = "org.viety.inputmethod.VieTy"
    public static let settingsApp = "org.viety.settings"
    /// Neither app's own ID, so that both processes can open the same preferences.
    public static let settingsDomain = "org.viety.shared"
    public static let settingsChanged = "org.viety.settingsChanged"
}
