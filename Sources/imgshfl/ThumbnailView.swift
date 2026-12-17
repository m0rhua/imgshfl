import SwiftUI
import imgshflCore

/// A single, click-through layer above the workspace keeps the table's row heights fixed.
struct PreviewLayer: NSViewRepresentable {
    let host: PreviewHost

    func makeNSView(context: Context) -> PreviewHost { host }
    func updateNSView(_ view: PreviewHost, context: Context) {}
}

final class PreviewHost: NSView {
    private weak var owner: ThumbnailImageView?
    private var card: NSView?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func present(_ image: CGImage, from thumbnail: ThumbnailImageView) {
        guard let window, window === thumbnail.window, window.isKeyWindow,
              !thumbnail.visibleRect.isEmpty else { return }
        let anchor = convert(thumbnail.bounds, from: thumbnail)
        let area = bounds.insetBy(dx: 8, dy: 8)
        let width = min(300, area.maxX - anchor.maxX - 10)
        let height = min(300, area.height)
        guard width >= 100, height >= 100 else { return }
        let scale = min((width - 16) / CGFloat(image.width), (height - 16) / CGFloat(image.height))
        let size = CGSize(width: ceil(CGFloat(image.width) * scale) + 16,
                          height: ceil(CGFloat(image.height) * scale) + 16)
        var vertical = area
        if let clip = thumbnail.enclosingScrollView?.contentView {
            let viewport = convert(clip.bounds, from: clip).intersection(area)
            if viewport.height >= size.height { vertical = viewport }
        }
        let origin = CGPoint(x: anchor.maxX + 8,
                             y: min(max(vertical.minY, anchor.midY - size.height / 2), vertical.maxY - size.height))
        let view = NSHostingView(rootView: Image(decorative: image, scale: 1)
            .resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 6)).padding(8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.separator, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.20), radius: 5, y: 2)
            .padding(8).accessibilityHidden(true))
        view.frame = CGRect(origin: origin, size: size).insetBy(dx: -8, dy: -8).integral
        card?.removeFromSuperview()
        owner = thumbnail
        card = view
        addSubview(view)
    }

    func dismiss(from thumbnail: ThumbnailImageView) {
        guard owner === thumbnail else { return }
        card?.removeFromSuperview()
        card = nil
        owner = nil
    }
}

struct ThumbnailView: NSViewRepresentable {
    let source: ImagePreviewSource?
    let host: PreviewHost

    func makeNSView(context: Context) -> ThumbnailImageView {
        let view = ThumbnailImageView()
        view.host = host
        view.imageScaling = .scaleProportionallyUpOrDown
        view.addTrackingArea(NSTrackingArea(rect: .zero,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: view, userInfo: nil))
        return view
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ThumbnailImageView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 32, height: 32))
    }

    func updateNSView(_ view: ThumbnailImageView, context: Context) {
        if view.source != source { view.source = source }
    }

    static func dismantleNSView(_ view: ThumbnailImageView, coordinator: ()) {
        view.source = nil
    }
}

final class ThumbnailImageView: NSImageView {
    private static let loader = ImagePreviewLoader()
    private var loading: Task<Void, Never>?
    private var hovering: Task<Void, Never>?
    weak var host: PreviewHost?
    var source: ImagePreviewSource? { didSet { reload() } }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        reload()
    }

    private func reload() {
        dismiss()
        loading?.cancel()
        image = NSImage(systemSymbolName: "photo", accessibilityDescription: nil)
        guard window != nil, let source else { return }
        loading = Task { [weak self] in
            guard let result = await Self.loader.load(source), !Task.isCancelled else { return }
            self?.image = NSImage(cgImage: result, size: .zero)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        dismiss()
        guard let source, let window else { return }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(environmentChanged(_:)), name: NSWindow.didResignKeyNotification, object: window)
        center.addObserver(self, selector: #selector(environmentChanged(_:)), name: NSWindow.didResizeNotification, object: window)
        if let clip = enclosingScrollView?.contentView {
            center.addObserver(self, selector: #selector(environmentChanged(_:)), name: NSView.boundsDidChangeNotification, object: clip)
        }
        hovering = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, let result = await Self.loader.load(source, enlarged: true),
                  !Task.isCancelled, let self else { return }
            host?.present(result, from: self)
        }
    }

    override func mouseExited(with event: NSEvent) { dismiss() }

    @objc private func environmentChanged(_ note: Notification) { dismiss() }

    private func dismiss() {
        hovering?.cancel()
        hovering = nil
        host?.dismiss(from: self)
        for name in [NSWindow.didResignKeyNotification, NSWindow.didResizeNotification,
                     NSView.boundsDidChangeNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
    }
}
