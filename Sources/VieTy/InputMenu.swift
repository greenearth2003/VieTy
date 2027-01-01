import AppKit
import VietEngine
import VieTyShared

/// The part of the system's input menu that belongs to VieTy. It is flat, without submenus, because another process
/// draws it and only plain items are known to work there.
enum InputMenu {
    struct State: Equatable {
        var mode = InputMode.vietnamese
        var method = TypingMethod.telex
        /// nil hides the choices for the current app.
        var appName: String?
        var delivery = DeliveryChoice.automatic
        var secureInputWarning: String?
    }

    static func make(_ state: State, target: VieTyInputController) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        func add(_ title: String, _ action: Selector, isOn: Bool = false, indented: Bool = false) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = target
            item.state = isOn ? .on : .off
            item.indentationLevel = indented ? 1 : 0
            menu.addItem(item)
        }
        func addText(_ title: String) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }

        add("Tiếng Việt", #selector(VieTyInputController.useVietnamese), isOn: state.mode == .vietnamese)
        add("Tiếng Anh", #selector(VieTyInputController.useEnglish), isOn: state.mode == .english)
        menu.addItem(.separator())
        add("Telex", #selector(VieTyInputController.useTelex), isOn: state.method == .telex)
        add("VNI", #selector(VieTyInputController.useVNI), isOn: state.method == .vni)
        if let app = state.appName {
            menu.addItem(.separator())
            addText("Trong \(app)")
            let choices: [(String, Selector, DeliveryChoice)] = [
                ("Tự động", #selector(VieTyInputController.deliverAutomatically), .automatic),
                ("Không gạch chân", #selector(VieTyInputController.deliverWithoutUnderline), .direct),
                ("Có gạch chân", #selector(VieTyInputController.deliverWithUnderline), .marked),
                ("Tắt VieTy trong ứng dụng này", #selector(VieTyInputController.turnOffInApp), .off),
            ]
            for (title, action, choice) in choices { add(title, action, isOn: state.delivery == choice, indented: true) }
        }
        if let warning = state.secureInputWarning {
            menu.addItem(.separator())
            addText(warning)
        }
        menu.addItem(.separator())
        add("Cài đặt VieTy…", #selector(VieTyInputController.openSettings))
        return menu
    }
}
