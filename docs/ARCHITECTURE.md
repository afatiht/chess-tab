# ChessTab mimarisi

macOS 14+ menü çubuğunda yaşayan, bilgisayara karşı satranç oyunu. Arayüz dili Türkçedir. Dış bağımlılık ve ikili varlık (resim/ses dosyası) yoktur: taşlar vektör, sesler sentezdir. Ağ erişimi üçtür: GitHub Releases üzerinden sürüm denetimi ve güncelleme; kullanıcı açtıysa uçtan uca şifreli senkron; kullanıcı masa açtıysa gerçek rakiple oyun. Son ikisi kullanılmıyorsa oyun verisi hiçbir yere gönderilmez.

## Konsept: Satranç Kıraathanesi
Oyuncu, menü çubuğundaki küçük bir kıraathaneye uğrar. Rakipler müdavimlerdir; her birinin gücü, tarzı ve dili farklıdır. Rakip düşünürken çay bardağı dolar. Görsel dil: sıcak, zanaatkâr, sakin (ceviz kakma, İznik çinisi, ebru, mermer). Neon, cam efekti yığını ve genel geçer mor gradyan yok.

## Modüller
| Modül | İçerik | Platform |
|---|---|---|
| `ChessCore` | Kurallar, arama motoru, açılışlar, rakipler, koç, bulmacalar | her yer |
| `ChessPlay` | `GameStore` (oyun akışı), `AppSettings`, kayıt/istatistik, senkron ve gerçek rakip çekirdeği | her yer |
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

- **Sınırlar.** Kimlik denetimi olmadığından kota korunur: bağlantılar ağ başına (IPv6'da /64), iletiler soket başına, yazmalar oda başına sayılır. Odanın hızını aşan yazma reddedilmez, sırası gelene dek bekletilir; dürüst istemci yalnız onayı geç görür. Günlük kotası dolan oda kapanır ve yeniden bağlanan 429 alır.
- **Tek satır.** Sayaçlar yükle aynı satırdadır; silme alarmı günde en çok bir kez ileri alınır. Böylece bir hamle bir satır yazmasıdır.
- **Ölü bağlantılar.** 100 saniye sesi çıkmayan soket kapatılır ve sayılmaz. İstemci `?id=` ile rastgele bir kimlik verirse eski bağlantısı kapatılır, `peers` farklı kimlikleri sayar. Denetim bağlanma, kopma ve yazmada yapılır, kendi zamanlayıcısı yoktur.
- **Silinme.** 180 gün yazılmayan oda silinir. `rev` baştan başlayacağından bağlı kalanlar da kapatılır.
- **Sınama.** `cd sync-server && npm test` röleyi workerd içinde yerelde çalıştırır.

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
- **Boyut.** Yük 60 KB'yi aşarsa önce en eski koç yorumlarının ayrıntılı metni, sonra kısa metni düşer.
- **Şifre.** 160 bitlik anahtardan HKDF-SHA256 ile oda kimliği (`oda`) ve AES-256-GCM anahtarı (`yük`) türetilir; oda kimliği doğrulanan ek veridir. Açılamayan ya da daha yeni sürümden gelen yükün üstüne asla yazılmaz.
- **Anahtarın yeri.** Anahtar Zinciri yerine 0600 izinli `sync-key` dosyası: uygulama geliştirici kimliğiyle imzalı olmadığından Anahtar Zinciri her güncellemede izin sorardı. Dosyanın varlığı senkronun açık olduğu anlamına gelir.

## Gerçek rakip

`DuelCore` (kurallar) ve `DuelSession` (durum makinesi) `ChessPlay` içindedir ve ağ bilmez; `DuelLink` tek masanın bağlantısı, `DuelHub` masalar + takma ad + salondur.

- **Masa = oda.** Senkronla aynı röle ve ileti biçimi kullanılır. Davet kodu 80 rastgele bittir (`KAHVE-` + 20 harf, son dördü denetim); oda kimliği ve AES-GCM anahtarı ondan ayrı bir HKDF tuzuyla (`ChessTab arkadaş v1`) türetilir.
- **Ortak hal + bekleyen eylemler.** Görünen hal, röledeki son `DuelState` üstüne onaylanmamış `DuelAction`ların uygulanmışıdır. `conflict` gelince eylemler yeni halin üstüne yeniden uygulanır. Her eylem oyun ve hamle numarası taşıdığından ikinci kez uygulanamaz; onayı yolda kaybolan yazma da zararsızdır.
- **Sağlamlık.** Yük önce `isSound`dan geçer: bütün sayılar `DuelLimits` içinde, sözlük anahtarları oturanların kimliği, hamleler yasal olmalıdır. Sayaçlar taşmada uçta kalır. Diskteki kaydı bozuk olan masa sorunu söyler, kalkılabilir.
- **Denetim.** Yazmamız hep bilinen hal + bekleyen bütün eylemlerdir. Bu yüzden dürüst bir hal, bilinen hal + eylemlerimizin ilk n tanesinden yalnız rakibin eylemleriyle doğmuş olmalıdır; `origin` bu n'yi arar. Rakip bizim adımıza oynayamaz, konuşamaz, öneremez, kabul edemez, terk edemez, skoru değiştiremez. Onayı kaybolmuş eylemlerimiz ise (rövanş dahil) kendiliğinden tanınır. Uymayan hal masayı durdurur.
- **Silinen oda.** Masayı geride kalmış rakip yeniden kurduysa iki kopya `merged` ile birleşir: bizim payımız ve biten oyunlar bizdeki gibi kalır, rakipten yalnız kendi adına yapabildikleri alınır. Odayı biz kurduysak (`isReseeded`) geride kalan biz olabiliriz; rakibin ilk yazmasında oyunun sonucunda ve skorunda bir oyunluk fark kabul edilir.
- **Benzetim.** `DuelSimulationTests` iki dürüst oyuncuyu gecikme, kayıp onay, yeniden açılış ve silinen odayla rastgele oynatır; hiçbir masanın durmadığını, tahtaların ve skorun eşitlendiğini sınar. Denetime dokununca çalıştırın.
- **Tahta.** Her masanın `GameStore(duel:)` ile kurulan ayrı bir deposu vardır: motor, koç, ipucu, geri alma, defter ve kayıt kapalıdır. Ana oyun ve senkron bundan etkilenmez.
- **Salon.** `Lobby` Durable Object bekleyen iki oyuncuya aynı rastgele kodu verir ve bir şey saklamaz. Bu masaların anahtarını sunucu bir an için bilir. 20 saniyede gelmeyen rakibin masasından `leave` ile kalkılır ve arama sürer; geç gelen masanın kapandığını görüp yeniden arar.
- **Adlar.** `Nickname` üretir ve temizler. Yabancının elle yazdığı ad gösterilmez, kimliğinden türetilen üretilmiş bir ad geçer. Aynı nedenle masada serbest yazı yoktur, `DuelRemark` hazır sözleri vardır.
- **Kayıt.** `friends.json` (0600). Kalkılan masa, haberi röleye ulaşana dek listede görünmeden bekler; rakip de kalktıysa hemen silinir. `isGuest`, davetin bizim olmadığını söyler.

## Güncelleme
Tek sürüm kaynağı kökteki `VERSION` dosyasıdır. `v*` etiketi `release.yml` akışını çalıştırır; akış uygulamayı derler, test eder ve `ChessTab.zip`i GitHub Releases'e koyar.
- `ChessPlay/UpdateCore.swift`: sürüm karşılaştırma ve GitHub yanıtını çözme (her platformda test edilir)
- `ChessTab/Update/Updater.swift`: `@MainActor @Observable final class Updater` – denetle, indir, doğrula, yerine koy, yeniden başlat
- `ChessTab/Update/UpdateViews.swift`: `UpdateBanner(updater:)` ve `UpdateSettingsRow(updater:)`
