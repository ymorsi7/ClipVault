import AppKit
import Carbon.HIToolbox

enum PasteHelper {
    /// Simulates ⌘V after a short delay so the pasteboard update settles.
    static func paste() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            let source = CGEventSource(stateID: .hidSystemState)

            let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Command), keyDown: true)
            let vDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true)
            vDown?.flags = .maskCommand
            let vUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
            vUp?.flags = .maskCommand
            let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Command), keyDown: false)

            let loc = CGEventTapLocation.cghidEventTap
            cmdDown?.post(tap: loc)
            vDown?.post(tap: loc)
            vUp?.post(tap: loc)
            cmdUp?.post(tap: loc)
        }
    }
}
