import AppKit
import Foundation
import Testing
@testable import VieTySettings

private let renderFolder = ProcessInfo.processInfo.environment["VIETY_RENDER_DIR"]

/// Draws the real window without showing it. For looking at the pages:
/// VIETY_RENDER_DIR=/some/folder scripts/swiftw test --filter RenderTests
@MainActor @Suite struct RenderTests {
    private static let busy = SystemStatus(
        source: .init(isEnabled: true, isSelected: false), installFolders: ["~/Library/Input Methods"],
        secureInputHolder: .app("Terminal"), otherInputApps: ["OpenKey"])

    @Test(.enabled(if: renderFolder != nil)) func drawEveryPage() async throws {
        let full = makeModel(status: Self.busy, systemShortcuts: [.defaultToggle]) {
            $0.learnedWords = ["docs": .english, "theme": .vietnamese, "as": .vietnamese, "test": .english]
            $0.deliveryPerApp = ["com.apple.TextEdit": .automatic, "com.apple.Terminal": .marked, "org.example.Missing": .off]
            $0.modePerApp.remember(.english, for: "com.apple.Terminal")
            $0.remembersModePerApp = true
        }
        for (style, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            for (kind, model) in [("full", full), ("empty", makeModel())] {
                let controller = SettingsWindowController(model: model)
                let window = try #require(controller.window)
                window.appearance = NSAppearance(named: appearance)
                for tab in SettingsTab.allCases {
                    model.showTab(tab)
                    window.layoutIfNeeded()
                    try await Task.sleep(for: .milliseconds(400))
                    let frame = try #require(window.contentView?.superview)
                    let image = try #require(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
                    frame.cacheDisplay(in: frame.bounds, to: image)
                    let file = URL(filePath: try #require(renderFolder)).appending(path: "\(tab.rawValue)-\(kind)-\(style).png")
                    try #require(image.representation(using: .png, properties: [:])).write(to: file)
                }
            }
        }
    }
}
