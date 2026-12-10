import AppKit

/// Touch Bar: macOS legger en knapp for emoji og symboler i Touch Bar når et tekstfelt har fokus. På noen macOS-versjoner
/// kræsjer programmet inne i systemet når den knappen berøres (for eksempel idet Esc trykkes på Touch Bar). ShowCue trenger
/// ikke knappen, så tegnvelgeren slås av i tekstfelt-editoren til hvert vindu.
enum TouchBarGuard {
    private static var observer: NSObjectProtocol?

    static func install() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { n in
            if let w = n.object as? NSWindow { apply(to: w) }
        }
        NSApp.windows.forEach(apply)
    }

    static func apply(to window: NSWindow) {
        if let editor = window.fieldEditor(true, for: nil) as? NSTextView {
            editor.allowsCharacterPickerTouchBarItem = false
        }
    }
}
