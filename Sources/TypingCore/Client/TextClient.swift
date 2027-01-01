import Foundation

/// The text field that has the focus. The input method wraps IMKTextInput in it; tests use fake apps.
/// Positions and lengths are UTF-16 units. An answer that is missing or odd must be nil, never a guess.
public protocol TextClient: AnyObject {
    var bundleID: String? { get }
    /// The TSM property 'dapy'.
    var supportsDocumentAccess: Bool { get }
    /// nil for NSNotFound.
    func selection() -> NSRange?
    /// nil unless the app returned exactly this range.
    func text(in range: NSRange) -> String?
    /// nil writes at the caret, or replaces the marked text if there is any.
    func insert(_ text: String, replacing range: NSRange?)
    /// The caret goes to the end of the marked text.
    func setMarked(_ text: String)
}

/// An app's identity. Only this module can create one, and only from an ID that an app reported,
/// so that diagnostics cannot be handed any other text.
public struct BundleID: Sendable, Hashable, CustomStringConvertible {
    public let rawValue: String
    public var description: String { rawValue }

    init?(_ reported: String?) {
        guard let reported, !reported.isEmpty, reported.utf8.count <= 255,
              reported.utf8.allSatisfy(Self.isAllowed) else { return nil }
        rawValue = reported
    }

    private static func isAllowed(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
             UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "."), UInt8(ascii: "-"), UInt8(ascii: "_"): true
        default: false
        }
    }
}
