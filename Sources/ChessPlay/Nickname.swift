#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Kıraathane takma adları. Ad, "sıfat + kişi" kalıbıyla ya da hazır künyelerden üretilir.
public enum Nickname {
    public static let maxLength = 24

    static let traits = [
        "Demli", "Şekersiz", "Çift Şekerli", "Köpüklü", "Mahcup", "Şahbaz", "Uykusuz", "Dalgın", "Fiyakalı", "Rötarlı",
        "Kasketli", "Pabuçsuz", "Bıçkın", "Nazlı", "İnatçı", "Tiryaki", "Afacan", "Ağırbaşlı", "Keyifli", "Esrarengiz",
        "Gözlüklü", "Hesapçı", "Kadife", "Lodoslu", "Mavi Boncuklu", "Mırıldanan", "Narin", "Ocakbaşı", "Pişkin", "Rüzgârlı",
        "Sabırsız", "Sekizinci", "Tekerlekli", "Tılsımlı", "Veresiye", "Yıldızlı", "Zıpır", "Çapraz", "Köşebaşı", "Kravatlı",
        "Limonlu", "Meşhur", "Emekli", "Gececi", "Kestaneli", "Yan Masadaki", "Turşucu", "Simli",
    ]
    static let figures = [
        "Vezir", "Fil", "Kale", "Piyon", "At", "Şah", "Rok", "Gambit", "Çatal", "Zugzwang",
        "Simit", "Martı", "Semaver", "İnce Belli", "Kirpi", "Vapur", "Tramvay", "Baykuş", "Karga", "Leylek",
        "Pehlivan", "Kaptan", "Kâtip", "Terzi", "Lokum", "Gramofon", "Fesleğen", "Tavla Zarı", "Kedi", "Salyangoz",
        "Bekçi", "Şair", "Mandalina", "Pusula", "Fener", "Saatçi", "Kunduz", "Ispanak", "Dolmuş", "Müneccim",
    ]
    static let specials = [
        "Şahın Berberi", "Vezirin Avukatı", "Piyon Müdürü", "Filin Hortumu", "Atın Nalı Kayıp", "Son Yatay Yolcusu",
        "Rokçu Dayı", "Mat Olmam Ben", "Çayına Oynarım", "Patın Mucidi", "Taşı Elledi", "Sekizinci Piyon",
        "Gambit Perisi", "Kale Kapıcısı", "Şah Çeken Teyze", "Açmazdaki Fil", "Bir Hamle Daha", "Hamle Kaptanı",
        "Beraberlik Elçisi", "Çatalcı Süvari", "Saat Durduran", "Tahtanın Muhtarı", "Vezir Kaybettim", "L Çizen At",
    ]

    /// Farklı ad sayısı
    static var count: Int { traits.count * figures.count + specials.count }

    private static let known: Set<String> = {
        var all = Set(specials)
        for trait in traits { for figure in figures { all.insert("\(trait) \(figure)") } }
        return all
    }()

    /// `other` verilirse ondan farklı bir ad üretir. Altıda bir hazır künye çıkar.
    public static func random(differentFrom other: String? = nil) -> String {
        while true {
            let name = Int.random(in: 0..<6) == 0 ? specials.randomElement()! : "\(traits.randomElement()!) \(figures.randomElement()!)"
            if name != other { return name }
        }
    }

    /// Aynı tohum hep aynı adı verir.
    static func seeded(_ seed: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in seed.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return "\(traits[Int((hash >> 8) % UInt64(traits.count))]) \(figures[Int((hash >> 32) % UInt64(figures.count))])"
    }

    static func isGenerated(_ name: String) -> Bool { known.contains(name) }

    /// Tek satıra indirir, görünmez ve yön değiştiren karakterleri atar, kısaltır. Geriye iki harf kalmıyorsa nil.
    public static func clean(_ text: String) -> String? {
        let allowed = text.unicodeScalars.map { scalar -> Character in
            switch scalar.properties.generalCategory {
            case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator, .spaceSeparator: return " "
            default: return Character(scalar)
            }
        }
        // Tek harfe yığılmış işaretler satırdan taşmasın.
        let name = String(String(allowed).split(separator: " ").joined(separator: " ").map { $0.unicodeScalars.count > 4 ? "·" : $0 }
            .prefix(maxLength)).split(separator: " ").joined(separator: " ")
        return name.count >= 2 ? name : nil
    }
}
