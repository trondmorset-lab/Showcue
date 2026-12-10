import SwiftUI
import AppKit
import QuartzCore

struct BottomPanels: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 5) {
            panel(L("AKTIVE CUER")) {
                if model.engine.active.isEmpty {
                    Text(L("Ingenting spiller")).foregroundColor(theme.faint).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 5) {
                            ForEach(model.engine.active) { ActiveRow(active: $0) }
                        }
                    }
                }
            }
            // Aktive cuer får mest plass; hurtigtastene har en øvre grense.
            panel(L("HURTIGTASTER"), maxWidth: 440) {
                let hot = model.cues.filter { !$0.hotkey.isEmpty }
                if hot.isEmpty {
                    Text(L("Gi en cue en hurtigtast i panelet til høyre, så dukker den opp her. Hurtigtaster starter cuen uten å flytte GO-markøren."))
                        .foregroundColor(theme.faint).multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 132), spacing: 6, alignment: .leading)],
                                  alignment: .leading, spacing: 6) {
                            ForEach(hot) { HotButton(cue: $0) }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(L("UTGANG"))
                PreviewView(engine: model.engine)
                    .frame(width: 300, height: 169)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .onTapGesture(count: 2) { model.output.toggle() }
                    .help(L("Dobbeltklikk for å vise/skjule utgangsvinduet"))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(theme.panel)
        }
        .background(theme.bg)
    }

    private func panel<C: View>(_ title: String, maxWidth: CGFloat = .infinity, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title)
            content()
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: maxWidth, maxHeight: .infinity, alignment: .topLeading)
        .background(theme.panel)
    }
}

struct ActiveRow: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.theme) var theme
    @ObservedObject var active: ActiveCue

    var body: some View {
        HStack(spacing: 0) {
            Text(active.cue.number).uiFont(13, design: .monospaced).foregroundColor(theme.muted).frame(width: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(active.cue.displayName).uiFont(14, weight: .semibold).lineLimit(1)
                    Spacer()
                    Text(active.stateText).uiFont(11).foregroundColor(theme.muted)
                }
                if active.canSeek {
                    // Lyd og video kan spoles mens de spiller: dra i linja, eller hopp 5 s med knappene.
                    HStack(spacing: 6) {
                        Button("⏪") { active.nudge(-5) }.buttonStyle(PanelButtonStyle()).help(L("Spol 5 sekunder tilbake"))
                        SeekBar(active: active)
                        Button("⏩") { active.nudge(5) }.buttonStyle(PanelButtonStyle()).help(L("Spol 5 sekunder fram"))
                    }
                } else {
                    ProgressBar(value: active.progress)
                }
            }
            VStack(alignment: .trailing, spacing: 0) {
                Text(active.remainingText).uiFont(18, weight: .bold, design: .monospaced).foregroundColor(theme.running)
                Text(active.elapsedText).uiFont(11.5, design: .monospaced).foregroundColor(theme.muted)
            }
            .frame(minWidth: 80, alignment: .trailing)
            .padding(.horizontal, 12)
            if active.canStep {
                // Lysbildeserie: bla til forrige / neste lysbilde.
                Button("⏮") { active.step(-1) }.buttonStyle(PanelButtonStyle()).help(L("Forrige lysbilde")).padding(.trailing, 4)
                Button("⏭") { active.step(1) }.buttonStyle(PanelButtonStyle()).help(L("Neste lysbilde")).padding(.trailing, 4)
            }
            Button("■") { active.stop(fade: AppModel.fadeOut(of: active.cue)) }
                .buttonStyle(PanelButtonStyle())
                .help(L("Stopp (med cuens fade ut)"))
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 5).fill(theme.panel2))
    }
}

/// Fremdriftslinje med håndtak som kan dras for å spole i sanntid.
struct SeekBar: View {
    @Environment(\.theme) var theme
    @ObservedObject var active: ActiveCue
    @State private var dragging = false

    var body: some View {
        GeometryReader { g in
            let len = max(active.seekLength, 0.001)
            let frac = min(1, max(0, active.scrubPosition / len))
            ZStack(alignment: .leading) {
                Capsule().fill(theme.panel3).frame(height: 6)
                Capsule().fill(theme.running).frame(width: g.size.width * frac, height: 6)
                Circle().fill(theme.text).overlay(Circle().stroke(theme.running, lineWidth: 2))
                    .frame(width: dragging ? 16 : 13, height: dragging ? 16 : 13)
                    .offset(x: g.size.width * frac - (dragging ? 8 : 6.5))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    dragging = true
                    active.scrub(to: min(1, max(0, v.location.x / max(1, g.size.width))) * len)
                }
                .onEnded { _ in dragging = false })
        }
        .frame(height: 16)
        .help(L("Dra for å spole i lyden eller videoen mens den spiller"))
    }
}

struct HotButton: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.theme) var theme
    @ObservedObject var cue: Cue

    var body: some View {
        Button { model.toggleFromPanel(cue) } label: {
            VStack(alignment: .leading, spacing: 3) {
                RoundedRectangle(cornerRadius: 1.5).fill(theme.stripe(cue.color) ?? .clear).frame(height: 3)
                Text(cue.hotkey).uiFont(13, weight: .bold, design: .monospaced).foregroundColor(theme.wait)
                Text(cue.displayName).uiFont(13).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9).padding(.vertical, 6)
            .frame(width: 132, height: 62, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 5).fill(cue.isRunning ? theme.runningRow : theme.panel3))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(cue.isRunning ? theme.running : theme.line))
        }
        .buttonStyle(.plain)
    }
}

/// Viser forhåndsvisningen fra alle utganger. Har bare standardutgangen innhold, fyller den hele ruta; ellers deles ruta
/// i like felt, ett per utgang (standard først), slik at cuer som er satt til en annen skjerm også vises.
struct PreviewView: NSViewRepresentable {
    let engine: CueEngine

    func makeNSView(context: Context) -> NSView {
        let v = PreviewHostView(engine: engine)
        v.attachRoots()
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? PreviewHostView)?.attachRoots()
    }

    /// Vanlig lagdelt visning som har forhåndsvisningenes rotlag som underlag. Rotlagene holdes på feltenes størrelse,
    /// og alle lag under dem følger med, også de som ble lagt til før visningen var tegnet.
    final class PreviewHostView: NSView {
        private let engine: CueEngine
        private var outputs: [OutputCompositor] = []
        private var timer: Timer?

        init(engine: CueEngine) {
            self.engine = engine
            super.init(frame: NSRect(x: 0, y: 0, width: 300, height: 169))
            wantsLayer = true
            layer?.masksToBounds = true
            layer?.backgroundColor = NSColor.black.cgColor
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) er ikke i bruk") }

        deinit { timer?.invalidate() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            timer?.invalidate()
            timer = nil
            if window != nil {
                // Nye utganger dukker opp når en cue bruker en ny skjerm for første gang.
                let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.attachRoots() }
                RunLoop.main.add(t, forMode: .common)
                timer = t
            }
            syncLayers()
        }

        /// Henger rotlagene under visningens eget lag (flytter dem hit hvis de hang et annet sted).
        func attachRoots() {
            let all = engine.allOutputs
            let changed = all.count != outputs.count || zip(all, outputs).contains { $0 !== $1 }
            outputs = all
            for o in all where o.previewRoot.superlayer !== layer {
                o.previewRoot.removeFromSuperlayer()
                layer?.addSublayer(o.previewRoot)
            }
            if changed || bounds.width > 1 { syncLayers() }
        }

        override func layout() {
            super.layout()
            syncLayers()
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            syncLayers()
        }

        private func syncLayers() {
            guard bounds.width > 1, bounds.height > 1, !outputs.isEmpty else { return }
            let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
            let n = CGFloat(outputs.count)
            let w = bounds.width / n
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (i, o) in outputs.enumerated() {
                let frame = CGRect(x: CGFloat(i) * w, y: 0, width: w, height: bounds.height)
                if o.previewSize != frame.size { o.previewSize = frame.size }
                if o.previewRoot.frame != frame {
                    o.previewRoot.frame = frame
                    o.previewRoot.contentsScale = scale
                    o.previewRoot.sublayers?.forEach { $0.frame = o.previewRoot.bounds; $0.contentsScale = scale }
                }
            }
            CATransaction.commit()
        }
    }
}
