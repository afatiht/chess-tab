import ChessCore
import SwiftUI

/// Bir taşın renkten bağımsız, önceden çözülmüş çizimi.
struct PieceShape {
    enum Tone {
        case shade, gleam, ink, accent
        /// Oyma çizgisi: açık taşta koyu, koyu taşta açık
        case carve
        case eye, pupil
    }

    /// Ham yol verisi
    enum Source {
        /// Malzeme geçişiyle dolan, dış çizgiye katılan gövde parçası
        case part(String)
        case fill(Tone, String)
        case line(Tone, CGFloat, String)
    }

    enum Layer {
        case part(Path, bounds: CGRect)
        case fill(Tone, Path)
        case line(Tone, CGFloat, Path)
    }

    let layers: [Layer]
    /// Tüm gövde parçaları tek yolda; dış çizgi ve ışık çizgisi bundan çekilir.
    let silhouette: Path

    init(_ sources: [Source]) {
        var silhouette = Path()
        var layers: [Layer] = []
        for source in sources {
            switch source {
            case .part(let data):
                let path = Path(svg: data)
                silhouette.addPath(path)
                layers.append(.part(path, bounds: path.boundingRect))
            case .fill(let tone, let data):
                layers.append(.fill(tone, Path(svg: data)))
            case .line(let tone, let width, let data):
                layers.append(.line(tone, width, Path(svg: data)))
            }
        }
        self.layers = layers
        self.silhouette = silhouette
    }

    static func with(setID: String, kind: PieceKind) -> PieceShape? {
        let set = setID == "selcuklu" ? SelcukluPieces.set : KlasikPieces.set
        return set[kind]
    }
}
