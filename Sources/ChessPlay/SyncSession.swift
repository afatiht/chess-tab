import ChessCore
#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import Observation

/// İki Mac'te ayrı ayrı ilerlemiş maçlar; hangisinin süreceğini kullanıcı seçer.
public struct SyncConflict: Equatable, Sendable {
    public struct Side: Equatable, Sendable {
        public var opponent: Opponent
        public var moveCount: Int
        public var updatedAt: Date
        public var isFinished: Bool

        init(_ game: SyncGame) {
            opponent = Opponent.with(id: game.opponentID)
            moveCount = (game.moves.count + 1) / 2
            updatedAt = Date(timeIntervalSince1970: Double(game.updatedAt) / 1000)
            isFinished = game.isFinished
        }
    }
    public var local: Side
    public var remote: Side
}

/// `GameStore` ile röledeki ortak yükü eşit tutan durum makinesi. Ağdan habersizdir: taşıyıcı gelenleri bildirir,
/// `needsPut` çağrılınca `takePut()` ile gidecek yükü alır.
@MainActor @Observable public final class SyncSession {
    public private(set) var conflict: SyncConflict?
    /// Yük sınırına sığmıyor ya da gelen maç bu sürümde oynanamıyor; o sürece hiçbir şeyin üstüne yazılmaz.
    public private(set) var problem: String?
    /// Buradaki her şey rölede ve hiçbir karar beklenmiyor
    public private(set) var isSettled = false

    @ObservationIgnored public var needsPut: (() -> Void)?
    @ObservationIgnored private let store: GameStore
    @ObservationIgnored private var rev = 0
    @ObservationIgnored private var isOnline = false
    /// Rölede olduğu bilinen son yük; oda boşsa nil
    @ObservationIgnored private var remote: SyncPayload?
    @ObservationIgnored private var isRemoteReadable = true
    @ObservationIgnored private var inFlight: SyncPayload?
    @ObservationIgnored private var pending: Task<Void, Never>?

    /// `sharing`: anahtar bu cihazda yeni (oluşturuldu ya da girildi).
    public init(store: GameStore, sharing: Bool) {
        self.store = store
        store.startSyncing(sharing: sharing)
        store.onChange = { [weak self] in self?.localChanged() }
    }

    /// Senkron kapatılırken.
    public func end() {
        pending?.cancel()
        store.onChange = nil
        store.stopSyncing()
        disconnected()
        conflict = nil
        remote = nil
        needsPut = nil
    }

    // MARK: Taşıyıcıdan gelenler

    /// Odanın güncel hali (`state` ya da reddedilen yazmanın cevabı). `payload` nil: oda boş.
    public func received(rev: Int, payload: SyncPayload?, rejectingPut: Bool = false) {
        isOnline = true
        self.rev = rev
        remote = payload
        isRemoteReadable = payload.map { $0.game.match != nil } ?? true
        if rejectingPut { inFlight = nil }
        reconcile()
    }

    public func acknowledged(rev: Int) {
        guard let sent = inFlight else { return }
        inFlight = nil
        self.rev = rev
        remote = sent
        isRemoteReadable = true
        reconcile()
    }

    public func disconnected() {
        isOnline = false
        inFlight = nil
        isSettled = false
    }

    /// Bekleyen yerel değişiklik varsa hemen değerlendirir.
    func flush() { if pending != nil { reconcile() } }

    /// Gönderilecek yük; gerek kalmadıysa nil. Aynı anda tek yazma yoldadır.
    public func takePut() -> (base: Int, payload: SyncPayload)? {
        guard isOnline, inFlight == nil, problem == nil, let payload = outgoing, payload != remote else { return nil }
        inFlight = payload
        return (rev, payload)
    }

    // MARK: Karar

    public func resolve(keepingLocal: Bool) {
        guard conflict != nil, let remote else { return }
        if keepingLocal { store.keepLocal(over: remote.game) } else { store.apply(remote.game) }
        reconcile()
    }

    /// Kayıt akışının ortasında değil, o tur bittikten sonra çalışır.
    private func localChanged() {
        isSettled = false
        guard pending == nil else { return }
        pending = Task { [weak self] in
            guard !Task.isCancelled else { return }
            self?.reconcile()
        }
    }

    private var outgoing: SyncPayload? {
        // Karar beklerken yalnız defter paylaşılır; ortak maç olduğu gibi kalır.
        let game = conflict == nil ? store.syncGame : remote?.game ?? store.syncGame
        return SyncPayload(game: game, ledger: store.ledger).fitted()
    }

    private func reconcile() {
        // Buraya kadarki kayıtlar bu turda hesaba katılır.
        pending?.cancel()
        pending = nil
        guard isRemoteReadable else {
            problem = "Diğer cihazdaki oyun bu sürümde açılamıyor. ChessTab’ı güncelle."
            return
        }
        problem = nil
        if let remote {
            store.merge(remote.ledger)
            let local = store.syncGame
            var isDiverged = false
            switch SyncMerge.verdict(local: local, remote: remote.game, base: store.syncBase) {
            case .same:
                // Aynı değişiklikte ayrılan alan kalmışsa röledeki geçerlidir; iki Mac birbirinin üstüne yazıp durmaz.
                store.apply(remote.game.absorbingReviews(of: local))
            case .local(let join):
                let merged = local.absorbingReviews(of: remote.game)
                store.apply(join ? merged.joined(with: remote.game) : merged)
            case .remote:
                store.apply(remote.game.absorbingReviews(of: local))
            case .conflict:
                isDiverged = true
            }
            if !isDiverged {
                store.markSynced(remote.game.edit)
                store.recordMissingResult()
            }
            let next = isDiverged ? SyncConflict(local: .init(store.syncGame), remote: .init(remote.game)) : nil
            if conflict != next { conflict = next }
        } else if conflict != nil {
            conflict = nil
        }
        // Uygulama sırasında oluşan kayıtlar da aşağıdaki karşılaştırmanın içinde.
        pending?.cancel()
        pending = nil
        guard isOnline else { return }
        guard let payload = outgoing else {
            problem = "Eşitlenecek veri sınırı aştı."
            return
        }
        let isClean = payload == remote
        isSettled = isClean && conflict == nil && inFlight == nil
        if !isClean, inFlight == nil { needsPut?() }
    }
}
