import AppKit

enum MainMenu {
    static func make() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(submenu("Cài đặt VieTy", [
            item("Ẩn Cài đặt VieTy", #selector(NSApplication.hide(_:)), "h"),
            .separator(),
            item("Thoát Cài đặt VieTy", #selector(NSApplication.terminate(_:)), "q"),
        ]))
        menu.addItem(submenu("Sửa", [
            item("Hoàn tác", Selector(("undo:")), "z"),
            item("Làm lại", Selector(("redo:")), "Z"),
            .separator(),
            item("Cắt", #selector(NSText.cut(_:)), "x"),
            item("Sao chép", #selector(NSText.copy(_:)), "c"),
            item("Dán", #selector(NSText.paste(_:)), "v"),
            item("Chọn tất cả", #selector(NSText.selectAll(_:)), "a"),
        ]))
        menu.addItem(submenu("Cửa sổ", [
            item("Thu nhỏ", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Đóng", #selector(NSWindow.performClose(_:)), "w"),
        ]))
        return menu
    }

    private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        parent.submenu = menu
        return parent
    }

    private static func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        NSMenuItem(title: title, action: action, keyEquivalent: key)
    }
}
