@testable import VieTyShared

/// Stands for the preferences domain that two processes share.
final class MemoryStorage: SettingsStorage {
    var values: [String: Any]
    private(set) var writes: [Set<String>] = []

    init(_ values: [String: Any] = [:]) { self.values = values }

    func read() -> [String: Any] { values }
    func write(_ new: [String: Any], removing removed: [String]) {
        writes.append(Set(new.keys).union(removed))
        values.merge(new) { $1 }
        for key in removed { values[key] = nil }
    }
}

final class MemoryHub {
    final class Channel: SettingsChangeChannel {
        var onChange: (() -> Void)?
        unowned let hub: MemoryHub
        init(hub: MemoryHub) { self.hub = hub }
        func post() {
            hub.posts += 1
            for channel in hub.channels { channel.onChange?() }
        }
    }

    private(set) var channels: [Channel] = []
    fileprivate(set) var posts = 0

    func connect() -> Channel {
        let channel = Channel(hub: self)
        channels.append(channel)
        return channel
    }
}

func decode(_ stored: [String: Any]) -> TypingSettings { SettingsCoding.decode(stored).settings }
