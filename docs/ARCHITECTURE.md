# ChessTab mimarisi

macOS 14+ menü çubuğunda yaşayan, bilgisayara karşı satranç oyunu. Arayüz dili Türkçedir. Dış bağımlılık ve ikili varlık (resim/ses dosyası) yoktur: taşlar vektör, sesler sentezdir. Tek ağ erişimi, GitHub Releases üzerinden sürüm denetimi ve güncelleme indirmesidir; oyun verisi hiçbir yere gönderilmez.

## Konsept: Satranç Kıraathanesi
Oyuncu, menü çubuğundaki küçük bir kıraathaneye uğrar. Rakipler müdavimlerdir; her birinin gücü, tarzı ve dili farklıdır. Rakip düşünürken çay bardağı dolar. Görsel dil: sıcak, zanaatkâr, sakin (ceviz kakma, İznik çinisi, ebru, mermer). Neon, cam efekti yığını ve genel geçer mor gradyan yok.

## Modüller
| Modül | İçerik | Platform |
|---|---|---|
| `ChessCore` | Kurallar, arama motoru, açılışlar, rakipler, koç, bulmacalar | her yer |
| `ChessPlay` | `GameStore` (oyun akışı), `AppSettings`, kayıt/istatistik | her yer |
| `ChessTab` | SwiftUI/AppKit arayüz | macOS |

Görünümler durumu yalnızca `GameStore`, `AppSettings` ve `PanelState`ten okur; değişiklik yalnızca `GameStore` niyetleriyle yapılır.

## Arayüz modülü sözleşmesi (dosya sahipliği ve imzalar)
Hepsi `internal`, tüm görünümler `@MainActor`. Bir dosya yalnızca kendi sahibinin tanımladığı tipleri içerir.

**Theme/BoardTheme.swift**
```swift
struct BoardTheme: Identifiable {
  let id: String; let name: String            // "ceviz" Ceviz, "iznik" İznik, "gece" Gece Kahvesi, "mermer" Mermer, "ebru" Ebru
  let lightSquare, darkSquare: Color
  let frame, frameText: Color                 // çerçeve ve koordinatlar
  let background, surface: Color              // panel zemini, kart zemini
  let text, secondaryText, accent: Color
  let lastMove, selection, target, check, hint: Color
  let isDark: Bool
  static let all: [BoardTheme]
  static func with(id: String) -> BoardTheme  // bilinmiyorsa ceviz
}
extension EnvironmentValues { var boardTheme: BoardTheme }   // yazılabilir
extension Color { init(hex: String) }
```
**Theme/BoardSurface.swift** `struct BoardSurface: View { init(theme:) }` – kareler + malzeme dokusu (Canvas ile, deterministik; taş/koordinat yok), köşesiz tam kare.

**Pieces/** `struct PieceView: View { init(piece: Piece, setID: String, size: CGFloat) }`, `enum PieceSets { static let all: [(id: String, name: String)] }` – "klasik" Klasik, "selcuklu" Selçuklu, `struct PieceShape`…

**Board/BoardView.swift** `struct BoardView: View { init(store: GameStore, settings: AppSettings, size: CGFloat) }` – yüzey, işaretler, taşlar, sürükleme, terfi seçici, koç rozeti, ipucu oku, koordinat, klavye. Çerçeve payı dahil toplam kenar `size`.

**Effects/SoundPlayer.swift** `@MainActor final class SoundPlayer { init(settings: AppSettings); func play(_ event: GameEvent) }`
**Effects/CelebrationView.swift** `struct CelebrationView: View { init(trigger: Int) }` – trigger artınca konfeti (ince kâğıt/çini parçaları), tıklamayı engellemez, Reduce Motion'a uyar.
**Effects/TeaGlassView.swift** `struct TeaGlassView: View { init(isBrewing: Bool, size: CGFloat) }` – ince belli bardak; düşünürken dolar ve tüter.

**Views/RootView.swift** `struct RootView: View { init(store: GameStore, settings: AppSettings, panel: PanelState) }` – içerik boyutu kendiliğinden (intrinsic); yükseklik ≤ 760 pt (tahta 400 iken).

**App/PanelState.swift**
```swift
@MainActor @Observable final class PanelState {
  private(set) var isPinned: Bool; private(set) var isVisible: Bool
  func togglePin(); func close()
  var launchAtLogin: Bool        // SMAppService
}
```
**App/** AppDelegate, StatusItemController, FloatingPanel, HotKey, Snapshot (`ChessTab --snapshot <klasör>` arayüzü PNG olarak çizer ve çıkar).

## Kalıcılık
Her hamleden sonra `~/Library/Application Support/ChessTab/state.json` atomik yazılır; bozuksa `state.backup.json` denenir. Kayıt, konum değil **başlangıç FEN + UCI hamleler**dir; böylece geri alma, üç tekrar ve zaman makinesi yeniden açılışta da çalışır.

## Güncelleme
Tek sürüm kaynağı kökteki `VERSION` dosyasıdır. `v*` etiketi `release.yml` akışını çalıştırır; akış uygulamayı derler, test eder ve `ChessTab.zip`i GitHub Releases'e koyar.
- `ChessPlay/UpdateCore.swift`: sürüm karşılaştırma ve GitHub yanıtını çözme (her platformda test edilir)
- `ChessTab/Update/Updater.swift`: `@MainActor @Observable final class Updater` – denetle, indir, doğrula, yerine koy, yeniden başlat
- `ChessTab/Update/UpdateViews.swift`: `UpdateBanner(updater:)` ve `UpdateSettingsRow(updater:)`
