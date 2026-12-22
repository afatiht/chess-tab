extension PuzzleLibrary {
    /// Satır biçimi: `zorluk | FEN | çözüm (UCI)`. Bulmaca kimliği satır sırasıdır:
    /// oyuncu ilerlemesi kimlikle saklandığı için satırlar yeniden sıralanmaz, yenileri sona eklenir.
    static let lines = """
    1 | r1q1r2k/1ppbb3/2np1nQB/7p/p2P4/P1N4P/1PP1NPP1/4RRK1 w - - 0 21 | g6g7
    1 | 3r2k1/1Q3p1p/2P3r1/8/4p2R/4PP2/4K3/R5q1 b - - 0 32 | g6g2
    1 | 6k1/1ppb1q1R/p1nbp2Q/7p/8/P2B1N2/1PP2r1P/1K1R4 w - - 0 27 | h7h8
    1 | rnbq1b1r/ppp1k1pp/3p4/1B1Ppp1Q/1n2P3/2N5/PPP2PPP/R1B2KNR w - - 0 10 | c1g5
    1 | r3kbr1/pp1n1p1p/1q1p4/5N2/4nB2/5N2/PPP3PP/R2Q1K1R b q - 0 16 | b6f2
    1 | r3r1k1/2p2ppp/1pR5/2N5/4n2q/3BPP2/PP4Pb/3Q1R1K b - - 0 22 | e4g3
    1 | 5rk1/pp1b2pp/3b4/3p4/7q/4PP2/PPNBK2P/3Q1R2 b - - 0 21 | d7b5
    1 | 3r4/pppk1pR1/7p/5P2/1PP1Q3/3P4/1q3P1P/4K3 w - - 0 26 | e4e6
    1 | r1bqkb1r/1p3ppp/p7/3p4/3PN3/P2n3P/1PP2PP1/R1BQR1K1 w kq - 0 14 | e4f6
    1 | 2r1r3/1p3Qbk/5R2/p1Np2P1/3P2Pp/PP2P1q1/4K3/8 w - - 0 49 | f6h6
    1 | 3rr1k1/1p2bpp1/p3q2p/P2bp3/3p3P/1P1P4/2PBBPP1/R1Q3RK b - - 0 33 | e6h3
    1 | r4k1r/ppp2ppp/B2p4/2bPp3/6b1/8/PPPPQ1qP/R1BK2NR b - - 0 12 | g2f1
    1 | 3r4/8/p4Rb1/P7/3k1PpP/2p1p1N1/3p4/3K4 b - - 0 46 | c3c2 d1e2 d2d1q
    1 | 7k/p5pp/p3b3/4N3/3RN1P1/4r3/2r5/5K2 w - - 0 40 | d4d8 e6g8 e5f7
    1 | 8/8/1R3p2/2p5/2PpP1k1/P2Pb3/3rR1K1/7r b - - 0 45 | h1g1 g2h2 d2e2
    1 | r7/1R6/3B1N1k/4P1p1/4K2P/3r4/8/8 w - - 0 64 | b7h7 h6g6 h4h5
    1 | 1k3r2/pp6/3p2pp/3Npn2/PP5q/2R2P1P/3P3K/3QR3 b - - 0 35 | h4f2 h2h1 f5g3
    1 | r3Q3/1pk3pp/1p2p3/2n5/2P5/4B3/5PPP/r2R2K1 w - - 0 30 | e3f4 e6e5 f4e5
    1 | 4r1k1/1p6/p3p1Np/5pp1/3P4/5KQP/2r2PP1/2q2B1R b - - 0 29 | c1a3 f1d3 a3d3
    1 | Q7/6p1/1r5p/8/5P1P/2k3P1/2r1pK2/8 b - - 0 52 | e2e1q f2e1 b6b1
    1 | r4k2/pp6/3pp3/2qp1p2/5P2/P1NK1B2/1PPB3r/1R4Q1 b - - 0 27 | c5c4 d3e3 d5d4
    1 | 8/2k2ppp/p1p3r1/2bn4/8/5P1K/P1Pp2PP/3R3R b - - 0 28 | d5f4 h3h4 c5e7
    1 | 3r2k1/5Rpp/4p3/1PQ1N3/4PP1q/8/3r2PP/2R3K1 b - - 0 43 | d2d1 c1d1 d8d1
    1 | 3r3k/1p4rp/p7/5R2/4PB2/P7/1Pq4P/3R3K w - - 0 33 | d1d8 g7g8 f4e5
    1 | 2k1rb2/1R4p1/3p1p2/2pP1KPp/2P4P/5N2/r3PP2/1R6 w - - 0 28 | b7b8 c8c7 b1b7
    1 | r1q1k3/bppb1N1Q/p2n4/4B2B/1P1pP3/P2P3P/2P4P/3R2K1 w - - 0 32 | f7d6 e8d8 e5f6
    1 | 1R6/p1B2p2/5k2/2p3b1/8/2p2P1P/r2r4/2K4R b - - 0 38 | d2b2 c1d1 a2a1
    1 | 4kn2/p6p/3rpQ1p/8/6P1/1P5q/P7/K1R5 w - - 0 35 | c1c8 e8d7 f6d8
    1 | 2r3k1/1Q5p/6p1/4qp2/4p2P/PP1p4/R2K1P2/7R b - - 0 35 | e5f4 d2d1 f4c1
    1 | rk6/pp2b1B1/8/1q1p1b2/8/P1Q5/1PP1BPPP/4R1K1 w - - 0 29 | g7e5 e7d6 e5d6
    1 | 4r1k1/3Q2Pp/2p2p2/P2p4/1B3n2/P5K1/2P1q3/R7 b - - 0 58 | e8e3 g3f4 e2f3
    1 | 2r2bnr/ppN1kpp1/4p3/B4q1p/3Q4/3P4/PP3PPP/R3KB1R w KQ - 0 16 | a5b4 f5c5 b4c5
    1 | 4r1k1/pp1b1pp1/3q1n2/2ppb1Br/7P/PP1P1P2/2P2P2/R1Q1KBR1 b Q - 0 19 | e5c3 e1d1 e8e1
    1 | 3rr3/2pb2R1/ppn1p3/3kP2q/5P2/P4N2/1PP1NQ2/1K4R1 w - - 0 36 | e2c3 d5c4 f3d2
    1 | r1b2rk1/pp1p2pp/2p5/2N3p1/2n1P3/3Q3P/PbP1NqP1/1R1K1B1R b - - 0 19 | f2f1 h1f1 f8f1
    1 | 2b1kr2/4bpp1/3q3p/pN6/P1Q5/5N1P/5PP1/4R1K1 w - - 0 36 | c4c8 d6d8 b5c7
    1 | r2k4/pQ3pp1/2Bbq1b1/2P4r/6Pp/7P/PP1BPP2/R3K2R w KQ - 0 22 | d2a5 d6c7 b7c7
    1 | 1r6/2pk2pp/2n5/3bpP2/3p4/3P1N1P/1r2BP2/3KR2R b - - 0 31 | b2b1 d1c2 b8b2
    1 | rn3rk1/pp4pp/2p5/1PbPq3/6K1/7P/1PQ3P1/R4B1R b - - 0 20 | h7h5 g4h4 c5e7
    1 | 2r2r2/2k2p2/7p/3Qp2B/1P5P/3PP3/1P3P1q/R3Kb2 w Q - 0 32 | a1a7 c7b6 d5b7
    1 | 1k1r1r2/pp2n3/1qppb2p/4p1bB/4P2P/P1N5/1PP2PP1/1R1Q2KR b - - 0 20 | b6f2 g1h2 g5f4
    1 | 2rqrk2/pp5R/5p2/2p1n1pQ/P7/2NP2B1/1PPK4/R7 w - - 0 31 | h5h6 f8g8 h6g7
    1 | 1r4k1/1pp3pp/p5r1/3p1Q2/2nP4/P1P1PPqP/2PBK3/R2R4 b - - 0 24 | g3h2 e2e1 g6g1
    1 | r1bqkbnr/pp1n4/3p1p2/4p1Np/2B1P1p1/2N1B3/PPP2PPP/R2QK2R w KQkq - 0 11 | c4f7 e8e7 c3d5
    1 | 3r2k1/p4r2/6p1/R1b1p2p/2q1P3/5PPQ/7P/4K2R b - - 0 32 | c4c1 e1e2 d8d2
    1 | r1k3r1/4q3/2p3Q1/1pNpPp2/1P1P4/1PN5/5PP1/R5K1 w - - 0 42 | g6c6 c8b8 a1a8
    1 | r2qkb1r/p4pp1/3pn2p/1N2p3/QP4b1/4P3/P2B1PPP/R3KBNR w KQkq - 0 15 | b5c7 e8e7 c7d5
    1 | r6k/6pp/1q6/2p1QPb1/1p1p4/1P1P4/5PP1/4R1K1 w - - 0 35 | e5e8 a8e8 e1e8
    1 | 3r4/1bq4k/1pp2P2/2n3rB/P1N2P1Q/6B1/6PP/R5K1 w - - 0 35 | h5f7 g5h5 h4h5
    1 | 2r3k1/2p2pp1/5bP1/ppPpQ3/3P4/7P/Pq3P2/4R1K1 w - - 0 28 | e5e8 c8e8 e1e8
    1 | 3r3k/2p4B/p1n1bp1Q/4p3/8/q1P2N2/5PPP/5RK1 w - - 0 25 | h7f5 h8g8 f5e6
    2 | 2r3k1/1r5p/2p1NQ2/8/p2P4/4P1PP/2P1q3/5R1K w - - 0 33 | f6f8 c8f8 f1f8
    2 | r3k2r/1ppqb1pp/p1npNp2/8/2P5/P2BnN2/1P3PPP/RQ3RK1 w kq - 0 15 | d3g6 h7g6 b1g6
    2 | r1b2rk1/pp3pp1/3qp3/2ppn2p/2P3n1/3PP3/PP1BBPPP/RN1Q1RK1 b - - 0 12 | e5f3 e2f3 d6h2
    2 | 3qk1r1/rpp1b3/2npQ3/3N2p1/p2P1p2/8/PPPB1PPP/5RK1 w - - 0 23 | d5f6 e8f8 e6g8
    2 | r1br4/5Bpk/1np4p/p6Q/3qNp1N/P7/1P3PPP/R3R1K1 w - - 0 28 | e4g5 h7h8 h4g6
    2 | 4rk2/7R/1q3B2/3p3p/5p2/2Q5/5PPP/6K1 w - - 0 41 | f6e7 e8e7 c3h8
    2 | r5k1/2p2ppp/p2p4/np1P1b1P/3q4/2NPr3/PPP3P1/R2Q2KR b - - 0 17 | e3e1 g1h2 d4h4
    2 | r1bq1rk1/2p1bppp/1pnp4/p3p2Q/4NP2/P2BP3/1PPP2PP/R1B2RK1 w - - 0 13 | e4f6 e7f6 h5h7
    2 | 1k1r3r/1ppbpp2/p1nq2p1/3N4/2Pb2P1/PQ3BP1/1P1B1P2/R3R1K1 b - - 0 19 | d6g3 g1f1 g3f2
    2 | 4k3/2p4p/3p4/2p5/P1r1p3/8/4P2B/3K2bR b - - 0 37 | g1e3 h2d6 c4c1
    2 | 8/1p6/p1p5/8/1P2k1Pn/4p2P/1PP2r2/2R4K b - - 0 47 | h4f3 c1a1 f2h2
    2 | 4k3/1p4pp/p7/1pPb1Q2/PP6/3r4/3q2P1/5RK1 w - - 0 38 | f5f8 e8d7 f8d6 d7c8 f1f8
    2 | 2kr4/1pp4N/4b3/5p1B/1p1b3q/6Q1/PPP2P2/1R3RK1 b - - 0 22 | h4g3 g1h1 e6d5 h5f3 d5f3
    2 | R1rkr3/1p1q2p1/8/2QpPp1p/3P4/1P2P2P/6P1/R6K w - - 0 42 | a8c8 d7c8 c5d6 c8d7 a1a8
    2 | r2qk2r/1pp1p1b1/p3b1p1/5p2/3np1N1/P1K1P2P/1PP1BP2/R1BQ3R b kq - 0 14 | d4e2 c3b4 c7c5 b4c5 d8a5
    2 | r1bb2nr/8/1pn1k3/pN2p1pp/4N3/2P4P/PP2B1P1/3R1RK1 w - - 0 25 | e2c4 e6e7 f1f7 e7e8 e4d6
    2 | 7k/pQp3bp/n2p3p/4p1q1/2PP4/PNN1P2K/1P3r2/3R4 b - - 0 24 | g5e3 b7f3 e3f3 h3h4 g7f6
    2 | 1r4k1/5ppp/1qb5/p2p4/3b2PP/1r2PP2/2K2QB1/2BR3R b - - 0 32 | b3b2 c1b2 b6b2 c2d3 c6b5
    2 | 1k1r2nr/pp1nbRp1/2p5/3p4/P2N4/2N1PKp1/1PPBB1P1/RQ5q b - - 0 17 | h1h5 f3g3 h5h4 g3f3 d7e5
    2 | 1r6/p7/2p1r2k/6N1/3P2Q1/3q4/5PPP/R5K1 b - - 0 43 | b8b1 a1b1 d3b1 g4d1 b1d1
    2 | 4k1r1/1pp4R/p3P1p1/4NpB1/1P6/Pb6/5PP1/6K1 w - - 0 32 | h7e7 e8d8 e7g7 d8c8 g7g8
    2 | 4k3/p3b1r1/Pp2Qp1p/1N2p3/6r1/q5P1/2P2P1P/1R1R2K1 w - - 0 30 | b5c7 e8f8 d1d8 e7d8 e6e8
    3 | 6k1/8/5np1/B2p4/1P1P3p/4PP2/4q2P/3R2K1 b - - 0 34 | h4h3 a5b6 e2g2
    3 | 5R2/1k2P3/1p1p4/1Pp5/r1P1P1P1/2b5/7p/4B2K w - - 0 68 | e7e8q c3f6 e8d7
    3 | 8/5ppk/7p/4N2n/4P2P/5P1K/r4r2/1R1R4 b - - 0 34 | f2g2 e5d3 g2g3
    3 | 4k1nR/6P1/4p3/1pp1Np2/r2pb3/P7/2P5/2B2RK1 w - - 0 59 | c1g5 e4c2 h8g8
    3 | r3r1k1/1qp2p2/pp1p2p1/4p1B1/5P1Q/P2B3P/1PP3b1/3R1RK1 w - - 0 26 | g5f6 g2f1 h4h8
    3 | 2kr3r/pppq1p1p/3P3b/QN2Np2/8/P2b4/5PPP/R3R1K1 w - - 0 22 | a5a7 d3b5 a7a8
    3 | rq3r1k/3b1p1p/p1nbp2Q/1p1p4/3P4/2P2NPP/P1P1BP2/1R2K1R1 w - - 0 18 | f3g5 c6d4 h6h7
    3 | 5rk1/Bp3ppp/4p3/3p1n2/6P1/P1r2P1q/4QP1P/3R1RK1 b - - 0 20 | f5h4 d1d5 h3g2
    3 | r6r/1bp5/8/2k1p3/2Pp1p1P/1K1Pn3/5NP1/2R3R1 b - - 0 43 | h8b8 f2e4 b7e4
    3 | 1r2kb1r/pppb1pp1/4p3/2npP3/3B2pq/2NP1P2/PPPNB1P1/R2Q1RK1 b k - 0 13 | g4g3 f1e1 h4h1
    3 | 2kr3r/ppp1bpp1/2n5/3P4/P7/2N1Pb1P/1PPB1P2/R3R1K1 b - - 0 21 | h8h3 d5c6 h3h1
    3 | 1r2kb1r/p1p2ppp/b1p1p1n1/3pP3/3P1BP1/2N2q2/PPP1NP1P/1R1Q1RK1 b k - 0 16 | g6h4 c3d5 f3g2
    3 | 3rk3/6p1/8/p4n2/2b2P2/P1P3P1/3r3P/1R2K2R b - - 0 36 | f5e3 b1b2 e3g2
    3 | r2q1k2/pppbbrpB/2np1p2/8/8/1Q2PNP1/PP1N1PP1/R3K2R w KQ - 0 17 | h7g6 f8e8 b3f7
    3 | 1r4k1/5ppp/3b4/3p4/8/P3q2P/1PP1n1P1/R2QR2K b - - 0 28 | e3g3 d1e2 g3h2
    3 | 4r3/Q1R1bppk/8/3p4/7P/4q3/PP4P1/5K1R b - - 0 27 | e7c5 a7c5 e3e1
    3 | 4k1nr/q6p/4p3/1p2n3/1P2p3/1Q1PN2P/1P1KPP2/2R5 w k - 0 22 | b3e6 e8f8 c1c8 f8g7 e3f5
    3 | r5k1/5pp1/5n1p/1B2p3/1qP1P3/5P1P/4KP2/3Q1R2 b - - 0 28 | a8a2 e2d3 b4a3 d1b3 a3b3
    3 | r7/8/3p1Rb1/1p4P1/1Ppp4/5Bk1/3B4/6K1 w - - 0 47 | d2e1 g3h3 f6f4 g6e4 f3g4
    3 | 8/B3nk2/p4pp1/4p2p/8/1P2PPPb/PPr5/5RK1 b - - 0 29 | c2g2 g1h1 e7f5 a7d4 f5g3
    3 | rr4k1/3P1pp1/7p/p3P3/2Q5/P1B1q3/1PP2nPP/R4RK1 b - - 0 26 | f2h3 g1h1 e3g1 f1g1 h3f2
    3 | 1q5k/5p2/2PQ2p1/p3p3/b7/2P3Pp/1R5P/6K1 w - - 0 45 | d6f6 h8h7 b2b8 h7h6 b8h8
    3 | 8/8/8/1P4p1/2P4p/1N2k2K/5r2/8 b - - 0 57 | e3f4 b3a1 g5g4 h3h4 f2h2
    3 | 8/1p6/p4RP1/8/1r6/5Pk1/7r/3R1K2 b - - 0 46 | b4b2 f1g1 b2g2 g1f1 h2h1
    3 | 3r2r1/5p1p/1p1Pk3/p3pn1K/8/1P3P2/1P1R3P/3R4 b - - 0 36 | g8g6 d1e1 g6h6 h5g4 d8g8
    3 | 8/p6p/7P/P4p2/2b5/3k4/2p5/4K1N1 b - - 0 65 | d3e3 g1e2 c4e2 a5a6 c2c1q
    3 | 2R2b1r/pQ2pp2/4knp1/7p/3P4/PP5P/6P1/7K w - - 0 29 | c8c5 f6e4 b7d5 e6f6 d5e5
    3 | 2k1r3/2p1Pp2/1p3n2/pQ4pq/4B2p/2PP3P/PP2RPP1/6K1 w - - 0 30 | e4c6 h5e2 b5a6 c8b8 a6b7
    3 | 4k2r/pp1b1p1p/4p3/6p1/3np2P/P1qP4/2P2nPR/RQK2B2 b k - 0 17 | e4d3 f1d3 f2d3 c1d1 c3e1
    3 | 4k3/5ppp/3p1b2/1p3PP1/5P2/1P5P/2rr4/R4K1R b - - 0 29 | f6a1 f1e1 a1c3 h1g1 c2c1
    3 | 2R5/3P1kpp/5p2/2pp1P2/6P1/7P/2r2PK1/8 w - - 0 42 | d7d8q c2f2 g2f2 g7g5 d8c7
    3 | 6k1/pR2bNpp/5p2/3p1K2/P1r5/6P1/7P/8 b - - 0 35 | g8f7 b7e7 f7e7 h2h3 g7g6
    3 | 1k5r/2p1pp2/B5p1/1pQ5/4P2p/8/2P2KPP/1r6 w - - 0 28 | c5c6 b1f1 f2f1 b8a7 c6b7
    3 | 7k/4Nrp1/1b4q1/2p1p2P/Pp1pP1B1/1P6/1K6/1R3R2 w - - 0 53 | h5g6 f7f2 f1f2 b6a5 b1h1
    3 | k5r1/5N1p/2p1p3/4n3/1P6/P7/1r6/2R1R2K b - - 0 42 | e5f3 c1c2 b2c2 f7e5 c2h2
    3 | r3rk2/pp1b1ppQ/4p3/2qPP1N1/6P1/8/PP3P1P/R4RK1 w - - 0 18 | d5d6 c5d6 e5d6 d7a4 h7h8
    3 | 4r1k1/2p2ppp/pP1p4/3P4/2P4q/5P2/1QP2P1P/R4K2 b - - 0 23 | h4h2 b2g7 g8g7 a1a6 h2h1
    3 | r4rk1/4R3/pp3p2/1q1PQ1pB/4p3/4P3/PP3PPP/5bK1 w - - 0 26 | e5f5 f8f7 e7f7 f1g2 f5h7
    3 | 1k1rr3/1pp4p/p5p1/3p4/Q2P1P2/1PP1n1Pq/P6P/4R1RK b - - 0 27 | e3g4 e1e2 e8e2 g1g2 h3g2
    3 | 2k1r3/ppp4p/3b4/P4p2/1N2n3/1PP1P2K/1B1r1N1P/R7 b - - 0 30 | d2f2 a1h1 e8e6 h3h4 e6h6
    3 | 5r1k/1pp4p/p1n1b2p/4pN1P/Pb1pP3/1Pq3P1/2PNQP2/1K1R3R b - - 0 31 | b4a3 d2c4 e6c4 e2c4 c3b2
    3 | r1bn1r1k/pp1p1p2/3qp2p/3n4/P2P2Q1/4P2p/2RN1PPP/4KBR1 w - - 0 21 | g2h3 d6e5 d4e5 d5e3 g4g7
    3 | rn3r1k/1p2b2p/p3B2Q/2p5/3pN3/P2P4/1qP2PPP/R4RK1 w - - 0 18 | e4g5 f8f7 e6f7 b2a1 h6h7
    3 | r3r2k/1p1qbR2/p1b4B/2pBP3/2Np2P1/3P1Q2/2P1n1PK/R7 w - - 0 32 | f3e4 d7f5 e4f5 c6d5 f5h7
    3 | rr3k2/4p1b1/4Q1p1/1qp4p/p1p2BnP/P2P1N2/1P3PP1/2R1R1K1 w - - 0 26 | f3g5 g4e5 e1e5 g7e5 e6f7
    3 | r3r2k/p2b1p2/1p6/1qp3Q1/3pP1n1/3P2BP/PP2B1P1/2R2R1K w - - 0 25 | f1f7 g4f2 g3f2 b5d3 g5g7
    3 | 5Q2/pp1R2pk/q1p2b1p/8/8/PP5P/2P2PP1/6K1 w - - 0 26 | f8f6 a6f1 g1f1 h7g8 f6g7
    """
}
