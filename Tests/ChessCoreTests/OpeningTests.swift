import XCTest
@testable import ChessCore

final class OpeningTests: XCTestCase {
    private func play(_ text: String, from position: Position = .start) -> Game {
        var game = Game(position: position)
        for san in text.split(separator: " ") {
            guard let move = game.position.move(parsing: String(san)), game.play(move) else {
                XCTFail("\(san) oynanamadı: \(text)")
                break
            }
        }
        return game
    }

    func testDataIsWellFormed() {
        // Yasadışı hamle, belirsiz SAN, biçim hatası ve aynı konuma iki ad burada yakalanır.
        XCTAssertEqual(OpeningBook.book.problems, [])
        let names = OpeningBook.book.entries.values.compactMap(\.name)
        XCTAssertGreaterThanOrEqual(names.count, 130)
        XCTAssertEqual(Set(names).count, names.count, "Bir ad birden çok konuma verilmiş")
    }

    func testLoaderReportsBadLines() {
        XCTAssertEqual(OpeningBook.load("5 A | e4 e5\n5 B | e4 e5").problems.count, 1)
        XCTAssertEqual(OpeningBook.load("5 A | e4 Ke4").problems.count, 1)
        XCTAssertEqual(OpeningBook.load("A | e4").problems.count, 1)
        XCTAssertTrue(OpeningBook.load("5 A | e4 f6? / d4").entries.values.allSatisfy { !$0.weights.keys.contains(Move(uci: "f7f6")!) })
    }

    func testBookMovesAreLegalAndSorted() throws {
        for key in OpeningBook.book.entries.keys {
            let position = try XCTUnwrap(Position(fen: key + " 0 1"))
            let moves = OpeningBook.moves(for: position)
            XCTAssertTrue(moves.allSatisfy { $0.weight > 0 && position.isLegal($0.move) }, key)
            XCTAssertEqual(moves.map(\.weight), moves.map(\.weight).sorted(by: >))
            XCTAssertEqual(Set(moves.map(\.move)).count, moves.count)
        }
    }

    func testWellKnownNames() {
        let expected = [
            "e4": "Şah Piyonu Açılışı",
            "e4 e5 Nf3 Nc6 Bc4": "İtalyan Açılışı",
            "e4 e5 Nf3 Nc6 Bb5": "İspanyol Açılışı",
            "e4 c5": "Sicilya Savunması",
            "e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6": "Sicilya Savunması: Najdorf Varyantı",
            "e4 e6": "Fransız Savunması",
            "e4 c6": "Caro-Kann Savunması",
            "d4 d5 c4": "Vezir Gambiti",
            "d4 d5 c4 e6": "Vezir Gambiti Reddi",
            "d4 Nf6 c4 g6 Nc3 Bg7": "Şah Hint Savunması",
            "d4 d5 Bf4": "Londra Sistemi",
            "e4 e5 Qh5 Nc6 Bc4 Nf6 Qxf7#": "Çoban Matı",
            "f3 e5 g4 Qh4#": "Aptal Matı",
        ]
        for (line, name) in expected { XCTAssertEqual(OpeningBook.name(for: play(line)), name, line) }
    }

    func testNamePersistsAfterLeavingBook() {
        XCTAssertEqual(OpeningBook.name(for: play("e4 e5 Nf3 Nc6 Bc4 a5 h4 h5 a4 Rh6")), "İtalyan Açılışı")
        XCTAssertEqual(OpeningBook.moves(for: play("e4 e5 Nf3 Nc6 Bc4 a5 h4 h5 a4 Rh6").position), [])
    }

    func testTranspositions() {
        XCTAssertEqual(OpeningBook.name(for: play("Nf3 Nf6 c4 e6 d4 d5 Nc3 Be7 Bf4")), "Vezir Gambiti Reddi: Bf4 Varyantı")
        let direct = play("d4 Nf6 c4 g6 Nc3 Bg7 e4 d6"), indirect = play("c4 g6 Nc3 Bg7 d4 d6 e4 Nf6")
        XCTAssertEqual(OpeningBook.name(for: direct), "Şah Hint Savunması: Normal Varyant")
        XCTAssertEqual(OpeningBook.name(for: indirect), OpeningBook.name(for: direct))
        XCTAssertFalse(OpeningBook.moves(for: direct.position).isEmpty)
        XCTAssertEqual(OpeningBook.moves(for: direct.position), OpeningBook.moves(for: indirect.position))
    }

    func testNoNameWithoutOpening() throws {
        XCTAssertNil(OpeningBook.name(for: Game()))
        // Standart dışı başlangıç, bilinen bir konuma ulaşsa bile adlandırılmaz.
        XCTAssertNil(OpeningBook.name(for: play("e5", from: play("e4").position)))
    }

    func testFirstMovePopularity() {
        let moves = OpeningBook.moves(for: .start)
        XCTAssertEqual(moves.prefix(4).map(\.move.uci), ["e2e4", "d2d4", "c2c4", "g1f3"])
        XCTAssertGreaterThanOrEqual(moves.count, 8)
        let total = moves.reduce(0) { $0 + $1.weight }
        XCTAssertGreaterThan(moves[0].weight * 100, total * 35)
        XCTAssertLessThan(moves[0].weight * 100, total * 65)
        // Yaygın ilk hamlelerin her birine birden çok yanıt bulunur.
        for uci in ["e2e4", "d2d4", "g1f3", "c2c4"] {
            XCTAssertGreaterThanOrEqual(OpeningBook.moves(for: Position.start.applying(Move(uci: uci)!)).count, 4, uci)
        }
    }

    func testDubiousMovesAreNamedButNotSuggested() {
        let dubious = [("", "g4"), ("e4 e5 Nf3", "f6"), ("e4 e5 Nf3", "f5"), ("e4", "g5"), ("d4", "e5"), ("e4 e5", "Qh5"),
                       ("e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 d5 exd5", "Nxd5"), ("e4 e5 Nf3 Nc6 Bc4 Bc5", "Bxf7+")]
        for (line, san) in dubious {
            let game = play(line)
            let move = game.position.move(parsing: san)
            XCTAssertNotNil(move)
            XCTAssertFalse(OpeningBook.moves(for: game.position).contains { $0.move == move }, "\(line) \(san)")
        }
    }

    /// Kitap hamlesinden sonra rakip, kısa bir alış dizisiyle belirgin materyal kazanamamalı ya da mat edememeli.
    func testBookMovesDoNotHangPieces() throws {
        func material(_ p: Position) -> Int {
            p.board.reduce(0) { $0 + ($1.map { $0.color == p.sideToMove ? $0.kind.value : -$0.kind.value } ?? 0) }
        }
        func quiesce(_ p: Position, _ alpha: Int, _ beta: Int, _ depth: Int) -> Int {
            var best = material(p)
            if best >= beta || depth == 0 { return best }
            let captures = p.legalMoves().compactMap { m in p.capturedPiece(by: m).map { (m, $0.kind.value * 10 - p[m.from]!.kind.value) } }
            for (move, _) in captures.sorted(by: { $0.1 > $1.1 }) {
                best = max(best, -quiesce(p.applying(move), -beta, -max(alpha, best), depth - 1))
                if best >= beta { break }
            }
            return best
        }
        for key in OpeningBook.book.entries.keys {
            let position = try XCTUnwrap(Position(fen: key + " 0 1"))
            let before = material(position)
            for book in OpeningBook.moves(for: position) {
                let next = position.applying(book.move)
                let mated = next.legalMoves().contains { let p = next.applying($0); return p.isCheck && !p.hasLegalMove }
                XCTAssertFalse(mated, "\(key) \(book.move)")
                // Gambitler bir-iki piyon, geçici fedalar en çok bir hafif taş verebilir.
                XCTAssertGreaterThanOrEqual(-quiesce(next, -50, 50, 6) - before, -3, "\(key) \(position.san(book.move))")
            }
        }
    }

    func testLoadIsFast() {
        let clock = ContinuousClock()
        let time = clock.measure { XCTAssertTrue(OpeningBook.load(OpeningBook.lines).problems.isEmpty) }
        #if DEBUG
        let limit = Duration.seconds(3)
        #else
        let limit = Duration.milliseconds(150)
        #endif
        XCTAssertLessThan(time, limit)
    }
}
