import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// Sağ tıkla çizilen işaret: from == to ise halka, değilse ok.
struct BoardAnnotation: Hashable {
    var from: Square
    var to: Square
}

/// Tahtanın geçici etkileşim durumu: taş kimlikleri, sürükleme, klavye imleci, çizimler.
/// Oyun durumu değildir; kalıcı her şey `GameStore`dadır.
@MainActor @Observable final class BoardInteraction {
    struct Drag: Equatable {
        let id: Int
        let from: Square
        var location: CGPoint
    }
    enum Pointer { case arrow, openHand, closedHand, pointingHand }

    static let promotionKinds: [PieceKind] = [.queen, .rook, .bishop, .knight]

    private(set) var tracker: PieceTracker
    private(set) var drag: Drag?
    /// Sürüklenen taşın üzerinde olduğu kare. `drag.location`dan ayrı tutulur ki işaretler her piksel için yeniden çizilmesin.
    private(set) var hover: Square?
    private(set) var annotations: [BoardAnnotation] = []
    private(set) var draft: BoardAnnotation?
    private(set) var cursor: Square?
    var promotionIndex = 0

    @ObservationIgnored let store: GameStore
    @ObservationIgnored private var press: (square: Square, point: CGPoint)?

    init(store: GameStore) {
        self.store = store
        tracker = PieceTracker(board: store.displayedPosition.board)
    }

    // MARK: Animasyon

    var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func animate(_ animation: Animation, _ body: () -> Void) {
        withAnimation(reducesMotion ? nil : animation, body)
    }

    /// Mağazadaki konumu ekrana taşır; bırakma sonrası ikinci çağrı etkisizdir.
    func syncPosition() {
        var next = tracker
        guard next.sync(to: store.displayedPosition.board) else { return }
        annotations = []
        draft = nil
        if let d = drag, next.live(id: d.id)?.square != d.from { endDrag() }
        animate(.smooth(duration: 0.3)) { tracker = next }
    }

    // MARK: Sol düğme

    func mouseDown(at point: CGPoint, in geometry: BoardGeometry) {
        annotations = []
        cursor = nil
        press = geometry.square(at: point).map { (square: $0, point: point) }
    }

    func mouseDragged(to point: CGPoint, in geometry: BoardGeometry) {
        guard let press else { return }
        if drag == nil {
            guard hypot(point.x - press.point.x, point.y - press.point.y) > 3,
                  store.pendingPromotion == nil, store.canDrag(from: press.square),
                  let piece = tracker.live(at: press.square) else { return }
            store.beginDrag(from: press.square)
            drag = Drag(id: piece.id, from: press.square, location: point)
        }
        drag?.location = point
        let square = geometry.square(at: point)
        if hover != square { hover = square }
    }

    func mouseUp(at point: CGPoint, in geometry: BoardGeometry) {
        guard let press else { return }
        self.press = nil
        let target = geometry.square(at: point)
        guard let drag else {
            if target == press.square { store.tap(press.square) }
            return
        }
        var accepted = false
        if let target, target != drag.from { accepted = store.drop(from: drag.from, to: target) }
        // Bırakma ile konum aynı işlemde değişir: taş imlecin altından hedefe oturur, başlangıç karesine dönmez.
        animate(accepted ? .snappy(duration: 0.14) : .spring(duration: 0.4, bounce: 0.3)) {
            self.drag = nil
            hover = nil
            if accepted { tracker.sync(to: store.displayedPosition.board) }
        }
    }

    private func endDrag() {
        press = nil
        hover = nil
        animate(.spring(duration: 0.35, bounce: 0.2)) { drag = nil }
    }

    // MARK: Sağ düğme

    func annotateDown(at point: CGPoint, in geometry: BoardGeometry) {
        if drag != nil { return endDrag() }
        press = nil
        draft = geometry.square(at: point).map { BoardAnnotation(from: $0, to: $0) }
    }
    func annotateDragged(to point: CGPoint, in geometry: BoardGeometry) {
        if let to = geometry.square(at: point), draft != nil, draft?.to != to { draft?.to = to }
    }
    func annotateUp() {
        guard let d = draft else { return }
        draft = nil
        if let i = annotations.firstIndex(of: d) { annotations.remove(at: i) } else { annotations.append(d) }
    }

    // MARK: Terfi

    /// Konumu aynı anda eşitler; yoksa piyon bir an eski karesine dönerdi.
    func choosePromotion(_ kind: PieceKind) {
        store.choosePromotion(kind)
        syncPosition()
    }

    // MARK: İmleç görünümü

    func pointer(at point: CGPoint, in geometry: BoardGeometry) -> Pointer {
        if drag != nil { return .closedHand }
        guard store.pendingPromotion == nil, let s = geometry.square(at: point) else { return .arrow }
        if store.targets.contains(s) { return .pointingHand }
        return store.canDrag(from: s) ? .openHand : .arrow
    }

    // MARK: Klavye

    /// Tuş kullanıldıysa true; kullanılmayan tuşlar üst görünümlere kalır.
    func handleKey(_ key: KeyEquivalent, in geometry: BoardGeometry) -> Bool {
        let isPromoting = store.pendingPromotion != nil
        switch key {
        case .upArrow: return arrow(dx: 0, dy: -1, geometry)
        case .downArrow: return arrow(dx: 0, dy: 1, geometry)
        case .leftArrow: return arrow(dx: -1, dy: 0, geometry)
        case .rightArrow: return arrow(dx: 1, dy: 0, geometry)
        case .return, .space:
            if isPromoting {
                choosePromotion(Self.promotionKinds[promotionIndex])
                return true
            }
            guard let cursor else { return false }
            store.tap(cursor)
            return true
        case .escape: return clear(isPromoting)
        default: return false
        }
    }

    private func arrow(dx: Int, dy: Int, _ geometry: BoardGeometry) -> Bool {
        if let promotion = store.pendingPromotion {
            // Alttan açılan seçicide sıra ters dizilir.
            let step = dx + (geometry.row(of: promotion.to) == 0 ? dy : -dy)
            let count = Self.promotionKinds.count
            promotionIndex = (promotionIndex + step + count) % count
        } else if let cursor {
            self.cursor = geometry.neighbor(of: cursor, dx: dx, dy: dy)
        } else if dy == 0 {
            return false // imleç yokken ←/→ zaman makinesinindir; imleci ↑/↓ açar
        } else {
            cursor = store.selected ?? store.displayedPosition.kingSquare(store.playerColor)
        }
        return true
    }

    private func clear(_ isPromoting: Bool) -> Bool {
        if isPromoting { store.cancelPromotion(); return true }
        let hadSomething = store.selected != nil || store.premove != nil || cursor != nil || !annotations.isEmpty
        guard hadSomething else { return false }
        store.clearSelection()
        if let m = store.premove {
            // Tahtaya dokunmak ön hamleyi bozar; dokunuşun yaptığı seçim de geri bırakılır.
            store.tap(m.from)
            store.clearSelection()
        }
        cursor = nil
        annotations = []
        return true
    }
}
