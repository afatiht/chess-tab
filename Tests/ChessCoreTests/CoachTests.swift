import XCTest
@testable import ChessCore

final class CoachTests: XCTestCase {
    private static let engine = ChessEngine(hashMB: 16)

    private func game(_ fen: String, _ sans: String...) -> Game { game(fen, sans) }
    private func game(_ fen: String, _ sans: [String]) -> Game {
        var game = Game(position: Position(fen: fen)!)
        for san in sans {
            guard let move = game.position.move(parsing: san), game.play(move) else {
                XCTFail("\(san) oynanamadı: \(fen)")
                break
            }
        }
        return game
    }
    private func review(_ game: Game, time: Double = 0.6, file: StaticString = #filePath, line: UInt = #line) throws -> MoveReview {
        let r = try XCTUnwrap(Coach.reviewLastMove(of: game, engine: Self.engine, moveTime: time), file: file, line: line)
        check(r, file: file, line: line)
        return r
    }
    private func check(_ r: MoveReview, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue((0...100).contains(r.loss), file: file, line: line)
        XCTAssertFalse(r.comment.isEmpty, file: file, line: line)
        XCTAssertLessThanOrEqual(r.comment.count, 110, r.comment, file: file, line: line)
        XCTAssertFalse(r.comment.contains("  ") || r.comment.contains(": ."), r.comment, file: file, line: line)
        XCTAssertTrue(r.comment.hasSuffix("."), r.comment, file: file, line: line)
        XCTAssertNotNil(r.bestUCI, file: file, line: line)
        XCTAssertNotNil(r.bestSAN, file: file, line: line)
        XCTAssertEqual(r.text(detailed: false), r.comment, file: file, line: line)
        guard let detail = r.detail else { return XCTAssertEqual(r.text(detailed: true), r.comment, file: file, line: line) }
        XCTAssertEqual(r.text(detailed: true), detail, file: file, line: line)
        XCTAssertNotEqual(detail, r.comment, file: file, line: line)
        XCTAssertLessThanOrEqual(detail.count, Commentary.detailLimit, detail, file: file, line: line)
        XCTAssertFalse(detail.contains("  ") || detail.contains(": .") || detail.contains(".."), detail, file: file, line: line)
        XCTAssertTrue(detail.hasSuffix("."), detail, file: file, line: line)
    }

    // MARK: Sayılar

    func testWinProbability() {
        XCTAssertEqual(Coach.winProbability(0), 0.5, accuracy: 1e-9)
        XCTAssertEqual(Coach.winProbability(100) + Coach.winProbability(-100), 1, accuracy: 1e-9)
        XCTAssertGreaterThan(Coach.winProbability(300), Coach.winProbability(200))
        XCTAssertLessThan(Coach.winProbability(3000), 1)
        XCTAssertEqual(Coach.winProbability(ChessEngine.mateScore - 5), 1)
        XCTAssertEqual(Coach.winProbability(5 - ChessEngine.mateScore), 0)
    }

    func testAccuracy() {
        func accuracy(_ losses: [Double], chance: Double = 0.5) -> Double { Coach.accuracy(of: losses.map { ($0, chance) }) }
        XCTAssertEqual(accuracy([]), 100)
        XCTAssertEqual(accuracy([0, 0, 0]), 100, accuracy: 0.001)
        XCTAssertEqual(accuracy([100]), 0, accuracy: 0.001)
        XCTAssertGreaterThan(accuracy([0, 5]), accuracy([0, 30]))
        XCTAssertTrue((0...100).contains(accuracy([-4, 250], chance: 1.4)))
        // Tek ağır hata iyi hamlelerin arasında kaybolmaz.
        XCTAssertLessThan(accuracy([0, 0, 0, 0, 0, 0, 0, 0, 0, 60]), 80)
        // Kararı verilmiş konumdaki hata, dengedekinden az tartılır.
        XCTAssertGreaterThan(Coach.accuracy(of: [(0, 0.5), (0, 0.5), (20, 0.99)]), Coach.accuracy(of: [(0, 0.5), (0, 0.5), (20, 0.5)]))
    }

    func testTurkishSAN() {
        let pairs = ["Nf3": "Af3", "Kxe2": "Şxe2", "Qh5+": "Vh5+", "Rad1": "Kad1", "Bb5": "Fb5", "bxc3": "bxc3",
                     "O-O-O": "O-O-O", "exd8=Q#": "exd8=V#", "e8=N": "e8=A", "e8=R": "e8=K", "e8=B": "e8=F", "": ""]
        for (san, turkish) in pairs { XCTAssertEqual(turkishSAN(san), turkish) }
    }

    // MARK: Oyun sonları

    func testDeliveredMateIsBestForBothColours() throws {
        let white = try review(game("6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", "Ra8#"))
        XCTAssertEqual(white.quality, .best)
        XCTAssertEqual(white.loss, 0)
        XCTAssertEqual(white.evaluation, ChessEngine.mateScore)
        let black = try review(game(Position.startFEN, "f3", "e5", "g4", "Qh4#"))
        XCTAssertEqual(black.quality, .best)
        XCTAssertEqual(black.evaluation, -ChessEngine.mateScore)
        XCTAssertTrue(black.comment.hasPrefix("Mat!"))
        XCTAssertEqual(black.detail, "Mat! Rakibin şahı tehdit altında ve onu kurtaracak hamlesi yok; oyunu kazandın.")
    }

    func testStalemateFromWinningIsBlunder() throws {
        let r = try review(game("7k/8/6K1/8/8/8/8/5Q2 w - - 0 1", "Qf7"))
        XCTAssertEqual(r.quality, .blunder)
        XCTAssertEqual(r.loss, 50, accuracy: 1)
        XCTAssertEqual(r.evaluation, 0)
        XCTAssertTrue(r.comment.hasPrefix("Pat!"), r.comment)
        XCTAssertTrue(try XCTUnwrap(r.detail).hasPrefix("Pat! Rakibin yasal hamlesi kalmadı, oyun berabere bitti. Daha iyisi: f1’deki veziri "), r.detail ?? "")
    }

    func testRepetitionFromWinningIsBlunder() throws {
        let g = game("3q2k1/5ppp/8/8/8/8/5PPP/6K1 b - - 0 1", "Qd7", "Kf1", "Qd8", "Kg1", "Qd7", "Kf1", "Qd8", "Kg1")
        XCTAssertEqual(g.result, .draw(.repetition))
        // Zor durumdaki beyaz üç tekrarla kurtuldu.
        XCTAssertNotEqual(try review(g).quality, .blunder)
        var other = game("3q2k1/5ppp/8/8/8/8/5PPP/6K1 w - - 0 1", "Kf1", "Qd7", "Kg1", "Qd8", "Kf1", "Qd7", "Kg1")
        XCTAssertTrue(other.play(Move(uci: "d7d8")!))
        let r = try review(other)
        XCTAssertEqual(r.quality, .blunder)
        XCTAssertTrue(r.comment.contains("tekrar"), r.comment)
    }

    func testResignationDoesNotChangeReview() throws {
        var g = game("6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1", "Rd8#")
        XCTAssertEqual(try review(g).quality, .best)
        g = game("4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1", "Qxd5")
        g.resign(.black)
        let r = try review(g)
        XCTAssertEqual(r.quality, .best)
        XCTAssertGreaterThan(r.evaluation, 500)
    }

    func testForcedMoveIsGood() throws {
        let r = try review(game("kr6/8/8/8/8/8/7q/7K w - - 0 1", "Kxh2"))
        XCTAssertEqual(r.quality, .good)
        XCTAssertEqual(r.comment, "Tek yasal hamle buydu; başka seçeneğin yoktu.")
        XCTAssertEqual(r.detail, "Kurallara göre yapabileceğin tek hamle buydu; başka seçeneğin yoktu.")
        XCTAssertLessThan(r.evaluation, -300)
    }

    func testNilWithoutMoveOrWhenCancelled() {
        XCTAssertNil(Coach.reviewLastMove(of: Game(), engine: Self.engine))
        let g = game(Position.startFEN, "a3")
        XCTAssertNil(Coach.reviewLastMove(of: g, engine: Self.engine, isCancelled: { true }))
    }

    // MARK: Nitelik ve yorum

    func testBookMove() throws {
        let r = try review(game(Position.startFEN, "e4", "c5"))
        XCTAssertEqual(r.quality, .book)
        XCTAssertEqual(r.loss, 0)
        XCTAssertTrue(r.comment.contains("Sicilya"), r.comment)
        XCTAssertTrue(try XCTUnwrap(r.detail).hasPrefix(r.comment + " Ustaların"), r.detail ?? "")
    }

    func testMissedMate() throws {
        let one = try review(game("6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1", "Rb1"))
        XCTAssertEqual(one.comment, "Tek hamlede mat kaçtı: Ka8#.")
        XCTAssertEqual(one.detail, "Tek hamlede mat edebilirdin: a1’deki kaleyi a8’e oynayıp mat etmek (Ka8#).")
        XCTAssertGreaterThanOrEqual(one.loss, 5)
        let blackMiss = try review(game("r5k1/5ppp/8/8/8/8/5PPP/6K1 b - - 0 1", "Kf8"))
        XCTAssertEqual(blackMiss.comment, "Tek hamlede mat kaçtı: Ka1#.")
        XCTAssertLessThan(blackMiss.evaluation, -300)
    }

    func testAllowedMate() throws {
        let r = try review(game(Position.startFEN, "f3", "e5", "g4"))
        XCTAssertEqual(r.quality, .blunder)
        XCTAssertTrue(r.comment.hasPrefix("Rakibe tek hamlede mat fırsatı verdin: Vh4#."), r.comment)
        XCTAssertTrue(try XCTUnwrap(r.detail).hasPrefix(
            "Bu hamle rakibe tek hamlede mat fırsatı verdi: d8’deki veziri h4’e oynayıp mat etmek (Vh4#). Daha iyisi: "), r.detail ?? "")
        XCTAssertLessThan(r.evaluation, -99_000)
    }

    func testHangingPieceForBothColours() throws {
        let white = try review(game("rnbqkbnr/ppp2ppp/8/3pp3/4P3/5Q2/PPPP1PPP/RNB1KBNR w KQkq - 0 3", "Qg4"))
        XCTAssertEqual(white.quality, .blunder)
        XCTAssertTrue(white.comment.hasPrefix("Vezirin g4 karesinde savunmasız kaldı."), white.comment)
        XCTAssertTrue(try XCTUnwrap(white.detail).hasPrefix(
            "Vezirin g4 karesinde korumasız kaldı; rakip onu karşılıksız alabiliyor: c8’deki fille g4’teki veziri almak (Fxg4). Daha iyisi: "),
            white.detail ?? "")
        XCTAssertLessThan(white.evaluation, -300)
        let black = try review(game("rnbqk1nr/pppp1ppp/8/2b1p3/4P3/2N2N2/PPPP1PPP/R1BQKB1R b KQkq - 0 3", "Bxf2"))
        // Şahın açılması kaybı azaltır; arama derinliğine göre sınırın iki yanına düşebilir.
        XCTAssertTrue([.mistake, .blunder].contains(black.quality), black.quality.rawValue)
        XCTAssertGreaterThan(black.evaluation, 100)
        XCTAssertTrue(black.comment.hasPrefix("Değişim zararına: bir piyon alıp filini veriyorsun."), black.comment)
        XCTAssertTrue(try XCTUnwrap(black.detail).hasPrefix(
            "Bu alış zararına: bir piyon aldın, ama rakip geri alınca daha değerli olan filini kaybediyorsun. Daha iyisi: "), black.detail ?? "")
    }

    func testMissedCapture() throws {
        let r = try review(game("4k3/ppp2ppp/8/3r4/8/2N5/PPP2PPP/4K3 w - - 0 1", "a3"))
        XCTAssertEqual(r.comment, "d5 karesindeki kale bedavaydı: Axd5.")
        XCTAssertEqual(r.detail, "d5 karesindeki kale korunmuyordu, karşılıksız alabilirdin: c3’teki atla d5’teki kaleyi almak (Axd5).")
        XCTAssertEqual(r.bestSAN, "Nxd5")
        XCTAssertEqual(r.bestUCI, "c3d5")
        XCTAssertEqual(r.quality, .blunder)
    }

    func testMissedAndPlayedFork() throws {
        let fen = "r3k3/ppp2ppp/8/3N4/8/8/PPP2PPP/4K3 w - - 0 1"
        let missed = try review(game(fen, "a3"))
        XCTAssertEqual(missed.comment, "Şu daha iyiydi: Axc7+, şahı ve kaleyi birden vuran bir çatal kuruyordu.")
        XCTAssertEqual(missed.detail, "Daha iyisi: d5’teki atla c7’deki piyonu alıp şah çekmek (Axc7+). "
            + "Bu hamle şahı ve kaleyi aynı anda tehdit eden bir çatal kuruyordu.")
        let played = try review(game("r3k3/p4ppp/8/3N4/8/8/PPP2PPP/4K3 w - - 0 1", "Nc7"))
        XCTAssertEqual(played.quality, .best)
        XCTAssertEqual(played.comment, "Güzel çatal: rakibin şahı ve kalesi aynı anda tehdit altında.")
        XCTAssertTrue(try XCTUnwrap(played.detail).hasPrefix(
            "Güzel çatal: tek taşla rakibin şahını ve kalesini aynı anda tehdit ediyorsun; ikisini birden kurtarması zor."), played.detail ?? "")
    }

    func testAllowedFork() throws {
        let r = try review(game("r3k3/p4ppp/8/3N4/8/8/PPP2PPP/4K3 b q - 0 1", "a6"))
        XCTAssertTrue(r.comment.hasPrefix("Ac7+ çatalına izin verdin: şahını ve kaleni birden vuruyor."), r.comment)
        XCTAssertTrue(try XCTUnwrap(r.detail).hasPrefix("Rakibe çatal fırsatı verdin; tek hamleyle şahını ve kaleni aynı anda tehdit ediyor: "
            + "d5’teki atı c7’ye oynayıp şah çekmek (Ac7+)."), r.detail ?? "")
    }

    /// Konum zaten kötüyken olasılık farkı küçüktür; taş kaybettiren hamle yine de övülmez.
    func testLosingMaterialInABadPositionIsNotPraised() throws {
        for (fen, san) in [("3rk2r/pB2bppp/6q1/4R3/8/8/PPPB1PPP/RN1Q2K1 b k - 0 18", "Rd5"),
                           ("1rbqk2r/1p3p1n/3Pp1pR/p7/2PQ4/PPN1B3/5PP1/R3KB2 b Qk - 0 15", "Rg8")] {
            let r = try review(game(fen, san), time: 0.4)
            XCTAssertFalse([.good, .best, .brilliant].contains(r.quality), "\(san): \(r.quality) \(r.comment)")
            XCTAssertFalse(r.comment.contains("güvene aldın") || r.comment.contains("direnci"), r.comment)
        }
    }

    private func comment(_ fen: String, before: [String] = [], _ san: String) throws -> String {
        let g = game(fen, before + [san])
        let i = g.moves.count - 1
        return Commentary(game: g, move: g.moves[i], before: g.positions[i], after: g.positions[i + 1], best: g.moves[i], bestScore: 150,
                          playedScore: 150, reply: nil, quality: .best, loss: 0, ending: nil, sacrifice: nil).text
    }

    func testCaptureCommentsMatchTheBoard() throws {
        // Fil verilip kale alındı: bedava değil, kârlı değişim.
        let trade = try comment("6k1/3n1ppp/8/B7/8/8/r4PPP/3Q2K1 b - - 0 1", before: ["Rxa5"], "Qa1")
        XCTAssertFalse(trade.contains("bedava"), trade)
        let profitable = try comment("6k1/5ppp/8/B7/8/8/r2Q1PPP/6K1 b - - 0 1", before: ["Rxa5"], "Qxa5")
        XCTAssertTrue(profitable.hasPrefix("Kârlı değişim: bir fil verip rakibin kalesini aldın."), profitable)
        // Rakip c5'te bir kez daha alabilir.
        let open = try comment("r1bqkb1r/pp1ppppp/2n2n2/2p5/2PN4/2N5/PP2PPPP/R1BQKB1R b KQkq - 0 4", before: ["Nxd4"], "Qxd4")
        XCTAssertTrue(open.hasPrefix("Geri aldın; rakip aynı karede bir kez daha alabilir."), open)
        // Kaleyi vezir koruyor ama açmazda.
        let guarded = try comment("1r2kb1r/p4ppp/2Nqpn2/8/Q7/2N1P3/PP3PPP/R1BR2K1 w - - 9 16", "Nxb8+")
        XCTAssertFalse(guarded.contains("korumuyordu") || guarded.contains("savunmasız"), guarded)
        XCTAssertTrue(guarded.contains("geri alamıyor"), guarded)
    }

    func testBestCapture() throws {
        let r = try review(game("4k3/ppp2ppp/8/3r4/8/2N5/PPP2PPP/4K3 w - - 0 1", "Nxd5"))
        XCTAssertEqual(r.quality, .best)
        XCTAssertEqual(r.comment, "Rakibin savunmasız kalesini bedavaya aldın.")
        // Ardından gelen genel durum cümlesi arama derinliğine göre değişebilir.
        XCTAssertTrue(try XCTUnwrap(r.detail).hasPrefix("Rakibin kalesini hiçbir taş korumuyordu; karşılığında bir şey vermeden aldın. "),
                      r.detail ?? "")
    }

    func testBrilliantSacrifice() throws {
        // Boğma matı: vezir fedası zorlar.
        let smothered = "r4r1k/6pp/7N/8/2Q5/8/5PPP/6K1 w - - 0 1"
        let r = try review(game(smothered, "Qg8"), time: 1)
        XCTAssertEqual(r.quality, .brilliant, r.comment)
        XCTAssertEqual(r.comment, "Vezir fedası matı zorluyor: en geç 1 hamlede mat.")
        XCTAssertEqual(r.detail, "Vezir fedası: taşını bilerek rakibe sunuyorsun, çünkü rakip ne yaparsa yapsın sıradaki hamlende mat ediyorsun.")
    }

    func testNoFalseBrilliant() throws {
        // Eşit vezir değişimi, sıradan alış ve zaten kazanılmış konumda gösteriş feda değildir.
        for (fen, san) in [("3qk3/8/8/8/8/8/8/3QK3 w - - 0 1", "Qxd8"),
                           ("4k3/ppp2ppp/8/3r4/8/2N5/PPP2PPP/4K3 w - - 0 1", "Nxd5"),
                           ("6k1/5ppp/8/8/8/8/1Q3PPP/RR4K1 w - - 0 1", "Qb8")] {
            XCTAssertNotEqual(try review(game(fen, san)).quality, .brilliant, fen)
        }
    }

    /// Vezir f4 piyonunu zaten tehdit ederken oynanan h3. Motorun vardığı sonuç elle verilir; sınanan, cümlenin iki halidir.
    func testDetailSpellsOutMoves() throws {
        let g = game("rn1k1b1r/p3p2p/1p3p1n/1NpP4/3P1Pq1/5N2/PPP1QP1P/R3K2R w KQ - 0 12", "h3")
        let facts = Commentary(game: g, move: try XCTUnwrap(g.lastMove), before: g.positions[0], after: g.position,
                               best: try XCTUnwrap(Move(uci: "d5d6")), bestScore: 180, playedScore: -90,
                               reply: try XCTUnwrap(Move(uci: "g4f4")), quality: .blunder, loss: 24, ending: nil, sacrifice: nil)
        XCTAssertEqual(facts.text, "Üstünlüğün eridi. Daha iyisi: d6. Rakibin en güçlü yanıtı: Vxf4.")
        XCTAssertEqual(facts.explained.text, "Bu hamleden önce öndeydin; şimdi konum dengelendi. Daha iyisi: d5’teki piyonu d6’ya sürmek (d6). "
            + "Rakibin en güçlü yanıtı: g4’teki vezirle f4’teki piyonu almak (Vxf4).")
        XCTAssertLessThanOrEqual(facts.explained.text.count, Commentary.detailLimit)
        // Üstünlük yokken de ayrıntılı anlatım kaybın büyüklüğünü söyler.
        let level = Commentary(game: g, move: facts.move, before: facts.before, after: facts.after, best: facts.best, bestScore: 60,
                               playedScore: -90, reply: facts.reply, quality: .mistake, loss: 14, ending: nil, sacrifice: nil)
        XCTAssertEqual(level.text, "Piyonun f4 karesinde savunmasız kaldı. Daha iyisi: d6.")
        XCTAssertEqual(level.explained.text, "Piyonun f4 karesinde korumasız kaldı; rakip onu karşılıksız alabiliyor: "
            + "g4’teki vezirle f4’teki piyonu almak (Vxf4). Daha iyisi: d5’teki piyonu d6’ya sürmek (d6).")
    }

    func testMoveWords() {
        func words(_ fen: String, _ san: String, file: StaticString = #filePath, line: UInt = #line) -> String {
            let position = Position(fen: fen)!
            guard let move = position.move(parsing: san) else {
                XCTFail("\(san) oynanamadı: \(fen)", file: file, line: line)
                return ""
            }
            return MoveWords.describe(move, in: position)
        }
        XCTAssertEqual(words(Position.startFEN, "e4"), "e2’deki piyonu e4’e sürmek (e4)")
        XCTAssertEqual(words(Position.startFEN, "Nf3"), "g1’deki atı f3’e oynamak (Af3)")
        XCTAssertEqual(words("rn1k1b1r/p3p2p/1p3p1n/1NpP4/3P1Pq1/5N2/PPP1QP1P/R3K2R w KQ - 0 12", "d6"), "d5’teki piyonu d6’ya sürmek (d6)")
        XCTAssertEqual(words("rn1k1b1r/p3p2p/1p3p1n/1NpP4/3P1Pq1/5N1P/PPP1QP2/R3K2R b KQ - 0 12", "Qxf4"),
                       "g4’teki vezirle f4’teki piyonu almak (Vxf4)")
        XCTAssertEqual(words("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", "O-O"), "şahı g1’e, kaleyi f1’e geçirerek kısa rok yapmak (O-O)")
        XCTAssertEqual(words("r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1", "O-O-O"), "şahı c8’e, kaleyi d8’e geçirerek uzun rok yapmak (O-O-O)")
        XCTAssertEqual(words("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1", "exd6"), "e5’teki piyonla d5’teki piyonu geçerken almak (exd6)")
        XCTAssertEqual(words("7k/4P3/8/8/8/8/8/4K3 w - - 0 1", "e8=Q+"), "e7’deki piyonu e8’e sürüp vezir yapıp şah çekmek (e8=V+)")
        XCTAssertEqual(words("3r2k1/4P3/8/8/8/8/8/4K3 w - - 0 1", "exd8=N"), "e7’deki piyonla d8’deki kaleyi alıp at yapmak (exd8=A)")
        XCTAssertEqual(words("6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", "Ra8#"), "a1’deki kaleyi a8’e oynayıp mat etmek (Ka8#)")
        XCTAssertEqual(words("4k3/8/8/8/8/8/8/R3K3 w - - 0 1", "Ra7"), "a1’deki kaleyi a7’ye oynamak (Ka7)")
        XCTAssertEqual(words("4k3/8/8/8/8/8/8/R3K3 w - - 0 1", "Kd2"), "e1’deki şahı d2’ye oynamak (Şd2)")
        // Ekler yatay numarasının okunuşuna uyar.
        XCTAssertEqual((0..<8).map { MoveWords.at(Square(file: 0, rank: $0)) },
                       ["a1’deki", "a2’deki", "a3’teki", "a4’teki", "a5’teki", "a6’daki", "a7’deki", "a8’deki"])
        XCTAssertEqual((0..<8).map { MoveWords.to(Square(file: 7, rank: $0)) },
                       ["h1’e", "h2’ye", "h3’e", "h4’e", "h5’e", "h6’ya", "h7’ye", "h8’e"])
    }

    func testOldReviewsDecodeWithoutDetail() throws {
        let old = Data(#"{"quality":"good","loss":1.5,"bestUCI":"e2e4","bestSAN":"e4","comment":"Makul bir hamle.","evaluation":12}"#.utf8)
        let review = try JSONDecoder().decode(MoveReview.self, from: old)
        XCTAssertNil(review.detail)
        XCTAssertEqual(review.text(detailed: true), "Makul bir hamle.")
        var detailed = review
        detailed.detail = "Sağlam bir hamle."
        XCTAssertEqual(try JSONDecoder().decode(MoveReview.self, from: JSONEncoder().encode(detailed)), detailed)
        XCTAssertEqual(detailed.text(detailed: true), "Sağlam bir hamle.")
        XCTAssertEqual(detailed.text(detailed: false), "Makul bir hamle.")
    }

    // MARK: Taktik yardımcıları

    func testExchange() {
        func value(_ fen: String, _ square: String) -> Int { Tactics.exchange(on: Square(square)!, in: Position(fen: fen)!) }
        XCTAssertEqual(value("4k3/8/2p5/3p4/8/2N5/8/4K3 w - - 0 1", "d5"), 0)
        XCTAssertEqual(value("4k3/8/2p5/3r4/8/2N5/8/4K3 w - - 0 1", "d5"), 2)
        XCTAssertEqual(value("4k3/8/8/3r4/8/2N5/8/4K3 w - - 0 1", "d5"), 5)
        // Açmazdaki at alamaz; arkadan destekleyen kale hesaba girer.
        XCTAssertEqual(value("4k3/4r3/8/3r4/8/4N3/8/4K3 w - - 0 1", "d5"), 0)
        XCTAssertEqual(value("3rk3/8/8/3p4/8/8/3R4/3RK3 w - - 0 1", "d5"), 1)
    }

    func testPin() {
        let p = Position(fen: "4k3/8/2n5/1B6/8/8/8/4K3 b - - 0 1")!
        XCTAssertEqual(Tactics.pin(by: Square("b5")!, in: p), Square("c6"))
        let hanging = Position(fen: "4k3/8/p1n5/1B6/8/8/8/4K3 b - - 0 1")!
        XCTAssertNil(Tactics.pin(by: Square("b5")!, in: hanging))
    }

    // MARK: Uçtan uca

    func testReviewsOfErraticGamesStayWellFormed() throws {
        let show = ProcessInfo.processInfo.environment["COACH_PRINT"] != nil
        var seed: UInt64 = 7
        func next(_ n: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(n))
        }
        for _ in 0..<(show ? 6 : 2) {
            var g = Game()
            while g.result == nil, g.moves.count < (show ? 90 : 30) {
                let legal = g.position.legalMoves()
                let strong = Self.engine.search(g.position, limits: SearchLimits(moveTime: 0.01)).best!.move
                XCTAssertTrue(g.play(next(4) == 0 ? legal[next(legal.count)] : strong))
                let r = try review(g, time: show ? 0.15 : 0.03)
                if r.quality == .best || r.quality == .brilliant { XCTAssertEqual(r.bestUCI, g.lastMove?.uci) }
                if show { print("#", g.positions[g.moves.count - 1].fen, "|", turkishSAN(g.sans.last!), r.quality, Int(r.loss), r.evaluation, "|", r.comment) }
            }
        }
    }

    func testTimeBudget() throws {
        let g = game("r1bqkb1r/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4", "a3")
        let start = Date()
        _ = try review(g, time: 0.4)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.8)
    }
}
