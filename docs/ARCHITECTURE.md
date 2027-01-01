# ChessTab mimarisi

macOS 14+ menü çubuğunda yaşayan, bilgisayara karşı satranç oyunu; yanında tek kişilik Sudoku, telefon ve tablet için bir de web sürümü vardır. Arayüz dili Türkçedir. Dış bağımlılık ve ikili varlık (resim/ses dosyası) yoktur: taşlar vektör, sesler sentezdir. Ağ erişimi üçtür: GitHub Releases üzerinden sürüm denetimi ve güncelleme; kullanıcı açtıysa uçtan uca şifreli senkron; kullanıcı masa açtıysa gerçek rakiple oyun. Son ikisi kullanılmıyorsa oyun verisi hiçbir yere gönderilmez.

## Konsept: Satranç Kıraathanesi
Oyuncu, menü çubuğundaki küçük bir kıraathaneye uğrar. Rakipler müdavimlerdir; her birinin gücü, tarzı ve dili farklıdır. Rakip düşünürken çay bardağı dolar. Görsel dil: sıcak, zanaatkâr, sakin (ceviz kakma, İznik çinisi, ebru, mermer). Neon, cam efekti yığını ve genel geçer mor gradyan yok.

## Modüller
| Modül | İçerik | Platform |
|---|---|---|
| `ChessCore` | Kurallar, arama motoru, açılışlar, rakipler, koç, bulmacalar | her yer |
| `SudokuCore` | Sudoku: bulmaca üretici, çözücü, mantık teknikleri, ipucu | her yer |
| `ChessPlay` | `GameStore` (oyun akışı), `SudokuStore` (sudoku akışı), `AppSettings`, kayıt/istatistik, senkron ve gerçek rakip çekirdeği | her yer |
| `ChessTab` | SwiftUI/AppKit arayüz | macOS |
| `web/engine` (`ChessWeb`) | Çekirdeği tarayıcıya bağlayan katman; doku, ses ve taş çizimlerini `ChessTab` kaynağından alır | WebAssembly |
| `web/site` | Bağımlılıksız JavaScript arayüz | tarayıcı |

Görünümler durumu gözlemlenebilir nesnelerden okur: oyun `GameStore`, sudoku `SudokuStore`, tercihler `AppSettings`, panel `PanelState`; güncelleme, senkron ve gerçek rakip masaları `PanelState` üzerinden `Updater`, `SyncClient` ve `DuelHub`. Oyun yalnızca `GameStore` niyetleriyle değişir; masadaki tahtanın hamleleri de aynı niyetlerden geçip `DuelSession`a gider. Diğer nesneler de durumlarını kendi yöntemleriyle değiştirir, görünümler doğrudan yazmaz (tercihler dışında).

## Arayüz modülü
Hepsi `internal`, tüm görünümler `@MainActor`. İmzaların güncel hali kaynaktadır.

| Klasör | İş |
|---|---|
| [Theme/](../Sources/ChessTab/Theme) | `BoardTheme` (`boardTheme` ortam değeri), ham renkler `BoardPalette`, kare ve malzeme dokusu `BoardSurface`. `Contrast`, yazı ve kalite renklerinin her temada en az 4.5:1 karşıtlık verdiğini `--contrast-check` ile sınar |
| [Pieces/](../Sources/ChessTab/Pieces) | Vektör taşlar: `PieceView`, `PieceSets` (Klasik, Selçuklu) |
| [Board/](../Sources/ChessTab/Board) | `BoardView`: yüzey, işaretler, taşlar, sürükleme, terfi seçici, koç rozeti, oklar, klavye imleci, VoiceOver. `size` çerçeve dahil kenardır; `takesFocus` açılışta klavye odağını tahtaya verir, tahtanın kullanmadığı tuşlar üst görünüme kalır. Ana oyunun duyuruları (rakip hamlesi, ipucu, bulmaca, koç uyarısı, sonuç) buradadır |
| [Effects/](../Sources/ChessTab/Effects) | `SoundPlayer` (sentez sesler), `CelebrationView`, `TeaGlassView`; Reduce Motion'a uyarlar |
| [Views/](../Sources/ChessTab/Views) | `RootView` ve ekranlar; ortak ölçüler `PanelMetrics` |
| [Sudoku/](../Sources/ChessTab/Sudoku) | `SudokuScreen` (masa), `SudokuHomeScreen` (bulmaca seçimi), `SudokuGridView` (tablo, klavye, VoiceOver) |
| [App/](../Sources/ChessTab/App) | `AppDelegate`, `StatusItemController`, `PanelController`, `PanelState`, `HotKey`, `Snapshot` (`--snapshot <klasör>` arayüzü PNG olarak çizer ve çıkar) |

**Tahta boyu.** `AppSettings.preferredBoardSize` kullanıcının seçimi, `boardSize` gösterilendir. `PanelController`, panelin ekranına sığan sınırı (`boardLimit`) açılışta, ekran değişince ve üstteki şeritler açılıp kapandıkça yeniden hesaplar; sınır kaydedilmez.

## Kalıcılık
Her hamleden sonra `~/Library/Application Support/ChessTab/state.json` atomik yazılır; bozuksa önce son kaydın eşi `state.backup.json`, sonra en az bir gün önceki hal `state.gunluk.json` denenir. Okunamayan dosya `state.bozuk-<an>.json`, daha yeni bir sürümün dosyası `state.surum<n>-<an>.json` adıyla saklanır (en yeni beşi). Yazılamayan kayıt panelde söylenir ve aralıklarla yeniden denenir. Kayıt, konum değil **başlangıç FEN + UCI hamleler**dir; böylece geri alma, üç tekrar ve zaman makinesi yeniden açılışta da çalışır.

Paketlenmeden (`swift run`) çalışan kopyada tek kopya koruması yoktur; kurulu uygulamanın dosyalarına yazmasın diye `ChessTab-gelistirme` klasörünü kullanır.

`state.json` ayrıca defteri (`ledger`), cihaz kimliğini ve maçın izini taşır. 1.0.0 kaydında bunlar yoktur; eldeki istatistik toplamı bu cihazın tabanı olur. `stats` alanı yalnız özettir, 1.0.0'ın da okuyabilmesi için yazılır. Cihaz kimliği ayrıca `cihaz.json` dosyasında durur: 1.0.0'a dönülüp yeniden güncellenirse eldeki toplam geçici sayılır ve ortak defterin üstüne eklenmez.

## Sudoku
Satrançla aynı panelde ikinci bir masadır; `AppSettings.activeGame` hangisinin açık olduğunu tutar. Satranç çekirdeğine dokunmaz, yalnız olay adlarını (`GameEvent`) sesler için paylaşır.

- **Üretim.** `SudokuGenerator` düzey ve tohumdan hep aynı bulmacayı çıkarır: dolu bir tablo kurar, çözüm tek kaldıkça rakam söker, sonucu `SudokuLogic` ile derecelendirir. Düzey, bulmacanın istediği en ince tekniktir (tek yer ve tek adaydan kilitli adaylara, çiftlere, üçlülere ve X-Wing'e); tahmin isteyen bulmaca verilmez.
- **Günün sudokusu.** Tohum oyuncunun yerel takvimindeki gün numarasıdır, düzey haftanın gününe bağlıdır. Aynı günde Mac ve web aynı bulmacayı verir; `SudokuTests` ve `web/test` aynı sabit örneği sınar.
- **İpucu.** `SudokuHint` sıradaki mantık adımını ve Türkçe gerekçesini verir; önce yanlış rakamı, teknik yetmezse çözümden bir kutuyu gösterir. İlk istek gösterir, ikincisi uygular.
- **Akış.** `SudokuStore` niyetleri (`select`, `enter`, `erase`, `undo`, `requestHint`, `start`, `startDaily`) ve ekran metinlerini taşır; Mac ve web aynı cümleleri gösterir. Saat yalnız masa görünürken (`setActive`) işler, 120 saniye dokunulmazsa durur.
- **Kayıt.** `sudoku.json` (eşi `sudoku.backup.json`): süren bulmaca, yazılan rakamlar, notlar, süre ve düzey düzey istatistik. Geri alma geçmişi kaydedilmez. `state.json`dan ayrıdır, senkrona katılmaz.
- **Görünüm.** Kâğıt temanın açık karesi, çizgiler çerçeve rengidir. Oyuncunun rakamları `BoardPalette.pen`, yanlışlar `wrongInk` ile yazılır; basılı rakamların ve kalemin kâğıtla karşıtlığını `--contrast-check` sınar.

## Derece ve gelişim
`ChessPlay/Progress.swift` defterden ekrana hazır bir `PlayerProgress` çıkarır; Mac ve web aynı rakamları, dönemleri ve metinleri çizer.
- **Puan eğrisi** bugünkü puandan maçların puan değişimiyle geriye kurulur, böylece hep şimdiki puanda biter. Tek tek bilinmeyen eski maçlar `ratingHistory`den tarihsiz noktalar olarak eklenir.
- **İsabet** koçun yorumladığı maçlarda, son yorum bitince bir kez yazılır; oyuncu beklemeden kalkarsa o ana kadarki değer kalır.
- **Dereceler** (`Rank.swift`) 300 puanlık basamaklardır, her birinde bir müdavim oturur.
- **Çizim** Mac'te `GrowthCard.swift`, web'de `stats.js`. Web'in verisi büyük olabildiğinden görüntüde (`ct_snapshot`) değil, ekran açıkken `progress` komutuyla istenir; `stats.version` değişmedikçe yeniden sorulmaz.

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

- **İz.** Her hamle, cevap, geri alma ve yeni oyun `trail`e rastgele bir kimlik ekler (son 120). Kimliğin ilk harfi türüdür (`EditKind`); yeni maç (`n`) ve yardım (`h`: ipucu, geri alma) işaretlerinden maçtaki yardım sayısı da bulunur. Bir maçın son kimliği ötekinin izindeyse öteki ondan türemiştir ve ileri sarılır. İz maçtan maça sürer. Kısaltılmış izlerde kayıttaki `syncBase` (son ortak kimlik) devreye girer.
- **Ayrışma.** Ortak noktadan sonra bir tarafta yalnız bilgisayar cevabı varsa (`r…`) o taraf sessizce bırakılır; hiç oynanmamış ya da bitmiş farklı oyun, sürene yer verir. Gerisi `SyncConflict`tir ve kullanıcı seçer. Seçilene dek ortak maça yazılmaz, defter yine paylaşılır. Seçim iki izi de kapsar, diğer Mac'ler ileri sarar.
- **Cevabı kim hesaplar.** Son değişikliği yapan cihaz (`writer`). Diğerleri düşünme gösterir; 12 saniyede cevap gelmezse devralır.
- **Defter.** Her cihaz yalnız kendi bölümünü yazar; yüksek `version` ötekini kapsar, bu yüzden eski maçları toplamlara katlamak güvenlidir. Aynı maç iki yerde bittiyse bir kez sayılır. Kurulu konumdan başlayan maç yazılmaz, birden çok yardım alınan maç puan kazandırmaz, açıkça kaybedilen maçı bırakmak yenilgidir. Senkron öncesi puanlar toplanmaz, maç sayısıyla tartılır; sonraki maçların puan değişimi toplanır. Kayıt başka Mac'e kopyalanmış ya da yedekten dönmüşse cihaz yeni kimlik alır.
- **Geçmiş.** `SyncLedger.history` maç maç geçmişi tutar (`GameHistory.swift`): tarih, rakip, sonuç, puan değişimi, renk, hamle, bitiş, isabet. Yalnız gösterilir; puan ve toplamlar `DeviceLog`dan gelir. Bu yüzden bölümü tanımayan 1.3.2 onu düşürse de defter bozulmaz, yeni sürüm birleştirirken geri koyar. Katlanan ya da başka cihazın bölümüyle değişecek maçlar önce geçmişe geçer (`archive`); geri alınan bitiş "boş" kayıtla işaretlenir ki eski hali geri gelmesin. Cihazda en çok 1000 maç durur.
- **Boyut.** Yük en yeni 200 geçmiş maçı taşır. 60 KB'yi aşarsa önce geçmişin eskileri (en az 40 kalır), sonra en eski koç yorumlarının ayrıntılı metni, sonra kısa metni düşer. Kısaltma aynı bilgiden hep aynı sonucu vermelidir; yoksa cihazlar birbirinin yazdığını sonsuza dek düzeltir.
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

## Web sürümü
Oyunun kuralları, akışı, kaydı, senkronu ve masaları yeniden yazılmadı: `ChessCore` ve `ChessPlay` WebAssembly'ye derlenir, `web/site` yalnız çizer.

- **Sınır.** Arayüz `ct_command` ile niyet gönderir (`{"name": "drop", …}`), `ct_snapshot` ile çizeceği halin tamamını JSON olarak alır. Sudoku da aynı yoldan geçer: `sudoku…` komutları ve görüntünün `sudoku` alanı (`SudokuView.swift`); sayfada `sudoku.js` çizer. Motor da sayfadan kayıt okuyup yazmayı, zamanlayıcıyı, soketi ve işçiyi ister (`web/engine/Sources/CHost`). Karşılıkları `engine.js` ve `game.js` içindedir.
- **İşçiler.** Aynı modülün iki kopyası daha işçilerde çalışır: biri rakip, biri çözümleme için. Arama sürerken arayüz takılmaz.
- **Görünüm.** Renkler, taş çizimleri, dokular ve sesler Swift kaynağından gelir. Değişmeyenler derlemede `catalog.js`e yazılır, dokular ilk kullanımda üretilip önbelleğe alınır. Mac'te bir tema değişince web de değişir; yerleşim ise `style.css` ve `app.js`te ayrıca tutulur.
- **Şifre.** `relay.js`, `SyncCrypto`nun WebCrypto karşılığıdır. İkisinin uyuştuğunu aynı sabit örnek iki yanda da sınar: `web/test` ve `SyncSelfTest`.
- **Kayıt.** Mac'teki dosyaların (`sudoku.json` dahil) yerini `chesstab/` önekli `localStorage` anahtarları tutar. Web Locks ile oyun tek sekmede açık kalır.
- **Geçmiş.** Her ekran ve menü tarayıcı geçmişine yazılır; telefonun geri hareketi uygulamadan çıkmaz.
- **İnternetsiz.** `sw.js` sitenin tamamını sürümlü bir önbelleğe alır. `build.mjs` sürümü dosyaların özetinden üretir; yeni sürüm arkada iner ve açılışta ya da sayfa gizliyken devreye girer, süren oyunu bölmez.
- **Güvenlik.** `_headers` içerik güvenliği kuralını koyar: uygulama yalnız kendisine ve röleye bağlanır. Spacefast yayımda bu kurala kendi adreslerini, sayfaya da `/__spacefast/sdk.js` betiğini ekler; ziyaret istatistiği ve Space Bar kapalıdır. Davet kodu adreste `#`den sonra durur, sunucuya gitmez.

## Güncelleme
Tek sürüm kaynağı kökteki `VERSION` dosyasıdır.
- `ChessPlay/UpdateCore.swift`: sürüm karşılaştırma, GitHub yanıtını ve imzayı çözme, yeniden başlatma betiği (her platformda test edilir)
- `ChessPlay/UpdateKey.swift`: gömülü yayıncı anahtarı (açık yarısı)
- `ChessTab/Update/Updater.swift`: denetle, indir, doğrula, yerine koy, yeniden başlat
- `ChessTab/Update/UpdateViews.swift`: panel şeridi ve ayar satırı

**Yayın.** `v*` etiketi `release.yml` akışını çalıştırır. Akış notları (`surum-notlari/`) denetler, testleri koşar, uygulamayı paketler, arşivden çıkan kopyayı açıp dener (`scripts/check-app.sh`), dosyaları **taslak** sürüme yükler, özetleri karşılaştırır ve en son yayımlar. Böylece uygulama dosyası eksik bir sürüm görmez. Yayımlanmış sürümün dosyası değiştirilmez.

`ChessTab.dmg` elle kurulum, `ChessTab.zip` uygulama içi güncelleme içindir; DMG'nin içindeki kopya o arşivden çıkar.

**Güven zinciri.** Uygulama noter onaylı değildir, imzası yereldir (ad-hoc). Bu imza dosyanın bozulmadığını gösterir, kimden geldiğini göstermez.
1. Sürüm bilgisi ve dosyalar yalnız GitHub'dan, HTTPS ile alınır; adresler denetlenir.
2. Arşivin boyutu ve SHA-256 özeti GitHub'ın bildirdiğiyle aynı olmalıdır. Uymazsa "Yeniden dene" önce sürüm bilgisini tazeler.
3. `UpdateKey.publicKey` doluysa `ChessTab.zip.sig` zorunludur: arşivin baytları üzerinde Ed25519 imzası. Gizli anahtar yalnız `UPDATE_SIGNING_KEY` sırrında ve sahibinin yedeğindedir. Anahtar boşken (varsayılan) bu adım yoktur ve güven GitHub hesabına dayanır.
4. Paketin kimliği, sürümü ve kod imzası denetlenir, sonra yerine konur.

**Geri dönüş.** Eski uygulama aynı klasörde `.ChessTab-onceki.app` olarak bekler. Yeni sürüm beş saniye çalışınca (ya da düzgün kapatılınca) numarasını `updateConfirmedVersion` ayarına yazar ve yeniden başlatma betiği yedeği siler. Yeni sürüm iki denemede de çalışır halde görülmezse betik yedeği geri koyar; eski sürüm bunu bir kez söyler ve aynı sürümü kendiliğinden yeniden önermez. Uygulama çalışıyor ama onay gelmediyse hiçbir şey geri alınmaz.

**Derleme akışı.** `build.yml` testleri ve paketlemeyi Intel makinede yapar. Orada Metal olmadığından macOS uygulamayı ilk çizimde kapatır; `check-app.sh` yalnız bu nedeni hoş görür. Uygulamanın açık kaldığı ve arayüz görüntüleri Apple silicon makinede denenir, bu yüzden etiketi o iş geçtikten sonra gönderin. O makine bulunamayıp iş hiç başlamazsa `yeniden-dene.yml` koşuyu bir kez yeniden başlatır.
