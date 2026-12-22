import AppKit
import SwiftUI

/// Uygulamayı öne getirmeden klavye odağı alabilen çerçevesiz panel.
final class FloatingPanel: NSPanel {
    var onEscape: (() -> Void)?
    /// Başlığından sürüklenmeye başlandı
    var onDragStart: (() -> Void)?

    init(size: CGSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "ChessTab"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        tabbingMode = .disallowed
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Yerleşimi PanelPlacement belirler; AppKit ayrıca düzeltmesin.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// Uygulama etkin olmasa da ⌘C, ⌘V, ⌘Z gibi menü kısayolları çalışsın.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        guard event.modifierFlags.contains(.command) else { return false }
        return NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false
    }

    // Görünümlerin işlemediği Esc buraya düşer.
    override func cancelOperation(_ sender: Any?) { onEscape?() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape?() } else { super.keyDown(with: event) }
    }
}

/// Panel başka uygulama öndeyken de ilk tıklamada tepki verir.
final class PanelHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Başlığın arkasına konur: boş yerinden tutulunca pencereyi taşır.
/// Sabitlenmemiş panel sürüklenince menü çubuğundan kopar ve sabitlenir.
struct WindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        private var downEvent: NSEvent?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) { downEvent = event }
        override func mouseUp(with event: NSEvent) { downEvent = nil }

        override func mouseDragged(with event: NSEvent) {
            guard let start = downEvent, let window else { return }
            let distance = hypot(event.locationInWindow.x - start.locationInWindow.x,
                                 event.locationInWindow.y - start.locationInWindow.y)
            guard distance > 4 else { return }
            downEvent = nil
            (window as? FloatingPanel)?.onDragStart?()
            window.performDrag(with: start)
        }
    }
}
