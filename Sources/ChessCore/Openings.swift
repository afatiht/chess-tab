public struct BookMove: Sendable, Hashable {
    public var move: Move
    public var weight: Int
    public init(move: Move, weight: Int) { self.move = move; self.weight = weight }
}

public enum OpeningBook {
    /// Oynanan hamlelerde ulaşılan en derin bilinen açılışın Türkçe adı.
    public static func name(for game: Game) -> String? {
        guard game.startFEN == Position.startFEN else { return nil }
        // Kitaptan uzun süre önce çıkılmış oyunlarda boşuna arama yapılmaz.
        for position in game.positions.prefix(book.longestLine + 5).dropFirst().reversed() {
            if let name = book.entries[position.repetitionKey]?.name { return name }
        }
        return nil
    }

    /// Konumdaki kitap hamleleri (hamle sırası değişimlerini tanır).
    public static func moves(for position: Position) -> [BookMove] {
        guard let weights = book.entries[position.repetitionKey]?.weights else { return [] }
        return weights.map { BookMove(move: $0.key, weight: $0.value) }
            .sorted { ($1.weight, $0.move.uci) < ($0.weight, $1.move.uci) }
    }

    /// Hamlenin gambit ve ataklara gitme payı, 0...1.
    static func sharpness(of move: Move, in position: Position) -> Double {
        guard let entry = book.entries[position.repetitionKey], let total = entry.weights[move], total > 0 else { return 0 }
        return Double(entry.sharp[move] ?? 0) / Double(total)
    }

    /// Adında "Gambit" ya da "Atağı" geçse de sakin oyuna götüren açılışlar
    private static let quiet = ["Vezir Gambiti", "Réti", "Şah Hint Atağı", "Torre", "Taş Duvar", "Petrov Savunması: Nimzowitsch",
                                "Petrov Savunması: Steinitz"]
    private static func isSharp(_ name: String) -> Bool {
        (name.contains("Gambit") || name.contains("Atağı")) && !quiet.contains { name.hasPrefix($0) }
    }

    // MARK: Yükleme

    struct Entry {
        var name: String?
        var weights: [Move: Int] = [:]
        /// Ağırlığın gambite ya da atağa giden satırlardan gelen kısmı
        var sharp: [Move: Int] = [:]
    }

    struct Book {
        var entries: [String: Entry] = [:]
        var longestLine = 0
        /// Veri hataları; sınamalar boş olduğunu doğrular.
        var problems: [String] = []
    }

    /// İlk kullanımda bir kez, iş parçacığı güvenli biçimde kurulur.
    static let book = load(lines)

    static func load(_ text: String) -> Book {
        var book = Book()
        // Ardışık satırlar çoğunlukla aynı hamlelerle başlar; ortak kısım yeniden oynanmaz.
        var played: [Substring] = []
        var moves: [Move] = []
        var path: [(position: Position, key: String)] = [(.start, Position.start.repetitionKey)]
        /// Adlar satırlardan sonra tamamlandığı için keskinlik en sonda işlenir.
        var weighted: [(weight: Int, steps: [(key: String, move: Move)], end: String)] = []

        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let parts = line.split(separator: "|", omittingEmptySubsequences: false)
            let head = parts[0].split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, let weight = Int(head[0]), head.count == 2 else {
                book.problems.append("Biçim hatası: \(line)")
                continue
            }
            var tokens = parts[1].split(separator: " ")
            let slash = tokens.firstIndex(of: "/")
            if let slash { tokens.remove(at: slash) }
            let namedPly = slash ?? tokens.count

            var shared = 0
            while shared < min(tokens.count, played.count), tokens[shared] == played[shared] { shared += 1 }
            played.removeSubrange(shared...)
            moves.removeSubrange(shared...)
            path.removeSubrange((shared + 1)...)
            for token in tokens[shared...] {
                let position = path[path.count - 1].position
                guard let move = resolve(token, in: position) else {
                    book.problems.append("Yasadışı ya da belirsiz hamle \(token): \(line)")
                    break
                }
                let next = position.applying(move)
                played.append(token)
                moves.append(move)
                path.append((next, next.repetitionKey))
            }

            var steps: [(key: String, move: Move)] = []
            for (ply, move) in moves.enumerated() where weight > 0 && !played[ply].hasSuffix("?") {
                book.entries[path[ply].key, default: Entry()].weights[move, default: 0] += weight
                steps.append((path[ply].key, move))
            }
            if !steps.isEmpty { weighted.append((weight, steps, path[path.count - 1].key)) }
            let name = String(head[1].reversed().drop { $0 == " " }.reversed())
            if !name.isEmpty, namedPly < path.count {
                let key = path[namedPly].key
                if let old = book.entries[key]?.name { book.problems.append("Aynı konuma iki ad: \(old) / \(name)") }
                book.entries[key, default: Entry()].name = name
            }
            book.longestLine = max(book.longestLine, tokens.count)
        }
        for line in weighted {
            // Satırın en son aldığı ad belirleyicidir.
            var isSharp = false
            for key in line.steps.dropFirst().map(\.key) + [line.end] {
                if let name = book.entries[key]?.name { isSharp = Self.isSharp(name) }
            }
            guard isSharp else { continue }
            for step in line.steps { book.entries[step.key]?.sharp[step.move, default: 0] += line.weight }
        }
        return book
    }

    /// Yalnızca adı geçen taşların hamlelerini üreten hızlı SAN çözücü; belirsizse nil.
    private static func resolve(_ san: Substring, in position: Position) -> Move? {
        var text = Array(san.utf8.filter { !"x+#?=".utf8.contains($0) })
        let base = position.sideToMove == .white ? 0 : 56
        if san.hasPrefix("O-O") {
            let move = Move(from: Square(base + 4), to: Square(base + (san.hasPrefix("O-O-O") ? 2 : 6)))
            return position.isLegal(move) ? move : nil
        }
        let kinds: [UInt8: PieceKind] = [78: .knight, 66: .bishop, 82: .rook, 81: .queen, 75: .king]
        var kind = PieceKind.pawn
        var promotion: PieceKind?
        if let first = text.first, let k = kinds[first] { kind = k; text.removeFirst() }
        if let last = text.last, let k = kinds[last] { promotion = k; text.removeLast() }
        guard text.count >= 2, let target = Square(String(decoding: text.suffix(2), as: UTF8.self)) else { return nil }
        let origin = text.dropLast(2)
        let piece = Piece(position.sideToMove, kind)
        let hits = Square.all.filter { square in
            position[square] == piece
                && origin.allSatisfy { $0 >= 97 ? square.file == Int($0) - 97 : square.rank == Int($0) - 49 }
        }.flatMap { position.legalMoves(from: $0) }.filter { $0.to == target && $0.promotion == promotion }
        return hits.count == 1 ? hits[0] : nil
    }
}
