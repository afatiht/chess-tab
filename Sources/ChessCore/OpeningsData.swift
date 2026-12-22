extension OpeningBook {
    /// Satır biçimi: `ağırlık ad | hamleler / devamı`
    /// Ad, "/" işaretindeki konuma (yoksa satır sonuna) verilir; adsız satırlar yalnızca kitabı genişletir.
    /// Sonu "?" olan hamle tanınır ama kitap hamlesi olarak önerilmez. Ağırlığı 0 olan satır hiç önerilmez.
    static let lines = """
    # Birinci hamleler
    0 Şah Piyonu Açılışı | e4
    0 Vezir Piyonu Açılışı | d4
    0 İngiliz Açılışı | c4
    0 Réti Açılışı | Nf3
    2 Bird Açılışı | f4 / d5 Nf3 Nf6 e3 g6 Be2 Bg7 O-O O-O d3 c5
    4 Larsen Açılışı | b3 / e5 Bb2 Nc6 e3 Nf6 Bb5 Bd6
    3 | b3 d5 Bb2 Nf6 e3 e6 Nf3 Be7
    4 Şah Kanadı Fianketto Açılışı | g3 / d5 Bg2 Nf6 Nf3 c6 O-O Bg4 d3 Nbd7
    1 Van Geet Açılışı | Nc3 / d5 e4 d4 Nce2 e5 Ng3 Be6
    1 Polonya Açılışı | b4 / e5 Bb2 Bxb4 Bxe5 Nf6 Nf3 O-O e3 d5
    1 Grob Atağı | g4? / d5 h3 e5 Bg2 c6
    0 Van't Kruijs Açılışı | e3
    0 Anderssen Açılışı | a3
    0 Mieses Açılışı | d3
    0 Saragossa Açılışı | c3
    0 Barnes Açılışı | f3
    0 Amar Açılışı | Nh3
    0 Clemenz Açılışı | h3
    0 Ware Açılışı | a4
    0 Kádas Açılışı | h4
    0 Durkin Açılışı | Na3
    0 Aptal Matı | f3 e5 g4 Qh4#
    1 Bird Açılışı: From Gambiti | f4 e5? / fxe5 d6 exd6 Bxd6 Nf3 g5 d4

    # Açık oyunlar
    0 Açık Oyun | e4 e5
    0 Şah Atı Açılışı | e4 e5 Nf3
    3 Fil Açılışı | e4 e5 Bc4 / Nf6 d3 c6 Nf3 d5 Bb3 Bd6
    2 Fil Açılışı: Berlin Savunması | e4 e5 Bc4 Nf6 / d3 Nc6 Nf3 Be7 O-O O-O
    0 Vezir Baskını | e4 e5 Qh5
    1 Vezir Baskını: Çoban Matı Tehdidi | e4 e5 Qh5? Nc6 Bc4? / g6 Qf3 Nf6 Ne2 Bg7
    0 Çoban Matı | e4 e5 Qh5 Nc6 Bc4 Nf6 Qxf7#
    2 Merkez Oyunu | e4 e5 d4 exd4 Qxd4 / Nc6 Qe3 Nf6 Nc3 Bb4 Bd2 O-O O-O-O Re8
    2 Danimarka Gambiti | e4 e5 d4 exd4 c3 / d5 exd5 Qxd5 cxd4 Nc6 Nf3 Bg4 Be2
    0 Danimarka Gambiti: Kabul Edilen | e4 e5 d4 exd4 c3 dxc3 Bc4
    4 Viyana Oyunu | e4 e5 Nc3 / Nf6 g3 d5 exd5 Nxd5 Bg2 Nxc3 bxc3
    4 Viyana Oyunu: Mieses Varyantı | e4 e5 Nc3 Nf6 g3
    4 Viyana Gambiti | e4 e5 Nc3 Nf6 f4 / d5 fxe5 Nxe4 Nf3 Be7 d4 O-O Bd3
    3 Viyana Oyunu: Stanley Varyantı | e4 e5 Nc3 Nf6 Bc4 / Nc6 d3 Bb4 Nf3 d6 O-O
    1 Viyana Oyunu: Frankenstein-Drakula Varyantı | e4 e5 Nc3 Nf6 Bc4 Nxe4 / Qh5 Nd6 Bb3 Nc6 Nb5 g6 Qf3 f5
    2 Viyana Oyunu: Max Lange Savunması | e4 e5 Nc3 Nc6 / Bc4 Nf6 d3 Bb4
    3 Şah Gambiti | e4 e5 f4 / exf4 Nf3 d6 d4 g5 h4 g4 Ng1
    3 Şah Gambiti: Kabul Edilen | e4 e5 f4 exf4 / Nf3 d5 exd5 Nf6 Bc4 Nxd5 O-O Be7
    1 Şah Gambiti: Fil Gambiti | e4 e5 f4 exf4 Bc4 / Nf6 Nc3 c6 d4 Bb4
    1 Şah Gambiti: Fischer Savunması | e4 e5 f4 exf4 Nf3 d6 / d4 g5 h4 g4 Ng1
    1 Şah Gambiti: Kieseritzky Gambiti | e4 e5 f4 exf4 Nf3 g5 h4 g4 Ne5 / Nf6 Bc4 d5 exd5 Bd6
    0 Şah Gambiti: Muzio Gambiti | e4 e5 f4 exf4 Nf3 g5 Bc4 g4 O-O
    1 Şah Gambiti: Modern Savunma | e4 e5 f4 exf4 Nf3 d5
    2 Şah Gambiti: Klasik Reddetme | e4 e5 f4 Bc5 / Nf3 d6 c3 Nf6 d4 exd4 cxd4 Bb4
    2 Şah Gambiti: Falkbeer Karşı Gambiti | e4 e5 f4 d5 / exd5 exf4 Nf3 Nf6 Bc4
    1 Damiano Savunması | e4 e5 Nf3 f6? / Nxe5 Qe7 Nf3 d5 d3
    1 Greco Savunması | e4 e5 Nf3 Qf6? / Bc4 Nh6 O-O d6 Nc3
    1 Letonya Gambiti | e4 e5 Nf3 f5? / Nxe5 Qf6 d4 d6 Nc4 fxe4 Nc3
    1 Fil Gambiti | e4 e5 Nf3 d5? / exd5 e4 Qe2 Nf6 d3
    4 Philidor Savunması | e4 e5 Nf3 d6 / d4 exd4 Nxd4 Nf6 Nc3 Be7 Be2 O-O O-O
    3 Philidor Savunması: Hanham Varyantı | e4 e5 Nf3 d6 d4 Nf6 Nc3 Nbd7 / Bc4 Be7 O-O O-O a4 c6
    2 Philidor Savunması: Değişim Varyantı | e4 e5 Nf3 d6 d4 exd4 / Nxd4 Nf6 Nc3 g6
    12 Petrov Savunması | e4 e5 Nf3 Nf6 / Nxe5 d6 Nf3 Nxe4 d4 d5 Bd3 Nc6 O-O Be7 c4 Nb4
    7 Petrov Savunması: Klasik Varyant | e4 e5 Nf3 Nf6 Nxe5 d6 Nf3 Nxe4 d4 / d5 Bd3 Bd6 O-O O-O c4 c6
    5 Petrov Savunması: Nimzowitsch Atağı | e4 e5 Nf3 Nf6 Nxe5 d6 Nf3 Nxe4 Nc3 / Nxc3 dxc3 Be7 Be3 O-O Qd2 Nd7 O-O-O
    5 Petrov Savunması: Steinitz Atağı | e4 e5 Nf3 Nf6 d4 / Nxe4 Bd3 d5 Nxe5 Nd7 Nxd7 Bxd7 O-O
    1 Petrov Savunması: Stafford Gambiti | e4 e5 Nf3 Nf6 Nxe5 Nc6? / Nxc6 dxc6 d3 Bc5 Be2
    1 Petrov Savunması: Cochrane Gambiti | e4 e5 Nf3 Nf6 Nxe5 d6 Nxf7? / Kxf7 d4 g6 Nc3 Bg7

    # İtalyan, İskoç ve atlar
    0 Şah Atı Açılışı: Klasik Varyant | e4 e5 Nf3 Nc6
    18 İtalyan Açılışı | e4 e5 Nf3 Nc6 Bc4 / Bc5 c3 Nf6 d3 d6 O-O O-O Re1 a5
    16 İtalyan Açılışı: Giuoco Piano | e4 e5 Nf3 Nc6 Bc4 Bc5 / c3 Nf6 d3 O-O O-O d5 exd5 Nxd5
    14 İtalyan Açılışı: Giuoco Pianissimo | e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d3 / d6 O-O a6 a4 Ba7 Re1 O-O
    4 İtalyan Açılışı: Klasik Merkez Atağı | e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d4 / exd4 cxd4 Bb4+ Bd2 Bxd2+ Nbxd2 d5 exd5 Nxd5
    1 İtalyan Açılışı: Greco Gambiti | e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d4 exd4 cxd4 Bb4+ Nc3 / Nxe4 O-O Bxc3 d5 Bf6 Re1 Ne7 Rxe4 d6
    4 Evans Gambiti | e4 e5 Nf3 Nc6 Bc4 Bc5 b4 / Bxb4 c3 Ba5 d4 exd4 O-O Nge7
    2 Evans Gambiti: Reddedilen | e4 e5 Nf3 Nc6 Bc4 Bc5 b4 Bb6 / a4 a6 Nc3 Nf6 Nd5 Nxd5 exd5
    1 İtalyan Açılışı: Jerome Gambiti | e4 e5 Nf3 Nc6 Bc4 Bc5 Bxf7+? / Kxf7 Nxe5+ Nxe5 Qh5+ Ng6 Qxc5 d6
    3 İtalyan Açılışı: Macar Savunması | e4 e5 Nf3 Nc6 Bc4 Be7 / d4 d6 dxe5 dxe5 Qxd8+ Bxd8 Nc3 Nf6
    0 İtalyan Açılışı: Blackburne Tuzağı | e4 e5 Nf3 Nc6 Bc4 Nd4
    14 İki At Savunması | e4 e5 Nf3 Nc6 Bc4 Nf6 / d3 Be7 O-O O-O Re1 d6 a4
    5 İki At Savunması: Ng5 Atağı | e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 / d5 exd5 Na5 Bb5+ c6 dxc6 bxc6 Bd3 Nd5
    3 İki At Savunması: Polerio Savunması | e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 d5 exd5 Na5 / Bb5+ c6 dxc6 bxc6 Be2 h6 Nf3 e4 Ne5
    1 İki At Savunması: Kızarmış Ciğer Atağı | e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 d5 exd5 Nxd5? Nxf7 / Kxf7 Qf3+ Ke6 Nc3 Nce7 O-O c6
    0 İki At Savunması: Fritz Varyantı | e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 d5 exd5 Nd4
    0 İki At Savunması: Ulvestad Varyantı | e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 d5 exd5 b5
    0 İki At Savunması: Traxler Karşı Atağı | e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 Bc5
    3 İki At Savunması: Açık Varyant | e4 e5 Nf3 Nc6 Bc4 Nf6 d4 / exd4 e5 d5 Bb5 Ne4 Nxd4 Bd7
    1 Max Lange Atağı | e4 e5 Nf3 Nc6 Bc4 Nf6 d4 exd4 O-O Bc5 e5 / d5 exf6 dxc4 Re1+ Be6 Ng5 Qd5
    12 İskoç Oyunu | e4 e5 Nf3 Nc6 d4 / exd4 Nxd4 Nf6 Nxc6 bxc6 e5 Qe7 Qe2 Nd5 c4
    6 İskoç Oyunu: Klasik Varyant | e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Bc5 / Be3 Qf6 c3 Nge7 Bc4 Ne5
    5 İskoç Oyunu: Schmidt Varyantı | e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Nf6 / Nc3 Bb4 Nxc6 bxc6 Bd3 d5 exd5 cxd5 O-O O-O
    3 İskoç Oyunu: Mieses Varyantı | e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Nf6 Nxc6 bxc6 e5
    0 İskoç Oyunu: Steinitz Varyantı | e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Qh4
    3 İskoç Gambiti | e4 e5 Nf3 Nc6 d4 exd4 Bc4 / Nf6 e5 d5 Bb5 Ne4 Nxd4 Bc5
    1 Göring Gambiti | e4 e5 Nf3 Nc6 d4 exd4 c3 / d5 exd5 Qxd5 cxd4 Bg4
    3 Üç At Oyunu | e4 e5 Nf3 Nc6 Nc3 / g6 d4 exd4 Nxd4 Bg7 Be3 Nf6
    4 Dört At Oyunu | e4 e5 Nf3 Nc6 Nc3 Nf6 / Bb5 Bb4 O-O O-O d3 d6 Bg5 Bxc3 bxc3 Qe7
    4 Dört At Oyunu: İspanyol Varyantı | e4 e5 Nf3 Nc6 Nc3 Nf6 Bb5 / Nd4 Ba4 Bc5 Nxe5 O-O Nd3 Bb6
    4 Dört At Oyunu: İskoç Varyantı | e4 e5 Nf3 Nc6 Nc3 Nf6 d4 / exd4 Nxd4 Bb4 Nxc6 bxc6 Bd3 d5
    0 Dört At Oyunu: Halloween Gambiti | e4 e5 Nf3 Nc6 Nc3 Nf6 Nxe5
    3 Ponziani Açılışı | e4 e5 Nf3 Nc6 c3 / Nf6 d4 Nxe4 d5 Ne7 Nxe5 Ng6

    # İspanyol
    20 İspanyol Açılışı | e4 e5 Nf3 Nc6 Bb5 / a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6 c3 O-O
    14 İspanyol Açılışı: Morphy Savunması | e4 e5 Nf3 Nc6 Bb5 a6 / Ba4 Nf6 O-O Be7 Re1 b5 Bb3 O-O c3 d6 h3 Na5 Bc2 c5
    12 İspanyol Açılışı: Kapalı Varyant | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 / Re1 b5 Bb3 d6 c3 O-O h3 Bb7 d4 Re8
    8 İspanyol Açılışı: Kapalı, d3 Sistemi | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 d3 / d6 c3 g6 O-O Bg7 Re1 O-O
    3 İspanyol Açılışı: Chigorin Savunması | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6 c3 O-O h3 Na5 / Bc2 c5 d4 Qc7 Nbd2
    3 İspanyol Açılışı: Breyer Savunması | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6 c3 O-O h3 Nb8 / d4 Nbd7 Nbd2 Bb7
    2 İspanyol Açılışı: Zaitsev Varyantı | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6 c3 O-O h3 Bb7 d4 Re8
    4 İspanyol Açılışı: Marshall Atağı | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 O-O c3 d5 / exd5 Nxd5 Nxe5 Nxe5 Rxe5 c6 d4 Bd6 Re1
    3 İspanyol Açılışı: Marshall'a Karşı 8.a4 | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 O-O a4 / Bb7 d3 d6 Nbd2
    6 İspanyol Açılışı: Açık Varyant | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Nxe4 / d4 b5 Bb3 d5 dxe5 Be6 Nbd2 Nc5 c3
    4 İspanyol Açılışı: Arkhangelsk Varyantı | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O b5 Bb3 Bb7 / d3 Be7 Nc3 O-O
    4 İspanyol Açılışı: Møller Savunması | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Bc5 / c3 b5 Bc2 d5 d4 dxe4 dxc5 Qxd1 Bxd1 exf3
    6 İspanyol Açılışı: Değişim Varyantı | e4 e5 Nf3 Nc6 Bb5 a6 Bxc6 / dxc6 O-O f6 d4 exd4 Nxd4 c5 Nb3 Qxd1 Rxd1
    3 İspanyol Açılışı: Yeni Steinitz Savunması | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 d6 / c3 Bd7 d4 Nge7 O-O Ng6
    0 Nuh'un Gemisi Tuzağı | e4 e5 Nf3 Nc6 Bb5 a6 Ba4 d6 d4 b5 Bb3 Nxd4 Nxd4 exd4 Qxd4 c5
    12 İspanyol Açılışı: Berlin Savunması | e4 e5 Nf3 Nc6 Bb5 Nf6 / O-O Nxe4 Re1 Nd6 Nxe5 Be7 Bf1 Nxe5 Rxe5 O-O
    8 İspanyol Açılışı: Berlin Oyunsonu | e4 e5 Nf3 Nc6 Bb5 Nf6 O-O Nxe4 d4 Nd6 Bxc6 dxc6 dxe5 Nf5 Qxd8+ Kxd8 / Nc3 Ke8 h3 h5
    8 İspanyol Açılışı: Berlin Savunması, 4.d3 | e4 e5 Nf3 Nc6 Bb5 Nf6 d3 / Bc5 c3 O-O O-O d6 h3 a6
    3 İspanyol Açılışı: Klasik Savunma | e4 e5 Nf3 Nc6 Bb5 Bc5 / c3 Nf6 d4 exd4 e5 Ne4 O-O
    3 İspanyol Açılışı: Steinitz Savunması | e4 e5 Nf3 Nc6 Bb5 d6 / d4 Bd7 Nc3 Nf6 O-O Be7
    1 İspanyol Açılışı: Schliemann Gambiti | e4 e5 Nf3 Nc6 Bb5 f5 / d3 fxe4 dxe4 Nf6 O-O Bc5
    2 İspanyol Açılışı: Fianketto Savunması | e4 e5 Nf3 Nc6 Bb5 g6 / c3 a6 Ba4 d6 d4 Bd7
    1 İspanyol Açılışı: Bird Savunması | e4 e5 Nf3 Nc6 Bb5 Nd4 / Nxd4 exd4 O-O c6 Bc4
    1 İspanyol Açılışı: Cozio Savunması | e4 e5 Nf3 Nc6 Bb5 Nge7 / O-O g6 c3 Bg7 d4 exd4 cxd4 d5

    # Sicilya
    12 Sicilya Savunması | e4 c5 / Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6
    0 Sicilya Savunması: Açık Varyant | e4 c5 Nf3 d6 d4 cxd4 Nxd4
    28 Sicilya Savunması: Najdorf Varyantı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 / Be3 e5 Nb3 Be6 f3 Be7 Qd2 O-O O-O-O Nbd7
    16 Sicilya Savunması: Najdorf, İngiliz Atağı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 Be3 / e6 f3 b5 Qd2 Nbd7 g4
    12 Sicilya Savunması: Najdorf, 6.Bg5 | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 Bg5 / e6 f4 Be7 Qf3 Qc7 O-O-O Nbd7
    1 Sicilya Savunması: Najdorf, Zehirli Piyon | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 Bg5 e6 f4 Qb6 / Qd2 Qxb2 Rb1 Qa3
    10 Sicilya Savunması: Najdorf, Opočenský Varyantı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 Be2 / e5 Nb3 Be7 O-O O-O Be3 Be6
    6 Sicilya Savunması: Najdorf, Fischer-Sozin Atağı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 Bc4 / e6 Bb3 b5 O-O Be7 Qf3
    6 Sicilya Savunması: Najdorf, Adams Atağı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 h3 / e5 Nde2 h5 g3 Be7 Bg2
    14 Sicilya Savunması: Ejder Varyantı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 g6 / Be2 Bg7 O-O O-O Be3 Nc6 Nb3
    12 Sicilya Savunması: Ejder, Yugoslav Atağı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 g6 Be3 Bg7 f3 / O-O Qd2 Nc6 Bc4 Bd7 O-O-O Rc8 Bb3 Ne5
    4 Sicilya Savunması: Ejder, Klasik Varyant | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 g6 Be2 / Bg7 O-O O-O Be3 Nc6
    10 Sicilya Savunması: Scheveningen Varyantı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 e6 / Be2 Be7 O-O O-O f4 Nc6 Be3
    4 Sicilya Savunması: Scheveningen, Keres Atağı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 e6 g4 / h6 h4 Nc6 Rg1 d5
    12 Sicilya Savunması: Klasik Varyant | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 Nc6 / Bg5 e6 Qd2 a6 O-O-O Bd7 f4
    6 Sicilya Savunması: Richter-Rauzer Atağı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 Nc6 Bg5 / e6 Qd2 Be7 O-O-O O-O f4 Nxd4 Qxd4
    1 Sicilya Savunması: Sozin Atağı | e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 Nc6 Bc4 / Qb6 Nb3 e6 O-O Be7
    8 Sicilya Savunması: Moskova Varyantı | e4 c5 Nf3 d6 Bb5+ / Bd7 Bxd7+ Qxd7 O-O Nc6 c3 Nf6 Re1 e6 d4
    4 Sicilya Savunması: Vezirle Geri Alma Varyantı | e4 c5 Nf3 d6 d4 cxd4 Qxd4 / Nc6 Bb5 Bd7 Bxc6 Bxc6 Nc3 Nf6 Bg5 e6
    8 Sicilya Savunması: Eski Sicilya | e4 c5 Nf3 Nc6 / d4 cxd4 Nxd4 Nf6 Nc3 d6 Be2 e5
    16 Sicilya Savunması: Sveshnikov Varyantı | e4 c5 Nf3 Nc6 d4 cxd4 Nxd4 Nf6 Nc3 e5 / Ndb5 d6 Bg5 a6 Na3 b5 Nd5 Be7 Bxf6 Bxf6
    1 Sicilya Savunması: Kalaşnikof Varyantı | e4 c5 Nf3 Nc6 d4 cxd4 Nxd4 e5 / Nb5 d6 c4 Be7 N1c3 a6 Na3
    10 Sicilya Savunması: Hızlandırılmış Ejder | e4 c5 Nf3 Nc6 d4 cxd4 Nxd4 g6 / Nc3 Bg7 Be3 Nf6 Bc4 O-O Bb3 d6
    6 Sicilya Savunması: Maróczy Kurulumu | e4 c5 Nf3 Nc6 d4 cxd4 Nxd4 g6 c4 / Nf6 Nc3 d6 Be2 Nxd4 Qxd4 Bg7 Be3 O-O
    14 Sicilya Savunması: Rossolimo Varyantı | e4 c5 Nf3 Nc6 Bb5 / g6 Bxc6 dxc6 d3 Bg7 h3 Nf6 Nc3
    8 Sicilya Savunması: Rossolimo, e6 Sistemi | e4 c5 Nf3 Nc6 Bb5 e6 / O-O Nge7 Re1 a6 Bf1 d5
    6 Sicilya Savunması: Fransız Varyantı | e4 c5 Nf3 e6 / d4 cxd4 Nxd4 Nc6 Nc3 a6 Be2 Qc7 O-O Nf6
    10 Sicilya Savunması: Taymanov Varyantı | e4 c5 Nf3 e6 d4 cxd4 Nxd4 Nc6 / Nc3 Qc7 Be3 a6 Qd2 Nf6 O-O-O Bb4
    8 Sicilya Savunması: Kan Varyantı | e4 c5 Nf3 e6 d4 cxd4 Nxd4 a6 / Bd3 Nf6 O-O Qc7 Qe2 d6 c4 g6
    4 Sicilya Savunması: Dört At Varyantı | e4 c5 Nf3 e6 d4 cxd4 Nxd4 Nf6 Nc3 Nc6 / Nxc6 bxc6 e5 Nd5 Ne4 Qc7 f4
    1 Sicilya Savunması: O'Kelly Varyantı | e4 c5 Nf3 a6 / c3 d5 exd5 Qxd5 d4 Nf6
    1 Sicilya Savunması: Nimzowitsch Varyantı | e4 c5 Nf3 Nf6 / e5 Nd5 Nc3 e6 Nxd5 exd5 d4 Nc6
    4 Sicilya Savunması: Hiper Hızlandırılmış Ejder | e4 c5 Nf3 g6 / d4 cxd4 Nxd4 Nc6 Nc3 Bg7 Be3 Nf6
    14 Sicilya Savunması: Alapin Varyantı | e4 c5 c3 / Nf6 e5 Nd5 d4 cxd4 Nf3 Nc6 cxd4 d6 Bc4 Nb6 Bb5 dxe5
    8 Sicilya Savunması: Alapin, 2...d5 | e4 c5 c3 d5 / exd5 Qxd5 d4 Nf6 Nf3 Bg4 Be2 e6 O-O Nc6
    10 Sicilya Savunması: Kapalı Varyant | e4 c5 Nc3 / Nc6 g3 g6 Bg2 Bg7 d3 d6 Be3 e6 Qd2
    6 Sicilya Savunması: Grand Prix Atağı | e4 c5 Nc3 Nc6 f4 / g6 Nf3 Bg7 Bb5 Nd4 O-O Nxb5 Nxb5 d5
    4 Sicilya Savunması: Smith-Morra Gambiti | e4 c5 d4 cxd4 c3 / dxc3 Nxc3 Nc6 Nf3 d6 Bc4 e6 O-O Nf6 Qe2 Be7 Rd1
    0 Sicilya Savunması: Kanat Gambiti | e4 c5 b4
    1 Sicilya Savunması: Bowdler Atağı | e4 c5 Bc4 / e6 Nc3 Nc6 d3 Nf6

    # Fransız
    11 Fransız Savunması | e4 e6 / d4 d5 Nc3 Nf6 e5 Nfd7 f4 c5 Nf3 Nc6 Be3
    0 Fransız Savunması: Normal Varyant | e4 e6 d4 d5
    7 Fransız Savunması: Klasik Varyant | e4 e6 d4 d5 Nc3 Nf6 / Bg5 Be7 e5 Nfd7 Bxe7 Qxe7 f4 O-O Nf3 c5
    7 Fransız Savunması: Steinitz Varyantı | e4 e6 d4 d5 Nc3 Nf6 e5 / Nfd7 f4 c5 Nf3 Nc6 Be3 cxd4 Nxd4 Bc5
    10 Fransız Savunması: Winawer Varyantı | e4 e6 d4 d5 Nc3 Bb4 / e5 c5 a3 Bxc3+ bxc3 Ne7 Nf3 Nbc6
    3 Fransız Savunması: Winawer, Zehirli Piyon | e4 e6 d4 d5 Nc3 Bb4 e5 c5 a3 Bxc3+ bxc3 Ne7 Qg4 / Qc7 Qxg7 Rg8 Qxh7 cxd4 Ne2 Nbc6
    3 Fransız Savunması: MacCutcheon Varyantı | e4 e6 d4 d5 Nc3 Nf6 Bg5 Bb4 / e5 h6 Bd2 Bxc3 bxc3 Ne4 Qg4
    4 Fransız Savunması: Rubinstein Varyantı | e4 e6 d4 d5 Nc3 dxe4 / Nxe4 Nd7 Nf3 Ngf6 Nxf6+ Nxf6 Bd3 c5
    8 Fransız Savunması: Tarrasch Varyantı | e4 e6 d4 d5 Nd2 / Nf6 e5 Nfd7 Bd3 c5 c3 Nc6 Ne2 cxd4 cxd4 f6
    6 Fransız Savunması: Tarrasch, Açık Sistem | e4 e6 d4 d5 Nd2 c5 / exd5 exd5 Ngf3 Nc6 Bb5 Bd6 dxc5 Bxc5 O-O Nge7
    10 Fransız Savunması: İlerleme Varyantı | e4 e6 d4 d5 e5 / c5 c3 Nc6 Nf3 Qb6 a3 Nh6 b4 cxd4 cxd4 Nf5
    6 Fransız Savunması: Değişim Varyantı | e4 e6 d4 d5 exd5 / exd5 Nf3 Nf6 Bd3 Bd6 O-O O-O
    1 Fransız Savunması: Şah Hint Atağı | e4 e6 d3 / d5 Nd2 Nf6 Ngf3 c5 g3 Nc6 Bg2 Be7 O-O

    # Caro-Kann
    11 Caro-Kann Savunması | e4 c6 / d4 d5 e5 Bf5 Nf3 e6 Be2 c5 Be3
    8 Caro-Kann Savunması: Klasik Varyant | e4 c6 d4 d5 Nc3 dxe4 Nxe4 Bf5 / Ng3 Bg6 h4 h6 Nf3 Nd7 h5 Bh7 Bd3 Bxd3 Qxd3
    5 Caro-Kann Savunması: Karpov Varyantı | e4 c6 d4 d5 Nc3 dxe4 Nxe4 Nd7 / Ng5 Ngf6 Bd3 e6 N1f3 Bd6 Qe2
    5 Caro-Kann Savunması: Tartakower Varyantı | e4 c6 d4 d5 Nc3 dxe4 Nxe4 Nf6 Nxf6+ exf6 / c3 Bd6 Bd3 O-O Qc2 Re8+ Ne2
    13 Caro-Kann Savunması: İlerleme Varyantı | e4 c6 d4 d5 e5 / Bf5 Nf3 e6 Be2 Nd7 O-O Ne7
    3 Caro-Kann Savunması: Botvinnik-Carls Savunması | e4 c6 d4 d5 e5 c5 / dxc5 e6 Be3 Ne7 c3 Nf5
    3 Caro-Kann Savunması: İlerleme, Tal Varyantı | e4 c6 d4 d5 e5 Bf5 h4 / h5 c4 e6 Nc3 Ne7 Nge2
    8 Caro-Kann Savunması: Değişim Varyantı | e4 c6 d4 d5 exd5 cxd5 / Bd3 Nc6 c3 Nf6 Bf4 Bg4 Qb3 Qd7
    6 Caro-Kann Savunması: Panov Atağı | e4 c6 d4 d5 exd5 cxd5 c4 / Nf6 Nc3 e6 Nf3 Bb4 cxd5 Nxd5 Bd2
    8 Caro-Kann Savunması: İki At Varyantı | e4 c6 Nc3 d5 Nf3 / Bg4 h3 Bxf3 Qxf3 e6 d4 Nf6
    3 Caro-Kann Savunması: Fantezi Varyantı | e4 c6 d4 d5 f3 / e6 Nc3 Bb4 Bf4 Ne7 Qd3
    1 Caro-Kann Savunması: Hillbilly Atağı | e4 c6 Bc4? / d5 Bb3 dxe4 Qh5 g6

    # Şah piyonuna diğer yanıtlar
    5 İskandinav Savunması | e4 d5 / exd5 Qxd5 Nc3 Qa5 d4 Nf6 Nf3 Bf5 Bc4 e6 Bd2 c6
    3 İskandinav Savunması: Mieses-Kotrč Varyantı | e4 d5 exd5 Qxd5 / Nc3 Qa5 d4 Nf6 Nf3 c6 Bc4 Bf5
    2 İskandinav Savunması: Gubinsky-Melts Varyantı | e4 d5 exd5 Qxd5 Nc3 Qd6 / d4 Nf6 Nf3 c6 Ne5 Nbd7
    3 İskandinav Savunması: Modern Varyant | e4 d5 exd5 Nf6 / d4 Nxd5 Nf3 g6 c4 Nb6 Nc3 Bg7
    0 İskandinav Savunması: İzlanda Gambiti | e4 d5 exd5 Nf6 c4 e6
    0 İskandinav Savunması: Portekiz Varyantı | e4 d5 exd5 Nf6 d4 Bg4
    4 Alehin Savunması | e4 Nf6 / e5 Nd5 d4 d6 Nf3 dxe5 Nxe5 c6 Be2 Bf5
    2 Alehin Savunması: Modern Varyant | e4 Nf6 e5 Nd5 d4 d6 Nf3 / Bg4 Be2 e6 O-O Be7 c4 Nb6
    1 Alehin Savunması: Dört Piyon Atağı | e4 Nf6 e5 Nd5 d4 d6 c4 Nb6 f4 / dxe5 fxe5 Nc6 Be3 Bf5 Nc3 e6 Nf3
    2 Alehin Savunması: Değişim Varyantı | e4 Nf6 e5 Nd5 d4 d6 c4 Nb6 exd6 / cxd6 Nc3 g6 Be3 Bg7 Rc1
    5 Pirc Savunması | e4 d6 d4 Nf6 Nc3 / g6 Be3 c6 Qd2 b5 Bd3 Nbd7
    3 Pirc Savunması: Klasik Varyant | e4 d6 d4 Nf6 Nc3 g6 Nf3 / Bg7 Be2 O-O O-O c6 a4
    2 Pirc Savunması: Avusturya Atağı | e4 d6 d4 Nf6 Nc3 g6 f4 / Bg7 Nf3 O-O Bd3 Na6 O-O c5
    1 Pirc Savunması: Çek Sistemi | e4 d6 d4 Nf6 Nc3 c6 / f4 Qa5 Bd3 e5 Nf3 Bg4
    4 Modern Savunma | e4 g6 / d4 Bg7 Nc3 d6 Be3 a6 Qd2 b5
    1 Modern Savunma: Üç Piyon Atağı | e4 g6 d4 Bg7 Nc3 d6 f4 / c6 Nf3 Bg4 Be3 Qb6
    2 Nimzowitsch Savunması | e4 Nc6 / d4 d5 e5 Bf5 c3 e6 Nf3
    1 Owen Savunması | e4 b6 / d4 Bb7 Bd3 e6 Nf3 c5 c3 Nf6 Qe2
    1 St. George Savunması | e4 a6 / d4 b5 Nf3 Bb7 Bd3 e6 O-O
    1 Borg Savunması | e4 g5? / d4 Bg7 Nc3 c5

    # Vezir Gambiti
    0 Kapalı Oyun | d4 d5
    0 Vezir Gambiti | d4 d5 c4
    29 Vezir Gambiti Reddi | d4 d5 c4 e6 / Nc3 Nf6 Bg5 Be7 e3 O-O Nf3 h6 Bh4 b6
    22 Vezir Gambiti Reddi: Klasik Varyant | d4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 / e3 O-O Nf3 Nbd7 Rc1 c6 Bd3 dxc4 Bxc4 Nd5
    5 Vezir Gambiti Reddi: Ortodoks Savunma | d4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 e3 O-O Nf3 Nbd7
    7 Vezir Gambiti Reddi: Tartakower Savunması | d4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 e3 O-O Nf3 h6 Bh4 b6 / Be2 Bb7 Bxf6 Bxf6 cxd5 exd5
    5 Vezir Gambiti Reddi: Lasker Savunması | d4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 e3 O-O Nf3 h6 Bh4 Ne4 / Bxe7 Qxe7 Rc1 c6 Bd3 Nxc3 Rxc3 dxc4 Bxc4
    14 Vezir Gambiti Reddi: Değişim Varyantı | d4 d5 c4 e6 Nc3 Nf6 cxd5 exd5 / Bg5 c6 e3 Be7 Bd3 Nbd7 Qc2 O-O Nf3 Re8
    14 Vezir Gambiti Reddi: Bf4 Varyantı | d4 d5 c4 e6 Nc3 Nf6 Nf3 Be7 Bf4 / O-O e3 c5 dxc5 Bxc5 Qc2 Nc6
    7 Vezir Gambiti Reddi: Ragozin Savunması | d4 d5 c4 e6 Nc3 Nf6 Nf3 Bb4 / Bg5 h6 Bxf6 Qxf6 e3 O-O Rc1 dxc4 Bxc4
    4 Vezir Gambiti Reddi: Cambridge Springs Savunması | d4 d5 c4 e6 Nc3 Nf6 Bg5 Nbd7 e3 c6 Nf3 Qa5 / Nd2 Bb4 Qc2 O-O Be2
    0 Vezir Gambiti Reddi: Fil Tuzağı | d4 d5 c4 e6 Nc3 Nf6 Bg5 Nbd7 cxd5 exd5 Nxd5 Nxd5 Bxd8 Bb4+
    5 Tarrasch Savunması | d4 d5 c4 e6 Nc3 c5 / cxd5 exd5 Nf3 Nc6 g3 Nf6 Bg2 Be7 O-O O-O
    4 Yarı Tarrasch Savunması | d4 d5 c4 e6 Nc3 Nf6 Nf3 c5 / cxd5 Nxd5 e4 Nxc3 bxc3 cxd4 cxd4 Bb4+ Bd2 Bxd2+ Qxd2 O-O
    16 Vezir Gambiti Kabulü | d4 d5 c4 dxc4 / Nf3 Nf6 e3 e6 Bxc4 c5 O-O a6 Bb3 Nc6
    7 Vezir Gambiti Kabulü: Merkez Varyantı | d4 d5 c4 dxc4 e4 / e5 Nf3 exd4 Bxc4 Nc6 O-O Be6
    4 Vezir Gambiti Kabulü: Klasik Varyant | d4 d5 c4 dxc4 Nf3 Nf6 e3 e6 Bxc4 c5 O-O a6
    1 Chigorin Savunması | d4 d5 c4 Nc6 / Nc3 dxc4 Nf3 Nf6 e4 Bg4 Be3
    1 Albin Karşı Gambiti | d4 d5 c4 e5? / dxe5 d4 Nf3 Nc6 g3 Nge7 Bg2 Ng6 O-O
    1 Albin Karşı Gambiti: Lasker Tuzağı | d4 d5 c4 e5? dxe5 d4 e3? Bb4+ Bd2 dxe3 / fxe3 Qh4+ g3 Qe4
    1 Baltık Savunması | d4 d5 c4 Bf5 / cxd5 Bxb1 Qa4+ c6 Rxb1 Qxd5 Nf3
    1 Marshall Savunması | d4 d5 c4 Nf6? / cxd5 Nxd5 Nf3 g6 e4 Nb6 h3

    # Slav
    18 Slav Savunması | d4 d5 c4 c6 / Nf3 Nf6 Nc3 dxc4 a4 Bf5 e3 e6 Bxc4 Bb4 O-O O-O
    7 Slav Savunması: Çek Varyantı | d4 d5 c4 c6 Nf3 Nf6 Nc3 dxc4 a4 Bf5 / Ne5 Nbd7 Nxc4 Nb6 Ne5 a5
    7 Slav Savunması: Chebanenko Varyantı | d4 d5 c4 c6 Nf3 Nf6 Nc3 a6 / e3 b5 b3 Bg4 Be2 Nbd7
    7 Slav Savunması: Değişim Varyantı | d4 d5 c4 c6 cxd5 / cxd5 Bf4 Nc6 e3 Nf6 Nc3 a6 Bd3 Bg4
    5 Slav Savunması: Sessiz Varyant | d4 d5 c4 c6 Nf3 Nf6 e3 / Bf5 Nc3 e6 Nh4 Bg6 Nxg6 hxg6
    0 Slav Savunması: Winawer Karşı Gambiti | d4 d5 c4 c6 Nc3 e5
    13 Yarı Slav Savunması | d4 d5 c4 c6 Nf3 Nf6 Nc3 e6 / e3 Nbd7 Qc2 Bd6 Bd3 O-O O-O dxc4 Bxc4
    11 Yarı Slav Savunması: Meran Varyantı | d4 d5 c4 c6 Nf3 Nf6 Nc3 e6 e3 Nbd7 Bd3 dxc4 Bxc4 b5 / Bd3 Bb7 O-O a6 e4 c5 d5
    5 Yarı Slav Savunması: Botvinnik Varyantı | d4 d5 c4 c6 Nf3 Nf6 Nc3 e6 Bg5 dxc4 / e4 b5 e5 h6 Bh4 g5 Nxg5 hxg5 Bxg5 Nbd7
    5 Yarı Slav Savunması: Moskova Varyantı | d4 d5 c4 c6 Nf3 Nf6 Nc3 e6 Bg5 h6 / Bxf6 Qxf6 e3 Nd7 Bd3 dxc4 Bxc4 g6
    1 Yarı Slav Savunması: Marshall Gambiti | d4 d5 c4 c6 Nc3 e6 e4 / dxe4 Nxe4 Bb4+ Bd2 Qxd4 Bxb4 Qxe4+ Be2

    # Vezir piyonu sistemleri
    10 Londra Sistemi | d4 d5 Bf4 / Nf6 e3 c5 c3 Nc6 Nd2 e6 Ngf3 Bd6 Bg3 O-O Bd3
    6 Londra Sistemi: Klasik Kurulum | d4 d5 Nf3 Nf6 Bf4 / c5 e3 Nc6 Nbd2 e6 c3 Bd6 Bg3
    4 Londra Sistemi: Hint Kurulumu | d4 Nf6 Bf4 / g6 Nc3 d5 e3 Bg7 h4 c5
    3 | d4 Nf6 Nf3 g6 Bf4 Bg7 e3 O-O Be2 d6 h3 c5 c3
    4 Colle Sistemi | d4 d5 Nf3 Nf6 e3 / e6 Bd3 c5 c3 Nc6 Nbd2 Bd6 O-O O-O
    2 Colle-Zukertort Sistemi | d4 d5 Nf3 Nf6 e3 e6 Bd3 c5 b3 / Nc6 O-O Bd6 Bb2 O-O Nbd2
    1 Taş Duvar Atağı | d4 d5 e3 Nf6 Bd3 c5 c3 Nc6 f4 / Bg4 Nf3 e6 O-O Bd6
    2 Torre Atağı | d4 Nf6 Nf3 e6 Bg5 / c5 e3 Be7 Nbd2 d5 c3 Nc6 Bd3
    3 Trompowsky Atağı | d4 Nf6 Bg5 / e6 e4 h6 Bxf6 Qxf6 Nc3 d6 Qd2 g5
    2 Trompowsky Atağı: Ne4 Varyantı | d4 Nf6 Bg5 Ne4 / Bf4 d5 e3 c5 Bd3 Nf6
    2 Richter-Veresov Atağı | d4 d5 Nc3 Nf6 Bg5 / Nbd7 Nf3 g6 e3 Bg7 Bd3 O-O O-O
    2 Jobava Londra Sistemi | d4 d5 Nc3 Nf6 Bf4 / c5 e4 Nxe4 Nxe4 dxe4 dxc5 Qa5+ c3
    1 Blackmar-Diemer Gambiti | d4 d5 e4? / dxe4 Nc3 Nf6 f3 exf3 Nxf3 g6 Bc4 Bg7 O-O O-O
    1 Englund Gambiti | d4 e5? / dxe5 Nc6 Nf3 Qe7 Bf4 Qb4+ Bd2 Qxb2 Nc3

    # Hint savunmaları
    0 Hint Savunması | d4 Nf6
    0 Hint Savunması: Normal Varyant | d4 Nf6 c4
    22 Nimzo-Hint Savunması | d4 Nf6 c4 e6 Nc3 Bb4 / e3 O-O Bd3 d5 Nf3 c5 O-O dxc4 Bxc4 Nbd7
    14 Nimzo-Hint Savunması: Rubinstein Varyantı | d4 Nf6 c4 e6 Nc3 Bb4 e3 / O-O Nf3 d5 Bd3 c5 O-O Nc6 a3 Bxc3 bxc3
    14 Nimzo-Hint Savunması: Klasik Varyant | d4 Nf6 c4 e6 Nc3 Bb4 Qc2 / O-O a3 Bxc3+ Qxc3 d5 Nf3 dxc4 Qxc4 b6
    1 Nimzo-Hint Savunması: Sämisch Varyantı | d4 Nf6 c4 e6 Nc3 Bb4 a3 / Bxc3+ bxc3 c5 e3 Nc6 Bd3 O-O Ne2 b6
    4 Nimzo-Hint Savunması: Kasparov Varyantı | d4 Nf6 c4 e6 Nc3 Bb4 Nf3 / c5 g3 cxd4 Nxd4 O-O Bg2 d5
    1 Nimzo-Hint Savunması: Leningrad Varyantı | d4 Nf6 c4 e6 Nc3 Bb4 Bg5 / h6 Bh4 c5 d5 d6 e3 Bxc3+ bxc3 e5
    1 Nimzo-Hint Savunması: f3 Varyantı | d4 Nf6 c4 e6 Nc3 Bb4 f3 / d5 a3 Bxc3+ bxc3 c5 cxd5 Nxd5
    14 Vezir Hint Savunması | d4 Nf6 c4 e6 Nf3 b6 / g3 Ba6 b3 Bb4+ Bd2 Be7 Bg2 c6 Bc3 d5
    7 Vezir Hint Savunması: Klasik Varyant | d4 Nf6 c4 e6 Nf3 b6 g3 Bb7 / Bg2 Be7 O-O O-O Nc3 Ne4 Qc2 Nxc3
    4 Vezir Hint Savunması: Petrosyan Varyantı | d4 Nf6 c4 e6 Nf3 b6 a3 / Bb7 Nc3 d5 cxd5 Nxd5 e3 Be7
    7 Bogo-Hint Savunması | d4 Nf6 c4 e6 Nf3 Bb4+ / Bd2 Qe7 g3 Nc6 Bg2 Bxd2+ Nbxd2 d6 O-O
    22 Katalan Açılışı | d4 Nf6 c4 e6 g3 / d5 Bg2 Be7 Nf3 O-O O-O dxc4 Qc2 a6 Qxc4 b5 Qc2 Bb7
    11 Katalan Açılışı: Açık Varyant | d4 Nf6 c4 e6 g3 d5 Bg2 dxc4 / Nf3 a6 O-O Nc6 e3 Bd7 Qe2 b5
    7 Katalan Açılışı: Kapalı Varyant | d4 Nf6 c4 e6 g3 d5 Bg2 Be7 Nf3 O-O O-O c6 / Qc2 Nbd7 Nbd2 b6 e4
    4 Budapeşte Gambiti | d4 Nf6 c4 e5 / dxe5 Ng4 Bf4 Nc6 Nf3 Bb4+ Nbd2 Qe7 e3 Ngxe5
    0 Budapeşte Gambiti: Fajarowicz Varyantı | d4 Nf6 c4 e5 dxe5 Ne4
    4 Eski Hint Savunması | d4 Nf6 c4 d6 Nc3 e5 / Nf3 Nbd7 e4 Be7 Be2 O-O O-O c6

    # Şah Hint ve Grünfeld
    14 Şah Hint Savunması | d4 Nf6 c4 g6 Nc3 Bg7 / e4 d6 Nf3 O-O Be2 e5 O-O Nc6 d5 Ne7
    0 Şah Hint Savunması: Normal Varyant | d4 Nf6 c4 g6 Nc3 Bg7 e4 d6
    11 Şah Hint Savunması: Klasik Varyant | d4 Nf6 c4 g6 Nc3 Bg7 e4 d6 Nf3 O-O Be2 / e5 O-O Na6 Be3 Ng4 Bg5
    5 Şah Hint Savunması: Mar del Plata Varyantı | d4 Nf6 c4 g6 Nc3 Bg7 e4 d6 Nf3 O-O Be2 e5 O-O Nc6 d5 Ne7 / Ne1 Nd7 Nd3 f5 Bd2
    9 Şah Hint Savunması: Sämisch Varyantı | d4 Nf6 c4 g6 Nc3 Bg7 e4 d6 f3 / O-O Be3 c5 Nge2 Nc6 d5 Ne5
    1 Şah Hint Savunması: Dört Piyon Atağı | d4 Nf6 c4 g6 Nc3 Bg7 e4 d6 f4 / O-O Nf3 c5 d5 e6 Be2 exd5 cxd5
    4 Şah Hint Savunması: Averbah Varyantı | d4 Nf6 c4 g6 Nc3 Bg7 e4 d6 Be2 O-O Bg5 / c5 d5 h6 Bf4 e6 dxe6 Bxe6
    4 Şah Hint Savunması: Makogonov Varyantı | d4 Nf6 c4 g6 Nc3 Bg7 e4 d6 h3 / O-O Nf3 e5 d5 a5 Bg5 Na6
    7 Şah Hint Savunması: Fianketto Varyantı | d4 Nf6 c4 g6 Nf3 Bg7 g3 / O-O Bg2 d6 O-O Nbd7 Nc3 e5 e4 c6
    16 Grünfeld Savunması | d4 Nf6 c4 g6 Nc3 d5 / cxd5 Nxd5 e4 Nxc3 bxc3 Bg7 Nf3 c5 Rb1 O-O Be2
    9 Grünfeld Savunması: Değişim Varyantı | d4 Nf6 c4 g6 Nc3 d5 cxd5 Nxd5 e4 / Nxc3 bxc3 Bg7 Bc4 c5 Ne2 Nc6 Be3 O-O O-O
    7 Grünfeld Savunması: Rus Sistemi | d4 Nf6 c4 g6 Nc3 d5 Nf3 Bg7 Qb3 / dxc4 Qxc4 O-O e4 a6 Be2 b5 Qb3 Nc6
    4 Grünfeld Savunması: Bf4 Varyantı | d4 Nf6 c4 g6 Nc3 d5 Bf4 / Bg7 e3 c5 dxc5 Qa5 Rc1 dxc4 Bxc4 O-O
    4 Yeni Grünfeld Savunması | d4 Nf6 c4 g6 g3 Bg7 Bg2 d5 / cxd5 Nxd5 Nf3 O-O O-O Nb6 Nc3 Nc6

    # Benoni, Volga, Hollanda
    4 Benoni Savunması | d4 Nf6 c4 c5 d5 / e6 Nc3 exd5 cxd5 d6 e4 g6 Nf3 Bg7 Be2 O-O
    3 Modern Benoni Savunması | d4 Nf6 c4 c5 d5 e6 Nc3 exd5 cxd5 d6 / Nf3 g6 g3 Bg7 Bg2 O-O O-O
    1 Modern Benoni Savunması: Taymanov Atağı | d4 Nf6 c4 c5 d5 e6 Nc3 exd5 cxd5 d6 e4 g6 f4 Bg7 Bb5+ / Nfd7 a4 O-O Nf3 Na6 O-O
    2 Çek Benoni Savunması | d4 Nf6 c4 c5 d5 e5 / Nc3 d6 e4 Be7 Nf3 O-O h3
    1 Eski Benoni Savunması | d4 c5 / d5 Nf6 Nc3 g6 e4 d6 Nf3 Bg7
    4 Volga Gambiti | d4 Nf6 c4 c5 d5 b5 / cxb5 a6 bxa6 g6 Nc3 Bxa6 g3 d6 Bg2 Bg7
    2 Volga Gambiti: Reddedilen | d4 Nf6 c4 c5 d5 b5 Nf3 / g6 cxb5 a6 b6 d6 Nc3 Nbd7
    1 Blumenfeld Gambiti | d4 Nf6 c4 e6 Nf3 c5 d5 b5 / Bg5 exd5 cxd5 d6 e4 a6 a4
    4 Hollanda Savunması | d4 f5 / g3 Nf6 Bg2 e6 Nf3 d5 O-O Bd6 c4 c6
    3 Hollanda Savunması: Leningrad Varyantı | d4 f5 g3 Nf6 Bg2 g6 / Nf3 Bg7 O-O O-O c4 d6 Nc3 Qe8
    2 Hollanda Savunması: Klasik Varyant | d4 f5 c4 Nf6 g3 e6 Bg2 Be7 / Nf3 O-O O-O d6 Nc3 Qe8
    2 Hollanda Savunması: Taş Duvar Varyantı | d4 f5 c4 Nf6 g3 e6 Bg2 d5 / Nf3 c6 O-O Bd6 b3 Qe7
    1 Hollanda Savunması: Staunton Gambiti | d4 f5 e4 / fxe4 Nc3 Nf6 Bg5 Nc6 d5 Ne5 Qd4 Nf7
    1 Hollanda Savunması: Hopton Atağı | d4 f5 Bg5 / g6 Nc3 Bg7 h4 h6 Bf4 Nf6 e3

    # İngiliz ve Réti
    16 İngiliz Açılışı: Ters Sicilya | c4 e5 / Nc3 Nf6 g3 d5 cxd5 Nxd5 Bg2 Nb6 Nf3 Nc6 O-O Be7
    18 İngiliz Açılışı: Dört At Varyantı | c4 e5 Nc3 Nf6 Nf3 Nc6 / g3 d5 cxd5 Nxd5 Bg2 Nb6 O-O Be7 d3 O-O
    8 İngiliz Açılışı: Kapalı Sistem | c4 e5 Nc3 Nc6 g3 g6 / Bg2 Bg7 d3 d6 e4 Nge7 Nge2 O-O O-O
    16 İngiliz Açılışı: Simetrik Varyant | c4 c5 / Nf3 Nf6 Nc3 Nc6 g3 d5 cxd5 Nxd5 Bg2 Nc7
    5 İngiliz Açılışı: Simetrik, Dört At Varyantı | c4 c5 Nf3 Nf6 Nc3 Nc6 / d4 cxd4 Nxd4 e6 g3 Qb6 Nb3
    8 İngiliz Açılışı: İngiliz-Hint Savunması | c4 Nf6 / Nc3 e6 e4 d5 e5 d4 exf6 dxc3 bxc3 Qxf6 Nf3
    5 İngiliz Açılışı: Mikenas-Carls Varyantı | c4 Nf6 Nc3 e6 e4 / d5 e5 d4 exf6 dxc3 bxc3 Qxf6 d4
    8 İngiliz Açılışı: Agincourt Savunması | c4 e6 / Nf3 d5 g3 Nf6 Bg2 Be7 O-O O-O b3 c5
    5 İngiliz Açılışı: Botvinnik Sistemi | c4 g6 Nc3 Bg7 g3 e5 Bg2 d6 e4 / Nc6 Nge2 Nge7 O-O O-O d3
    5 | c4 Nf6 Nc3 g6 g3 Bg7 Bg2 O-O Nf3 d6 O-O e5 d3 Nc6
    5 | c4 c6 Nf3 d5 g3 Nf6 Bg2 Bf5 O-O e6 d3
    21 | Nf3 d5 d4 Nf6 c4 e6 g3 Be7 Bg2 O-O O-O dxc4 Qc2
    10 Réti Açılışı: Réti Gambiti | Nf3 d5 c4 / e6 g3 Nf6 Bg2 Be7 O-O O-O b3 c5 Bb2
    1 Réti Açılışı: Kabul Edilen Gambit | Nf3 d5 c4 dxc4 / Na3 c5 Nxc4 Nc6 g3 f6 Bg2 e5
    5 Réti Açılışı: İlerleme Varyantı | Nf3 d5 c4 d4 / g3 c5 Bg2 Nc6 d3 e5 O-O
    10 Şah Hint Atağı | Nf3 d5 g3 / Nf6 Bg2 c6 O-O Bg4 d3 Nbd7 Nbd2 e5 e4
    16 | Nf3 Nf6 c4 g6 Nc3 Bg7 e4 d6 d4 O-O Be2 e5 O-O Nc6
    10 | Nf3 Nf6 c4 e6 Nc3 d5 d4 Be7 Bf4 O-O e3
    5 | Nf3 Nf6 g3 g6 Bg2 Bg7 O-O O-O d3 d6 e4 e5
    8 | Nf3 c5 c4 Nc6 Nc3 g6 g3 Bg7 Bg2 e6 O-O Nge7
    8 | Nf3 g6 d4 Bg7 c4 Nf6 Nc3 O-O e4 d6
    1 | Nf3 e6 c4 d5 d4 Nf6 Nc3 c6
    """
}
