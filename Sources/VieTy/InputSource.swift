import Carbon

/// An entry in the list of input sources that macOS keeps. Reading only. Use it on the main thread.
struct InputSource {
    let reference: TISInputSource

    static var current: InputSource? {
        TISCopyCurrentKeyboardInputSource().map { InputSource(reference: $0.takeRetainedValue()) }
    }

    /// With `includingDisabled`, also sources that the user has not added.
    static func find(id: String, includingDisabled: Bool) -> InputSource? {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        let list = TISCreateInputSourceList(filter, includingDisabled)?.takeRetainedValue() as? [TISInputSource]
        return list?.first.map(InputSource.init)
    }

    var id: String? { object(kTISPropertyInputSourceID, as: CFString.self) as String? }
    var isSelected: Bool { flag(kTISPropertyInputSourceIsSelected) }
    var isASCIICapable: Bool { flag(kTISPropertyInputSourceIsASCIICapable) }

    private func flag(_ key: CFString) -> Bool { object(key, as: CFBoolean.self).map(CFBooleanGetValue) ?? false }

    private func object<Value: AnyObject>(_ key: CFString, as type: Value.Type) -> Value? {
        TISGetInputSourceProperty(reference, key).map { Unmanaged<Value>.fromOpaque($0).takeUnretainedValue() }
    }
}
