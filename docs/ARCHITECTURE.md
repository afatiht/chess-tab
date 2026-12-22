# ChessTab mimarisi

macOS 14+ menü çubuğunda yaşayan, bilgisayara karşı satranç oyunu. Arayüz dili Türkçedir. Dış bağımlılık ve ikili varlık (resim/ses dosyası) yoktur: taşlar vektör, sesler sentezdir. Ağ erişimi ikidir: GitHub Releases üzerinden sürüm denetimi ve güncelleme; kullanıcı açtıysa uçtan uca şifreli senkron. Senkron kapalıyken oyun verisi hiçbir yere gönderilmez.

## Konsept: Satranç Kıraathanesi
Oyuncu, menü çubuğundaki küçük bir kıraathaneye uğrar. Rakipler müdavimlerdir; her birinin gücü, tarzı ve dili farklıdır. Rakip düşünürken çay bardağı dolar. Görsel dil: sıcak, zanaatkâr, sakin (ceviz kakma, İznik çinisi, ebru, mermer). Neon, cam efekti yığını ve genel geçer mor gradyan yok.

## Modüller
| Modül | İçerik | Platform |
|---|---|---|
| `ChessCore` | Kurallar, arama motoru, açılışlar, rakipler, koç, bulmacalar | her yer |
| `ChessPlay` | `GameStore` (oyun akışı), `AppSettings`, kayıt/istatistik, senkron çekirdeği | her yer |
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

`state.json` ayrıca defteri (`ledger`), cihaz kimliğini ve maçın izini taşır. 1.0.0 kaydında bunlar yoktur; eldeki istatistik toplamı bu cihazın tabanı olur. `stats` alanı yalnız özettir, 1.0.0'ın da okuyabilmesi için yazılır.

## Senkron
Röle (`sync-server/worker.js`, Cloudflare Durable Object) kördür: oda başına tek şifreli yük ve artan bir `rev` tutar, `base` tutmayan yazmayı geri çevirir. Bütün karar istemcidedir.

| Dosya | İş |
|---|---|
| `ChessPlay/SyncCore.swift` | `SyncKey`, anahtar dosyası, `SyncGame`, `SyncPayload`, `SyncMerge`, röle iletileri |
| `ChessPlay/SyncLedger.swift` | Biten maçların ve bulmacaların birleşebilir defteri; `PlayerStats` buradan türetilir |
| `ChessPlay/SyncSession.swift` | Ağdan habersiz durum makinesi: gelen yük + yerel değişiklik → uygula, sor ya da gönder |
| `ChessTab/Sync/` | `SyncCrypto`, `SyncSocket`, `SyncClient`, görünümler, `--sync-selftest` |

- **İz.** Her hamle, cevap, geri alma ve yeni oyun `trail`e rastgele bir kimlik ekler (son 120). Bir maçın son kimliği ötekinin izindeyse öteki ondan türemiştir ve ileri sarılır. İz maçtan maça sürer. Kısaltılmış izlerde kayıttaki `syncBase` (son ortak kimlik) devreye girer.
- **Ayrışma.** Ortak noktadan sonra bir tarafta yalnız bilgisayar cevabı varsa (`r…`) o taraf sessizce bırakılır; hiç oynanmamış ya da bitmiş farklı oyun, sürene yer verir. Gerisi `SyncConflict`tir ve kullanıcı seçer. Seçilene dek ortak maça yazılmaz, defter yine paylaşılır. Seçim iki izi de kapsar, diğer Mac'ler ileri sarar.
- **Cevabı kim hesaplar.** Son değişikliği yapan cihaz (`writer`). Diğerleri düşünme gösterir; 12 saniyede cevap gelmezse devralır.
- **Defter.** Her cihaz yalnız kendi bölümünü yazar; yüksek `version` ötekini kapsar, bu yüzden eski maçları toplamlara katlamak güvenlidir. Aynı maç iki yerde bittiyse bir kez sayılır. Senkron öncesi puanlar toplanmaz, maç sayısıyla tartılır; sonraki maçların puan değişimi toplanır. Kayıt başka Mac'e kopyalanmış ya da yedekten dönmüşse cihaz yeni kimlik alır.
- **Boyut.** Yük 60 KB'yi aşarsa önce en eski koç yorumlarının metni düşer.
- **Şifre.** 160 bitlik anahtardan HKDF-SHA256 ile oda kimliği (`oda`) ve AES-256-GCM anahtarı (`yük`) türetilir; oda kimliği doğrulanan ek veridir. Açılamayan ya da daha yeni sürümden gelen yükün üstüne asla yazılmaz.
- **Anahtarın yeri.** Anahtar Zinciri yerine 0600 izinli `sync-key` dosyası: uygulama geliştirici kimliğiyle imzalı olmadığından Anahtar Zinciri her güncellemede izin sorardı. Dosyanın varlığı senkronun açık olduğu anlamına gelir.

## Güncelleme
Tek sürüm kaynağı kökteki `VERSION` dosyasıdır. `v*` etiketi `release.yml` akışını çalıştırır; akış uygulamayı derler, test eder ve `ChessTab.zip`i GitHub Releases'e koyar.
- `ChessPlay/UpdateCore.swift`: sürüm karşılaştırma ve GitHub yanıtını çözme (her platformda test edilir)
- `ChessTab/Update/Updater.swift`: `@MainActor @Observable final class Updater` – denetle, indir, doğrula, yerine koy, yeniden başlat
- `ChessTab/Update/UpdateViews.swift`: `UpdateBanner(updater:)` ve `UpdateSettingsRow(updater:)`
