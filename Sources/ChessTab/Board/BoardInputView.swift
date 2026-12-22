import AppKit
import SwiftUI

/// Fare girdisi. AppKit kullanılır çünkü sağ düğmeyle sürükleme, etkin olmayan panelde ilk tıklama
/// ve "arka plandan tutup pencereyi taşıma"nın engellenmesi SwiftUI hareketleriyle güvenilir değildir.
struct BoardInputView: NSViewRepresentable {
    let model: BoardInteraction
    let geometry: BoardGeometry
    let onPress: () -> Void

    func makeNSView(context: Context) -> BoardInputNSView {
        let view = BoardInputNSView()
        view.setAccessibilityElement(false)
        configure(view)
        return view
    }
    func updateNSView(_ view: BoardInputNSView, context: Context) { configure(view) }

    private func configure(_ view: BoardInputNSView) {
        view.model = model
        view.geometry = geometry
        view.onPress = onPress
    }
}

final class BoardInputNSView: NSView {
    var model: BoardInteraction?
    var geometry: BoardGeometry?
    var onPress: (() -> Void)?
    /// Control + tıklama da çizim sayılır; bırakılana dek kip korunur.
    private var isAnnotating = false
    private var hasTrackingArea = false

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func point(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    override func mouseDown(with event: NSEvent) {
        guard let model, let geometry else { return }
        onPress?()
        isAnnotating = event.modifierFlags.contains(.control)
        if isAnnotating {
            model.annotateDown(at: point(event), in: geometry)
        } else {
            model.mouseDown(at: point(event), in: geometry)
        }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let model, let geometry else { return }
        if isAnnotating {
            model.annotateDragged(to: point(event), in: geometry)
        } else {
            model.mouseDragged(to: point(event), in: geometry)
            updatePointer(event)
        }
    }
    override func mouseUp(with event: NSEvent) {
        guard let model, let geometry else { return }
        if isAnnotating { model.annotateUp() } else { model.mouseUp(at: point(event), in: geometry) }
        isAnnotating = false
        updatePointer(event)
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let model, let geometry else { return }
        model.annotateDown(at: point(event), in: geometry)
    }
    override func rightMouseDragged(with event: NSEvent) {
        guard let model, let geometry else { return }
        model.annotateDragged(to: point(event), in: geometry)
    }
    override func rightMouseUp(with event: NSEvent) { model?.annotateUp() }

    // MARK: İmleç

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard !hasTrackingArea else { return } // .inVisibleRect boyut değişimini kendisi izler
        hasTrackingArea = true
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseMoved(with event: NSEvent) { updatePointer(event) }
    override func mouseExited(with event: NSEvent) { NSCursor.arrow.set() }

    private func updatePointer(_ event: NSEvent) {
        guard let model, let geometry else { return }
        switch model.pointer(at: point(event), in: geometry) {
        case .arrow: NSCursor.arrow.set()
        case .openHand: NSCursor.openHand.set()
        case .closedHand: NSCursor.closedHand.set()
        case .pointingHand: NSCursor.pointingHand.set()
        }
    }
}
