import SwiftUI
import AppKit

@main
struct ShowCueApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Window("ShowCue", id: "main") {
            Themed { MainView() }
                .environmentObject(delegate.model)
                .environmentObject(delegate.model.audio)
                .environmentObject(delegate.model.output)
                .frame(minWidth: 1000, minHeight: 620)
        }
        .defaultSize(width: 1400, height: 880)
        .commands { ShowCommands(model: delegate.model) }

        Window(L("Lydpatch"), id: "patch") {
            Themed { PatchView() }
                .environmentObject(delegate.model)
                .environmentObject(delegate.model.audio)
        }
        .defaultSize(width: 1000, height: 620)

        Window(L("Rediger start og slutt"), id: "trim") {
            Themed { TrimWindowView() }
                .environmentObject(delegate.model)
                .environmentObject(delegate.model.audio)
        }
        .defaultSize(width: 1100, height: 620)

        Settings {
            Themed { SettingsView() }
                .environmentObject(delegate.model)
                .environmentObject(delegate.model.audio)
        }
    }
}

/// Programikonet i Dock. Settes også mens appen kjører, så det vises selv om macOS har et gammelt ikon i hurtigbufferen
/// eller appen startes rett fra Xcode (uten app-pakke).
enum AppIcon {
    static var image: NSImage? {
        if let img = NSImage(named: "AppIcon") { return img } // fra Assets.car
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"), let img = NSImage(contentsOf: url) { return img }
        // Fra Xcode / swift run: ressurspakken ligger ved siden av programfila.
        guard let dir = Bundle.main.executableURL?.deletingLastPathComponent(),
              let bundle = Bundle(url: dir.appendingPathComponent("ShowCue_ShowCue.bundle")),
              let url = bundle.url(forResource: "AppIcon", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }
}

/// Å lukke hovedvinduet avslutter ShowCue (med de vanlige spørsmålene). Uten dette ville appen fortsatt å kjøre
/// når et utgangsvindu fantes, uten noe synlig vindu å avslutte fra.
final class MainWindowCloser: NSObject {
    static let shared = MainWindowCloser()
    private(set) weak var window: NSWindow?
    private var closeObserver: NSObjectProtocol?
    /// Åpner hovedvinduet igjen (hvis det ble lukket med ⌘W og avslutningen ble avbrutt).
    var reopen: (() -> Void)?

    var isMainWindowVisible: Bool { window?.isVisible ?? false }

    func attach(_ w: NSWindow) {
        guard w !== window else { return }
        window = w
        // Lukkeknappen: spør om avslutning i stedet for å lukke vinduet, så det blir stående hvis man avbryter.
        if let b = w.standardWindowButton(.closeButton) { b.target = self; b.action = #selector(closeClicked) }
        if let o = closeObserver { NotificationCenter.default.removeObserver(o) }
        // ⌘W og andre måter å lukke på: avslutt etterpå.
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    @objc private func closeClicked() { NSApp.terminate(nil) }
}

/// Finner NSWindow-et som hovedvisningen ligger i.
struct MainWindowHook: NSViewRepresentable {
    final class HookView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let w = window { MainWindowCloser.shared.attach(w) }
        }
    }
    func makeNSView(context: Context) -> NSView { HookView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Språket velges før noe annet lages, så alle tekster kommer på riktig språk.
    let model: AppModel = {
        Loc.use(Screenshots.language ?? AppSettings.load().language)
        return AppModel()
    }()
    private var monitor: Any?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Så tidlig som mulig, så Dock aldri viser et generisk ikon.
        if let icon = AppIcon.image { NSApp.applicationIconImage = icon }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let icon = AppIcon.image { NSApp.applicationIconImage = icon }
        NSApp.activate(ignoringOtherApps: true)
        TouchBarGuard.install()
        model.startup()
        launched = true
        if let dir = Screenshots.directory { Screenshots.run(model, dir: dir); return }
        if let url = pendingOpen { pendingOpen = nil; model.open(url, confirm: false) }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            return KeyHandler.handle(e, model: self.model) ? nil : e
        }
    }

    private var launched = false
    private var pendingOpen: URL?

    /// Dobbeltklikk på en .showcue-fil i Finder (eller dra den til ikonet i Dock).
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: { $0.pathExtension.lowercased() == "showcue" }) else { return }
        if launched { model.open(url) } else { pendingOpen = url }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Utgangsvinduer i fullskjerm ligger over alt annet; skjul dem så spørsmålene under ikke havner bak dem.
        let hidden = model.hideOutputsForDialog()
        func cancel() -> NSApplication.TerminateReply {
            model.restoreOutputs(hidden)
            if !MainWindowCloser.shared.isMainWindowVisible { MainWindowCloser.shared.reopen?() }
            return .terminateCancel
        }
        if !model.engine.active.isEmpty {
            let a = NSAlert()
            a.messageText = L("Cuer spiller fortsatt. Vil du avslutte?")
            a.addButton(withTitle: L("Avslutt"))
            a.addButton(withTitle: L("Avbryt"))
            if a.runModal() != .alertFirstButtonReturn { return cancel() }
        }
        guard model.confirmDiscard() else { return cancel() }
        ShowSafety.deleteAutosave(for: model.showURL)
        model.engine.stopAll(fade: 0)
        model.audio.stop()
        model.settings.save()
        ShowLog.add(.appExit)
        ShowLog.current?.close()
        return .terminateNow
    }
}

/// Tastatur: Mellomrom = GO, Esc = stopp alt, piler = markør, hurtigtaster. Bare i hovedvinduet,
/// og ikke mens man skriver i et felt (unntatt Esc og F-tastene).
enum KeyHandler {
    private static let fKeys: [UInt16: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
    private static let numpad: [UInt16: String] = [
        82: "NUM0", 83: "NUM1", 84: "NUM2", 85: "NUM3", 86: "NUM4", 87: "NUM5", 88: "NUM6", 89: "NUM7", 91: "NUM8", 92: "NUM9",
    ]

    /// Navn på tasten slik den lagres (samme som Windows-versjonen: F1, A, 1, NUM1).
    static func keyName(_ e: NSEvent) -> String? {
        if let f = fKeys[e.keyCode] { return f }
        if let n = numpad[e.keyCode] { return n }
        guard let ch = e.charactersIgnoringModifiers?.uppercased(), ch.count == 1, let s = ch.unicodeScalars.first else { return nil }
        if ("A"..."Z").contains(String(ch)) || ("0"..."9").contains(String(ch)) { return String(s) }
        return nil
    }

    static func handle(_ e: NSEvent, model m: AppModel) -> Bool {
        guard let win = NSApp.keyWindow else { return false }
        // Hovedvinduet = alt som ikke er lydpatch, innstillinger eller utgangsvinduet.
        let wid = win.identifier?.rawValue.lowercased() ?? ""
        let isMain = !wid.hasPrefix("patch") && !wid.contains("settings") && win.title != L("ShowCue – utgang") && !(win is NSPanel)
        let flags = e.modifierFlags.intersection([.command, .control, .option])
        let editing = (win.firstResponder as? NSTextView)?.isEditable ?? false

        // Venter på ny hurtigtast for en cue
        if let c = m.hotkeyCapture, isMain {
            m.hotkeyCapture = nil
            switch e.keyCode {
            case 53: break // Esc: avbryt
            case 51, 117: c.hotkey = ""
            default:
                if let name = keyName(e) {
                    if let other = m.cues.first(where: { $0 !== c && $0.hotkey == name }) {
                        other.hotkey = ""
                        m.statusText = L("Hurtigtast {0} flyttet fra cue {1}.", name, other.number)
                    }
                    c.hotkey = name
                }
            }
            return true
        }

        if e.keyCode == 53 { // Esc
            guard isMain else { return false }
            if m.router.isLearning { m.cancelLearn() }
            m.panic()
            if editing { win.makeFirstResponder(nil) }
            return true
        }
        guard isMain, flags.isEmpty else { return false }

        if editing {
            // F-tastene virker også mens man skriver.
            if let f = fKeys[e.keyCode] { return m.fireHotkey(f) }
            return false
        }

        switch e.keyCode {
        case 49: m.go(); return true                          // Mellomrom
        case 126: m.movePlayhead(-1); return true             // ↑
        case 125: m.movePlayhead(1); return true              // ↓
        case 115: m.select(m.cues.first); return true         // Home
        case 51, 117: m.deleteSelected(); return true         // ⌫ / Delete
        default: break
        }
        if let name = keyName(e) { return m.fireHotkey(name) }
        return false
    }
}

struct ShowCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(L("Om ShowCue")) { AboutPanel.show() }
        }
        CommandGroup(replacing: .newItem) {
            Button(L("Nytt show")) { model.newShow() }.keyboardShortcut("n")
            Button(L("Åpne")) { model.openDialog() }.keyboardShortcut("o")
        }
        CommandGroup(replacing: .saveItem) {
            Button(L("Lagre")) { model.save(as: false) }.keyboardShortcut("s")
            Button(L("Lagre som")) { model.save(as: true) }.keyboardShortcut("s", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .undoRedo) {
            // I et tekstfelt angrer ⌘Z skrivingen; ellers angres endringer i showet.
            Button(L("Angre")) {
                if let tv = NSApp.keyWindow?.firstResponder as? NSTextView, tv.isEditable { tv.undoManager?.undo() } else { model.undo() }
            }.keyboardShortcut("z")
            Button(L("Gjør om")) {
                if let tv = NSApp.keyWindow?.firstResponder as? NSTextView, tv.isEditable { tv.undoManager?.redo() } else { model.redo() }
            }.keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandMenu(L("Verktøy")) {
            Button(L("Finn manglende mediefiler")) { model.relinkMenu() }
            Button(L("Sjekk showet")) { model.showPreflight() }
            Button(L("Showlogg")) { model.showShowLog() }
            Button(L("Samle show og mediefiler i én mappe")) { model.collectShow() }
            Divider()
            Button(L("Normaliser lydstyrke for valgte lyd-cuer")) { model.normalizeSelected() }
            Button(L("Normaliser lydstyrke for alle lyd-cuer")) { model.normalizeAll() }
        }
        CommandMenu(L("Scene")) {
            Button(L("Ny scene")) { model.addSceneDialog() }
            Button(L("Gi scenen nytt navn")) { model.renameSceneDialog() }
            Button(L("Slett scenen")) { model.deleteSceneDialog() }
            Divider()
            Button(L("Flytt scenen mot starten")) { model.moveActiveScene(-1) }
            Button(L("Flytt scenen mot slutten")) { model.moveActiveScene(1) }
            Divider()
            Button(L("Forrige scene")) { model.stepScene(-1) }.keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            Button(L("Neste scene")) { model.stepScene(1) }.keyboardShortcut(.rightArrow, modifiers: [.command, .option])
        }
        CommandMenu(L("Cue")) {
            Button(L("GO (Mellomrom)")) { model.go() }
            Button(L("Stopp alt (Esc)")) { model.panic() }
            Divider()
            Button(L("Ny lyd-cue")) { model.add(.audio) }.keyboardShortcut("1")
            Button(L("Ny video-cue")) { model.add(.video) }.keyboardShortcut("2")
            Button(L("Ny bilde-cue")) { model.add(.image) }.keyboardShortcut("3")
            Button(L("Ny PDF-cue")) { model.add(.pdf) }.keyboardShortcut("4")
            Button(L("Ny fade-cue")) { model.add(.fade) }.keyboardShortcut("5")
            Button(L("Ny stopp-cue")) { model.add(.stop) }.keyboardShortcut("6")
            Button(L("Ny OSC-cue")) { model.add(.osc) }.keyboardShortcut("7")
            Button(L("Ny MIDI-cue")) { model.add(.midi) }.keyboardShortcut("8")
            Button(L("Ny spilleliste")) { model.add(.playlist) }.keyboardShortcut("9")
            Button(L("Ny lysbildeserie")) { model.add(.slideshow) }.keyboardShortcut("b", modifiers: [.command, .shift])
            Button(L("Ny «gå til»-cue")) { model.add(.goto) }.keyboardShortcut("0")
            Button(L("Ny gruppe-cue")) { model.add(.group) }
            Button(L("Ny beskjed-cue")) { model.add(.memo) }.keyboardShortcut("m", modifiers: [.command, .shift])
            Button(L("Ny nettverks-cue")) { model.add(.network) }.keyboardShortcut("n", modifiers: [.command, .shift])
            Button(L("Ny tidskode-cue")) { model.add(.timecode) }.keyboardShortcut("t", modifiers: [.command, .option])
            Button(L("Ny lys-cue (Art-Net)")) { model.add(.light) }.keyboardShortcut("l", modifiers: [.command, .shift])
            Button(L("Ny live-inngang-cue")) { model.add(.input) }.keyboardShortcut("i", modifiers: [.command, .shift])
            Button(L("Ny nettside-cue")) { model.add(.web) }.keyboardShortcut("w", modifiers: [.command, .shift])
            Divider()
            Button(L("Dupliser")) { model.duplicateSelected() }.keyboardShortcut("d")
            Button(L("Slett")) { model.deleteSelected() }.keyboardShortcut(.delete)
            Button(L("Flytt opp")) { model.moveSelected(-1) }.keyboardShortcut(.upArrow)
            Button(L("Flytt ned")) { model.moveSelected(1) }.keyboardShortcut(.downArrow)
            Button(L("Nummerer scenen på nytt (1, 2, 3)")) { model.renumber() }
            Divider()
            Button(L("Pause / fortsett alt")) { model.togglePause() }.keyboardShortcut("p")
            Button(L("Slipp loop (devamp) i valgt cue")) { model.releaseSelected() }
            Divider()
            Button(L("Showmodus (lås/lås opp redigering)")) { model.showMode.toggle() }.keyboardShortcut("l")
            Button(model.rehearsalMode ? L("Øvelsesmodus: slå av") : L("Øvelsesmodus (hopp over merkede cuer)")) { model.rehearsalMode.toggle() }.keyboardShortcut("r")
            Divider()
            Button(L("Vis/skjul utgang")) { model.output.toggle() }.keyboardShortcut("u", modifiers: [.command, .shift])
            Button(L("Knappepanel")) { model.showButtonPanel() }.keyboardShortcut("k")
            Button(L("Bytt tema")) { model.settings.theme = model.settings.theme.next }.keyboardShortcut("t", modifiers: [.command, .shift])
            Divider()
            Button(L("Zoom inn")) { model.zoom(1) }.keyboardShortcut("+")
            Button(L("Zoom ut")) { model.zoom(-1) }.keyboardShortcut("-")
            Button(L("Vanlig størrelse (100 %)")) { model.zoom(0) }
        }
    }
}

/// «Om ShowCue»: versjon, opphavsrett, at det ikke gis garanti (GPL 3, punkt 5d) og lisensene som følger med.
enum AboutPanel {
    static let copyright = "Copyright © 2026 Trond Morset"
    static let source = "https://github.com/trondmorset-lab/Showcue-"

    static func show() {
        var text = L("ShowCue er fri programvare: du kan dele det videre og endre det under vilkårene i GNU General Public License versjon 3. ")
            + L("Programmet leveres UTEN NOEN FORM FOR GARANTI, heller ikke underforstått garanti for salgbarhet eller egnethet for et bestemt formål.")
            + "\n\n" + L("Kildekode: {0}", source)
        if let url = Bundle.main.url(forResource: "THIRD-PARTY-NOTICES", withExtension: "txt"),
           let notices = try? String(contentsOf: url, encoding: .utf8) {
            text += "\n\n" + notices
        }
        let credits = NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .regular),
            .foregroundColor: NSColor.labelColor,
        ])
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: credits,
            NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): copyright,
        ])
        NSApp.activate(ignoringOtherApps: true)
    }
}
