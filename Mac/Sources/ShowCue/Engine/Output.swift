import AppKit
import AVFoundation
import QuartzCore
import PDFKit
import WebKit

/// Et synlig lag på utgangen som kan fades og fjernes (bilde, video, nettside).
protocol VisualLayers: AnyObject {
    func setOpacity(_ value: Float, duration: Double, curve: FadeCurve)
    func remove()
}

extension VisualLayers {
    func setOpacity(_ value: Float, duration: Double) { setOpacity(value, duration: duration, curve: .db) }
}

/// Setter gjennomsiktigheten til et lag, med fade over `duration` sekunder fra det som vises nå (eller fra verdien i modellen hvis
/// laget ikke er tegnet ennå). Bruker en eksplisitt animasjon: en implisitt endring av et lag som nettopp er lagt til animeres ikke,
/// så fade inn gikk rett på.
func animateOpacity(_ l: CALayer, to value: Float, duration: Double, curve: FadeCurve) {
    let from = l.presentation()?.opacity ?? l.opacity
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    l.opacity = value
    CATransaction.commit()
    l.removeAnimation(forKey: "fade")
    guard duration > 0, from != value else { return }
    let a = CABasicAnimation(keyPath: "opacity")
    a.fromValue = from
    a.toValue = value
    a.duration = duration
    a.timingFunction = CAMediaTimingFunction(name: curve == .sCurve ? .easeInEaseOut : .linear)
    l.add(a, forKey: "fade")
}

/// To like lag: ett i utgangsvinduet (projektor) og ett i forhåndsvisningen i hovedvinduet.
final class LayerPair: VisualLayers {
    let output: CALayer
    let preview: CALayer

    init(output: CALayer, preview: CALayer) {
        self.output = output
        self.preview = preview
    }

    func setOpacity(_ value: Float, duration: Double, curve: FadeCurve) {
        for l in [output, preview] { animateOpacity(l, to: value, duration: duration, curve: curve) }
    }

    func remove() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        output.removeFromSuperlayer()
        preview.removeFromSuperlayer()
        CATransaction.commit()
    }
}

/// Utgangen for video, bilde og PDF: et vindu på valgt skjerm (eller et vanlig vindu) + forhåndsvisning.
final class OutputCompositor: NSObject, ObservableObject, NSWindowDelegate {
    let previewRoot = CALayer()
    /// Størrelsen forhåndsvisningen i hovedvinduet har (meldes av visningen). Brukes til lag som legges til før visningen er tegnet.
    var previewSize = CGSize(width: 300, height: 169)
    private var previewBounds: CGRect {
        let b = previewRoot.bounds
        return b.width > 1 && b.height > 1 ? b : CGRect(origin: .zero, size: previewSize)
    }
    private let outputRoot = CALayer()
    private var window: NSWindow?
    private var screenIndex = -1
    /// Nettsider ligger som egne visninger over bildelagene i utgangsvinduet.
    private var webViews: [WKWebView] = []
    @Published private(set) var isVisible = false

    override init() {
        super.init()
        for r in [previewRoot, outputRoot] {
            r.backgroundColor = NSColor.black.cgColor
            r.masksToBounds = true
            r.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        }
    }

    static func screenNames() -> [String] {
        NSScreen.screens.enumerated().map { i, s in
            let f = s.frame
            return L("Skjerm {0}: {1} – {2}×{3}", i + 1, s.localizedName, Int(f.width), Int(f.height)) + (i == 0 ? L(" (hovedskjerm)") : "")
        }
    }

    func configure(screen: Int) {
        screenIndex = screen
        if let w = window {
            let wasVisible = w.isVisible
            w.orderOut(nil)
            window = nil
            if wasVisible { ensureVisible() }
        }
    }

    func ensureVisible() {
        if window == nil { window = makeWindow() }
        window?.orderFront(nil)
        isVisible = true
    }

    func hide() {
        window?.orderOut(nil)
        isVisible = false
    }

    func toggle() {
        if let w = window, w.isVisible { w.orderOut(nil); isVisible = false } else { ensureVisible() }
    }

    private func makeWindow() -> NSWindow {
        let screens = NSScreen.screens
        let full = screenIndex >= 0 && screenIndex < screens.count
        let rect = full ? screens[screenIndex].frame : NSRect(x: 200, y: 200, width: 960, height: 540)
        let w = NSWindow(contentRect: rect,
                         styleMask: full ? [.borderless] : [.titled, .closable, .resizable, .miniaturizable],
                         backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.title = L("ShowCue – utgang")
        w.backgroundColor = .black
        w.delegate = self
        let container = NSView(frame: NSRect(origin: .zero, size: rect.size))
        container.wantsLayer = true
        let view = NSView(frame: container.bounds)
        view.layer = outputRoot
        view.wantsLayer = true
        view.autoresizingMask = [.width, .height]
        outputRoot.frame = view.bounds
        container.addSubview(view)
        for web in webViews { web.frame = container.bounds; container.addSubview(web) }
        w.contentView = container
        if full {
            w.setFrame(screens[screenIndex].frame, display: true)
            w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.hidesOnDeactivate = false
        }
        return w
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil) // lukking skjuler bare vinduet
        isVisible = false
        return false
    }

    // MARK: Lag

    static func gravity(_ s: VisualStretch) -> CALayerContentsGravity {
        switch s {
        case .uniform: return .resizeAspect
        case .uniformToFill: return .resizeAspectFill
        case .fill: return .resize
        case .none: return .center
        }
    }

    static func videoGravity(_ s: VisualStretch) -> AVLayerVideoGravity {
        switch s {
        case .uniform, .none: return .resizeAspect
        case .uniformToFill: return .resizeAspectFill
        case .fill: return .resize
        }
    }

    private func attach(_ make: () -> CALayer) -> LayerPair {
        ensureVisible()
        let o = make(), p = make()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (l, root) in [(o, outputRoot), (p, previewRoot)] {
            l.frame = root === previewRoot ? previewBounds : root.bounds
            l.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            l.opacity = 0
            root.addSublayer(l)
        }
        CATransaction.commit()
        return LayerPair(output: o, preview: p)
    }

    func addImage(_ image: CGImage?, stretch: VisualStretch) -> LayerPair {
        attach {
            let l = CALayer()
            l.contents = image
            l.contentsGravity = OutputCompositor.gravity(stretch)
            l.minificationFilter = .trilinear
            l.magnificationFilter = .linear
            return l
        }
    }

    /// Nettside: vises direkte i utgangsvinduet, og som et bilde (oppdatert fire ganger i sekundet) i forhåndsvisningen.
    func addWeb(_ url: URL, onError: @escaping (String) -> Void) -> WebLayers {
        ensureVisible()
        let web = WKWebView(frame: window?.contentView?.bounds ?? .zero)
        web.autoresizingMask = [.width, .height]
        web.alphaValue = 0
        if let c = window?.contentView { c.addSubview(web) }
        webViews.append(web)
        let preview = CALayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.frame = previewBounds
        preview.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        preview.contentsGravity = .resizeAspect
        preview.opacity = 0
        previewRoot.addSublayer(preview)
        CATransaction.commit()
        let layers = WebLayers(web: web, preview: preview, onError: onError) { [weak self] w in self?.webViews.removeAll { $0 === w } }
        if url.isFileURL { web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent()) }
        else { web.load(URLRequest(url: url)) }
        return layers
    }

    func addVideo(_ player: AVPlayer, stretch: VisualStretch) -> LayerPair {
        attach {
            let l = AVPlayerLayer(player: player)
            l.videoGravity = OutputCompositor.videoGravity(stretch)
            l.backgroundColor = NSColor.clear.cgColor
            return l
        }
    }
}

/// En nettside på utgangen: fades med vinduets gjennomsiktighet, forhåndsvisningen er et øyeblikksbilde.
final class WebLayers: NSObject, VisualLayers, WKNavigationDelegate {
    private let web: WKWebView
    private let preview: CALayer
    private let onError: (String) -> Void
    private let onRemove: (WKWebView) -> Void
    private var timer: Timer?

    init(web: WKWebView, preview: CALayer, onError: @escaping (String) -> Void, onRemove: @escaping (WKWebView) -> Void) {
        self.web = web; self.preview = preview; self.onError = onError; self.onRemove = onRemove
        super.init()
        web.navigationDelegate = self
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.snapshot() }
    }

    private func snapshot() {
        web.takeSnapshot(with: nil) { [weak self] image, _ in
            guard let self, let img = image else { return }
            var rect = NSRect(origin: .zero, size: img.size)
            let cg = img.cgImage(forProposedRect: &rect, context: nil, hints: nil)
            CATransaction.begin(); CATransaction.setDisableActions(true)
            self.preview.contents = cg
            CATransaction.commit()
        }
    }

    func setOpacity(_ value: Float, duration: Double, curve: FadeCurve) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = max(0, duration)
            ctx.timingFunction = CAMediaTimingFunction(name: curve == .sCurve ? .easeInEaseOut : .linear)
            web.animator().alphaValue = CGFloat(value)
        }
        animateOpacity(preview, to: value, duration: duration, curve: curve)
    }

    func remove() {
        timer?.invalidate()
        timer = nil
        web.stopLoading()
        web.navigationDelegate = nil
        web.removeFromSuperview()
        onRemove(web)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        preview.removeFromSuperlayer()
        CATransaction.commit()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { onError(error.localizedDescription) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { onError(error.localizedDescription) }
}

/// Laster og cacher bilder og PDF-sider, så GO blir umiddelbar.
final class MediaCache {
    static let shared = MediaCache()
    private var cache: [String: CGImage] = [:]
    private var pageCounts: [String: Int] = [:]
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "showcue.media", qos: .userInitiated)
    var pdfWidth: CGFloat = 1920

    private func key(_ path: String, _ page: Int) -> String { "\(path)#\(page)" }

    func cached(path: String, page: Int = 0) -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        return cache[key(path, page)]
    }

    /// Henter bildet (fra cache, ellers lastes det synkront).
    func image(path: String, page: Int = 0) -> CGImage? {
        if let c = cached(path: path, page: page) { return c }
        let img = page > 0 ? MediaCache.renderPdf(path: path, page: page, width: pdfWidth) : MediaCache.loadImage(path)
        if let img { lock.lock(); cache[key(path, page)] = img; lock.unlock() }
        return img
    }

    func preload(_ cues: [Cue]) {
        let items = cues.compactMap { c -> (String, Int)? in
            if c.type == .image { return (c.filePath, 0) }
            if c.type == .pdf { return (c.filePath, c.page) }
            return nil
        }.filter { FileManager.default.fileExists(atPath: $0.0) }
        queue.async { [weak self] in items.forEach { _ = self?.image(path: $0.0, page: $0.1) } }
    }

    /// Laster bildet i bakgrunnen (f.eks. neste lysbilde), så det er klart når det skal vises.
    func prefetch(path: String, page: Int = 0) {
        guard cached(path: path, page: page) == nil, FileManager.default.fileExists(atPath: path) else { return }
        queue.async { [weak self] in _ = self?.image(path: path, page: page) }
    }

    /// Antall sider i en PDF (huskes; 0 hvis fila ikke kan leses).
    func pdfPageCount(_ path: String) -> Int {
        lock.lock()
        if let n = pageCounts[path] { lock.unlock(); return n }
        lock.unlock()
        let n = PDFDocument(url: URL(fileURLWithPath: path))?.pageCount ?? 0
        lock.lock(); pageCounts[path] = n; lock.unlock()
        return n
    }

    func clear() { lock.lock(); cache.removeAll(); pageCounts.removeAll(); lock.unlock() }

    static func loadImage(_ path: String) -> CGImage? {
        guard let img = NSImage(contentsOfFile: path) else { return nil }
        var rect = NSRect(origin: .zero, size: img.size)
        return img.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }

    static func renderPdf(path: String, page: Int, width: CGFloat) -> CGImage? {
        guard let doc = PDFDocument(url: URL(fileURLWithPath: path)), page >= 1, page <= doc.pageCount,
              let p = doc.page(at: page - 1) else { return nil }
        let bounds = p.bounds(for: .mediaBox)
        guard bounds.width > 0 else { return nil }
        let scale = width / bounds.width
        let size = CGSize(width: width, height: (bounds.height * scale).rounded())
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -bounds.minX, y: -bounds.minY)
        p.draw(with: .mediaBox, to: ctx)
        return ctx.makeImage()
    }
}
