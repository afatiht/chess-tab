import ChessCore
#if os(WASI)
import FoundationEssentials
#else
import Foundation
#endif

/// Defterdeki bir maç; ekrana hazır.
public struct PlayedGame: Identifiable, Sendable, Hashable {
    public enum Outcome: String, Sendable, CaseIterable {
        case win, draw, loss
        /// Rozetteki tek harf
        public var letter: String { self == .win ? "G" : self == .draw ? "B" : "M" }
        public var title: String { self == .win ? "Galibiyet" : self == .draw ? "Beraberlik" : "Mağlubiyet" }
    }

    public let id: String
    /// Oyuncunun kaçıncı maçı
    public let number: Int
    public let opponent: Opponent
    public let outcome: Outcome
    /// Puan değişimi; puansız maçta nil
    public let change: Int?
    /// Maçtan sonraki puan
    public let rating: Int
    /// Yüzde; koç kapalıysa ya da maç eskiyse nil
    public let accuracy: Int?
    public let moves: Int?
    /// "28 Ara 21:40"
    public let when: String
    /// "Beyaz · 34 hamle · mat"
    public let detail: String

    /// "24. maç · 28 Ara 21:40 · Halim Usta"
    public var caption: String { "\(number). maç · \(when) · \(opponent.name)" }
}

/// Oyuncunun gelişimi: derecesi, puanının ve isabetinin seyri, maçları.
public struct PlayerProgress: Sendable, Equatable {
    /// Gelişimin bakılabilecek dönemleri: son şu kadar maç; nil: hepsi
    public var spans: [Int?] { [10, 30, 100].filter { $0 < earlier.count - 1 + games.count } + [nil] }
    /// Seçim yapılmamışken gösterilen dönem
    public var usualSpan: Int? { spans.contains(30) ? 30 : nil }
    public static func title(of span: Int?) -> String { span.map { "Son \($0)" } ?? "Tümü" }

    /// Bilinen maçlar, eskiden yeniye
    public private(set) var games: [PlayedGame] = []
    /// Tek tek bilinmeyen eski maçlardan kalan puanlar; en az bir öğe, sonuncusu ilk bilinen maçtan önceki puandır.
    public private(set) var earlier = [PlayerStats().rating]
    public private(set) var stats = PlayerStats()

    init() {}

    init(stats: PlayerStats, games known: [(id: String, entry: HistoryEntry)], now: Date) {
        self.stats = stats
        let year = LocalTime.year(of: now)
        // Puan bugünden geriye yürütülür; böylece seyir hep şimdiki puanda biter.
        var rating = stats.rating
        var list: [PlayedGame] = []
        list.reserveCapacity(known.count)
        for (offset, (id, entry)) in known.enumerated().reversed() {
            let parts = [entry.color.map { $0 == .white ? "Beyaz" : "Siyah" }, entry.moves.map { "\($0) hamle" }, entry.ending?.text]
            list.append(PlayedGame(
                id: id, number: max(known.count, stats.games) - (known.count - 1 - offset), opponent: Opponent.with(id: entry.opponentID),
                outcome: entry.points == 2 ? .win : entry.points == 1 ? .draw : .loss, change: entry.delta, rating: max(PlayerStats.minimumRating, rating),
                accuracy: entry.accuracy, moves: entry.moves, when: LocalTime.stamp(Date(timeIntervalSince1970: Double(entry.at) / 1000), year: year),
                detail: parts.compactMap { $0 }.joined(separator: " · ")))
            rating -= entry.delta ?? 0
        }
        games = list.reversed()
        earlier = stats.ratingHistory.dropLast(known.filter { $0.entry.delta != nil }.count)
        // Katlanmış geçmişin başına eklenen tepe değer sıraya ait değildir; bir maç puanı bu kadar değiştirmez.
        if earlier.count > 1, abs(earlier[0] - earlier[1]) > 40 { earlier.removeFirst() }
        if earlier.isEmpty || known.count >= stats.games { earlier = [max(PlayerStats.minimumRating, rating)] }
    }

    // MARK: Derece
    public var rank: Rank { Rank.of(stats.rating) }
    public var best: Int { max(stats.rating, stats.ratingHistory.max() ?? 0, games.map(\.rating).max() ?? 0) }
    /// "Başkalfa için 88 puan daha gerekiyor."
    public var rankNote: String {
        guard let next = rank.next else { return "En üst derecedesin." }
        return "\(next.name) için \(next.floor - stats.rating) puan daha gerekiyor."
    }
    /// Puanın ne kadar oturduğu; oturduysa nil
    public var settlingNote: String? {
        let left = PlayerStats.quickGames - stats.games
        return left > 0 && stats.games > 0 ? "Puanın yeni oturuyor: \(left) maç daha hızlı değişecek." : nil
    }

    // MARK: Dönem

    /// Dönemin grafikleri ve rakamları
    public struct Slice: Sendable, Equatable {
        public struct Point: Identifiable, Sendable, Equatable {
            /// Dönemdeki sırası; 0 dönemin başlangıcı
            public let id: Int
            public let rating: Int
            /// Bu puanı getiren maç; dönemin başlangıcında ve tek tek bilinmeyen maçta nil
            public let game: PlayedGame?
            public var caption: String { game?.caption ?? (id == 0 ? "Dönemin başı" : "Eski bir maç") }
        }
        public struct Accuracy: Identifiable, Sendable, Equatable {
            /// `Point.id` ile aynı sıra; iki grafik aynı hizadadır.
            public let id: Int
            public let value: Int
            /// Bu ve önceki dört maçın ortalaması
            public let trend: Double
        }

        public let points: [Point]
        public let accuracies: [Accuracy]
        /// Dönemin ilk ve son maçının sırası
        public let first, last: Int
        public let wins, draws, losses: Int
        /// Puanın dönem boyunca değişimi
        public let change: Int
        public let averageAccuracy: Int?
        public let averageMoves: Int?

        public var games: Int { wins + draws + losses }
        /// Alınan puanın alınabilecek olana oranı; beraberlik yarım sayılır.
        public var score: Int? { games > 0 ? Int((100 * (Double(wins) + Double(draws) / 2) / Double(games)).rounded()) : nil }
        /// Puan grafiğinin düşey sınırları; kenarlarda pay bırakır.
        public var range: ClosedRange<Int> {
            let ratings = points.map(\.rating)
            return (ratings.min() ?? 800) - 20 ... (ratings.max() ?? 800) + 20
        }
        /// Grafiğin içinden geçen derece sınırı
        public struct Threshold: Identifiable, Sendable, Equatable {
            public let rank: Rank
            /// Adı sağ uca yazılır: solda eğrinin üstüne binerdi.
            public let isTrailing: Bool
            public var id: Int { rank.floor }
        }
        public var thresholds: [Threshold] {
            let range = range, edge = max(1, points.count * 3 / 10)
            return Rank.all.filter { $0.floor > range.lowerBound && $0.floor < range.upperBound }.map { rank in
                // Yazı çizginin hemen üstünde, genişliğin üçte birinden kısadır.
                let covered = rank.floor...rank.floor + (range.upperBound - range.lowerBound) / 8
                func hits(_ part: ArraySlice<Point>) -> Int { part.filter { covered.contains($0.rating) }.count }
                return Threshold(rank: rank, isTrailing: hits(points.prefix(edge)) > hits(points.suffix(edge)))
            }
        }
        /// Puan ekseninde yazılan değerler
        public var ticks: [Int] {
            let span = range.upperBound - range.lowerBound, step = [10, 20, 50, 100, 200, 500].first { span / $0 <= 4 } ?? 1000
            return Array(stride(from: (range.lowerBound + step - 1) / step * step, through: range.upperBound, by: step))
        }
        /// İsabet grafiği en düşük değerin altından yüzde yüze uzanır.
        public var accuracyRange: ClosedRange<Int> { max(0, ((accuracies.map(\.value).min() ?? 50) - 5) / 10 * 10) ... 100 }
        public var accuracyTicks: [Int] {
            let step = accuracyRange.lowerBound >= 70 ? 10 : accuracyRange.lowerBound >= 40 ? 20 : 25
            return Array(stride(from: 100, through: accuracyRange.lowerBound, by: -step).reversed())
        }
    }

    public func slice(_ span: Int?) -> Slice {
        let shown = Array(span.map { games.suffix($0) } ?? games[...])
        var ratings: [(Int, PlayedGame?)] = earlier.map { ($0, nil) } + games.map { ($0.rating, $0) }
        if let span { ratings = ratings.suffix(span + 1) }
        let points = ratings.enumerated().map { Slice.Point(id: $0.offset, rating: $0.element.0, game: $0.offset == 0 ? nil : $0.element.1) }

        var accuracies: [Slice.Accuracy] = []
        for point in points {
            guard let value = point.game?.accuracy else { continue }
            let recent = accuracies.suffix(4).map(\.value) + [value]
            accuracies.append(.init(id: point.id, value: value, trend: Double(recent.reduce(0, +)) / Double(recent.count)))
        }
        func average(_ values: [Int]) -> Int? {
            values.isEmpty ? nil : Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
        }
        func count(_ outcome: PlayedGame.Outcome) -> Int { shown.filter { $0.outcome == outcome }.count }
        // Bütün dönemde toplamlar tek tek bilinmeyen maçları da sayar.
        let isWhole = shown.count == games.count && (span ?? .max) >= stats.games
        return Slice(points: points, accuracies: accuracies, first: min(stats.games, stats.games - points.count + 2), last: stats.games,
                     wins: isWhole ? stats.wins : count(.win), draws: isWhole ? stats.draws : count(.draw), losses: isWhole ? stats.losses : count(.loss),
                     change: stats.rating - (isWhole ? PlayerStats().rating : points[0].rating),
                     averageAccuracy: average(accuracies.map(\.value)), averageMoves: average(shown.compactMap(\.moves)))
    }

    // MARK: Rakipler

    public struct Rivalry: Identifiable, Sendable, Equatable {
        public let opponent: Opponent
        public let wins, draws, losses: Int
        public var id: String { opponent.id }
        public var games: Int { wins + draws + losses }
    }

    /// Müdavimlere karşı sonuçlar, güçlerine göre
    public var rivalries: [Rivalry] {
        Opponent.all.map { opponent in
            let met = games.filter { $0.opponent.id == opponent.id }
            func count(_ outcome: PlayedGame.Outcome) -> Int { met.filter { $0.outcome == outcome }.count }
            return Rivalry(opponent: opponent, wins: max(count(.win), stats.winsByOpponent[opponent.id] ?? 0), draws: count(.draw), losses: count(.loss))
        }
    }
    /// Eski maçların beraberlik ve yenilgileri rakiplere ayrılamıyorsa bunu söyler.
    public var rivalryNote: String? {
        let known = rivalries.reduce(0) { $0 + $1.games }
        return known < stats.games ? "En eski maçlarının beraberlik ve yenilgileri rakiplere ayrılamadı; yalnız toplamda sayılıyor." : nil
    }
}
