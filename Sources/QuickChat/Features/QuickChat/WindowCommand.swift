import Carbon.HIToolbox

enum WindowCommand: String, Equatable {
    case newWindow = "New Window"
    case close = "Close"
    case cycleWindows = "Cycle Windows"

    init?(shortcut: Shortcut) {
        guard shortcut.carbonModifiers == UInt32(cmdKey) else { return nil }
        let key = shortcut.keyLabel?.lowercased() ?? ""
        let code = Int(shortcut.keyCode)
        // Letter shortcuts follow Latin layouts, with a physical key fallback for other scripts.
        let isASCIILetter = key.utf8.count == 1 && key.utf8.contains { (97...122).contains($0) }
        // The system window shortcut uses the physical key even when it types a different character.
        if code == kVK_ANSI_Grave || key == "`" {
            self = .cycleWindows
        } else if key == "n" || (!isASCIILetter && code == kVK_ANSI_N) {
            self = .newWindow
        } else if key == "w" || (!isASCIILetter && code == kVK_ANSI_W) {
            self = .close
        } else {
            return nil
        }
    }
}
