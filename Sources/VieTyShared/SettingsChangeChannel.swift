import Foundation

/// Tells the other process that settings were saved. Carries no content.
public protocol SettingsChangeChannel: AnyObject {
    var onChange: (() -> Void)? { get set }
    func post()
}

/// Create it on the main thread, which then also receives the notifications. The sender receives its own.
public final class DistributedChangeChannel: NSObject, SettingsChangeChannel {
    public var onChange: (() -> Void)?
    private let name: Notification.Name
    private let center = DistributedNotificationCenter.default()

    public init(name: String = VieTyIdentifiers.settingsChanged) {
        self.name = Notification.Name(name)
        super.init()
        // Without deliverImmediately, macOS holds notifications back while an app is not active, and an input
        // method never is.
        center.addObserver(self, selector: #selector(received), name: self.name, object: nil,
                           suspensionBehavior: .deliverImmediately)
    }

    deinit { center.removeObserver(self) }

    public func post() {
        center.postNotificationName(name, object: nil, userInfo: nil, deliverImmediately: true)
    }

    @objc private func received(_ notification: Notification) { onChange?() }
}
