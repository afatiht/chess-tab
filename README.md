<p align="center">
  <img src="Resources/simge.png" width="160" alt="ChessTab simgesi: ceviz ve akçaağaçtan dört karelik tahtada, bastığı karenin karşı rengini alan at">
</p>

<h1 align="center">ChessTab</h1>

<p align="center">macOS menü çubuğunda yaşayan küçük bir satranç kıraathanesi.</p>

Simgeye tıklayın, tahta açılsın; hamlenizi yapıp işinize dönün. Oyun bıraktığınız yerde sizi bekler. Karşınızda bilgisayar vardır ama her biri kendi gücü, tarzı ve diliyle oynayan kıraathane müdavimleri kılığında. Rakip düşünürken çay bardağı dolar.

## Özellikler

- **Menü çubuğunda**: Dock'ta yer kaplamaz. Paneli sabitleyip diğer pencerelerin üstünde tutabilirsiniz.
- **Kaldığınız yerden devam**: Son diziliş ve bütün hamle geçmişi her hamlede kaydedilir.
- **Gerçek rakipler**: Davet koduyla arkadaşınızla ya da o an rakip arayan biriyle canlı oynarsınız. Kıraathane size rastgele bir takma ad verir.
- **Bilgisayarlar arası canlı senkron**: İsterseniz aynı oyun ve defter bütün Mac'lerinizde birlikte ilerler.
- **Beyaz, siyah ya da rastgele**: Rengi yeni oyunda siz seçersiniz.
- **Farklı güçte rakipler**: Taşları yeni öğrenen çıraktan kıraathanenin ustalarına kadar.
- **Koç**: Hamlelerinizi değerlendirir, hataları kısaca açıklar, isterseniz ipucu verir. Ayarlardaki "Detaylı açıklama" açılırsa hamleleri notasyonla değil sözcüklerle anlatır: "d6" yerine "d5’teki piyonu d6’ya sürmek (d6)".
- **Zaman makinesi**: Oyunda geriye gidip eski konumlara bakar, sonra canlı oyuna dönersiniz.
- **Derece ve gelişim**: Çırak'tan Efsane'ye sekiz derece. Defterde puanınızın ve hamlelerinizin isabetinin seyrini, geçmiş oyunlarınızı ve her müdavime karşı sonuçlarınızı görürsünüz. Birden çok ipucu ya da geri alma kullanılan oyun puan kazandırmaz; panodan yüklenen konumla başlayan oyun deftere geçmez.
- **Bulmacalar**: Kısa taktik soruları ve her gün yenilenen günün bulmacası.
- **Sudoku**: Satranca ara vermek için dört düzeyde bulmaca ve herkese aynı gelen günün sudokusu. Not kipi, gerekçesini söyleyen ipuçları ve düzey düzey çözüm süreleri vardır.
- **Beş tema, iki taş takımı**: Ceviz, İznik, Gece Kahvesi, Mermer ve Ebru; Klasik ve Selçuklu taşlar.
- **PGN ve FEN**: Oyunu kopyalayın, panodaki bir konumu yükleyin.
- **Uygulama içinden güncelleme**: Yeni sürümler GitHub Releases üzerinden indirilir.

macOS 14 (Sonoma) veya üstü gerekir. Apple silicon ve Intel Mac'lerde çalışır. iPhone, iPad ve Android için [web sürümü](#web-sürümü) vardır.

## Kurulum

### Hazır sürüm

1. [Sürümler sayfasından](https://github.com/afatiht/chess-tab/releases/latest) `ChessTab.dmg` dosyasını indirip açın.
2. Açılan pencerede ChessTab'ı **Uygulamalar** klasörüne sürükleyin. Uygulama içinden güncelleme için bu adım gereklidir.
3. Uygulamayı açın ve aşağıdaki ilk açılış adımını uygulayın.

### İlk açılışta güvenlik uyarısı

ChessTab ücretli bir Apple geliştirici hesabıyla imzalanmadı ve Apple'ın noter onayından geçmedi. Bu yüzden internetten indirilen kopyayı macOS ilk açılışta engeller. Kaynağa güveniyorsanız:

1. Uygulamayı bir kez açmayı deneyin ve uyarıyı kapatın.
2. **Sistem Ayarları > Gizlilik ve Güvenlik** bölümünü açıp aşağı kaydırın.
3. ChessTab satırındaki **Yine de Aç** düğmesine basın ve onaylayın.

Bunu istemiyorsanız uygulamayı kaynaktan derleyin; kendi Mac'inizde derlenen kopya bu uyarıyı göstermez.

### Kaynaktan

Apple'ın geliştirici araçları yeterlidir (`xcode-select --install`); Swift 5.9 veya üstü gerekir.

```sh
git clone https://github.com/afatiht/chess-tab.git
cd chess-tab
./scripts/build-app.sh --install
```

Betik uygulamayı derler, Uygulamalar klasörüne kurar ve açar. ChessTab zaten kuruluysa kapatıp yalnızca onu yeniler; kayıtlı oyununuza dokunmaz.

### Geliştirme derlemesi

Henüz yayımlanmamış bir değişikliği denemek için deponun **Actions** sekmesinde başarılı bir **macOS derleme** çalışmasını açın ve sayfanın altındaki `ChessTab-uygulama` paketini indirin (GitHub'a giriş yapmış olmanız gerekir). İnen arşivin içinden `ChessTab.zip` çıkar; onu da açıp yukarıdaki adımları izleyin.

## Web sürümü

**[chesstab.space.fast](https://chesstab.space.fast/)** aynı kıraathaneyi telefona ve tablete taşır: müdavimler, koç, zaman makinesi, bulmacalar, Sudoku, defter, temalar, gerçek rakipler ve Mac ile canlı senkron. Hesap açmak gerekmez.

- **Uygulama gibi kullanın.** iPhone ve iPad'de Safari'de açın, **Paylaş > Ana Ekrana Ekle** deyin; Android'de tarayıcı menüsünden **Yükle** seçeneğini kullanın. Tam ekran açılır.
- **İnternetsiz oynayın.** Bir kez açıldıktan sonra bilgisayara karşı oyun, koç, bulmacalar ve Sudoku bağlantı istemez. Gerçek rakip ve senkron, bağlantı gelince sürer.
- **Tek elle ya da yatay.** Dikeyde düğmeler başparmağın altındadır; telefonu çevirince tahta bir yana, geri kalanı öteki yana geçer.
- **Mac'le eşleyin.** Mac'teki senkron anahtarını web sürümünde **Ayarlar** ekranına girin; oyun ve defter ikisinde birlikte ilerler.

Oyununuz ve anahtarlarınız tarayıcının kendi deposunda durur; site verilerini silerseniz onlar da silinir. Safari, ana ekrana eklenmemiş sitelerin verilerini uzun süre uğranmayınca kendiliğinden silebilir. Oyun aynı anda tek sekmede açık kalır.

## Oynanış ve kısayollar

Taşı sürükleyin ya da önce taşa, sonra gideceği kareye tıklayın. Rakip düşünürken yapılan hamle ön hamle olarak bekler. Sağ düğmeyle sürükleyerek tahtaya ok çizebilirsiniz.

| Tuş | İşlev |
|---|---|
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>S</kbd> | Paneli her yerden aç veya kapat (ayarlardan değiştirilebilir ya da kapatılabilir) |
| <kbd>⌘</kbd> <kbd>N</kbd> | Yeni oyun |
| <kbd>⌘</kbd> <kbd>P</kbd> | Paneli sabitle veya bırak |
| <kbd>⌘</kbd> <kbd>Z</kbd> | Hamleyi geri al |
| <kbd>⌘</kbd> <kbd>I</kbd> | İpucu |
| <kbd>⌘</kbd> <kbd>F</kbd> | Tahtayı çevir |
| <kbd>←</kbd> <kbd>→</kbd> veya <kbd>⌘</kbd> <kbd>[</kbd> <kbd>]</kbd> | Önceki ve sonraki hamle |
| <kbd>⌘</kbd> <kbd>L</kbd> | Canlı konuma dön |
| <kbd>↑</kbd> <kbd>↓</kbd> | Tahtada klavye imlecini aç; ardından ok tuşlarıyla gezdir |
| <kbd>Boşluk</kbd> veya <kbd>Return</kbd> | İmleçteki taşı seç, kareye oyna |
| <kbd>Esc</kbd> | Seçimi, imleci ve çizimleri temizle |
| <kbd>⌘</kbd> <kbd>,</kbd> | Ayarlar |
| <kbd>⌘</kbd> <kbd>W</kbd> | Paneli kapat |
| <kbd>⌘</kbd> <kbd>Q</kbd> | Uygulamadan çık |

## Sudoku

Masanın başlığındaki ızgara simgesi Sudoku'ya, oradaki tahta simgesi satranca geçirir; menü çubuğu simgesinin sağ tık menüsünde ve Müdavimler ekranında da **Sudoku** vardır. Satranç oyununuz yerinde bekler, ChessTab en son hangi oyundaysanız onunla açılır.

- **Dört düzey.** Kolay, Orta, Zor ve Usta. Her bulmacanın tek çözümü vardır ve tahmin gerektirmez; düzey, çözmek için gereken en ince tekniğe göre belirlenir.
- **Günün sudokusu.** Her gün herkese aynı bulmaca gelir: hafta başında kolay, pazar günü usta işi. Üst üste çözdüğünüz günler seri olarak sayılır.
- **Not kipi.** Açıkken rakamlar kutuya küçük aday olarak düşer. Bir rakamı yerleştirdiğinizde aynı satır, sütun ve kutudaki notlardan silinir.
- **İpucu.** İlk basışta sıradaki adımı gerekçesiyle gösterir, ikincide yerleştirir. Tabloda yanlış bir rakam varsa önce onu söyler.
- **Hataları göster.** Açıkken yanlış rakam yazıldığı anda işaretlenir ve sayılır. Ayarlardan kapatırsanız yalnızca aynı satır, sütun ya da kutuda çakışan rakamlar işaretlenir.
- **Süre.** Saat yalnızca bulmaca ekrandayken işler; iki dakika dokunmazsanız durur. Her düzeyde çözüm sayınız, en iyi ve ortalama süreniz tutulur.

| Tuş | İşlev |
|---|---|
| <kbd>←</kbd> <kbd>→</kbd> <kbd>↑</kbd> <kbd>↓</kbd> | Seçili kutuyu gezdir |
| <kbd>1</kbd> … <kbd>9</kbd> | Rakamı yaz; not kipinde aday olarak ekle ya da kaldır |
| <kbd>⌫</kbd>, <kbd>0</kbd> veya <kbd>Boşluk</kbd> | Kutuyu sil |
| <kbd>N</kbd> | Not kipini aç veya kapat |
| <kbd>⌘</kbd> <kbd>Z</kbd> | Geri al |
| <kbd>⌘</kbd> <kbd>I</kbd> | İpucu |
| <kbd>⌘</kbd> <kbd>N</kbd> | Yeni bulmaca |

Sudoku bulmacanız ve süreleriniz cihazda kalır; senkrona katılmaz.

## Gerçek rakiple oynamak

**Yeni oyun > Gerçek rakiple oyna** (ya da menüden **Gerçek rakip…**) ekranında:

- **Takma ad.** İlk açılışta rastgele bir ad gelir ("Uykusuz Vezir" gibi). **Başka ad ver** ile yenisini isteyin ya da kendiniz yazın.
- **Arkadaşınızla.** **Arkadaş çağır** bir davet kodu oluşturur; daveti kopyalayıp gönderin. Arkadaşınız **Kodum var** deyip yapıştırınca masa kurulur. Her arkadaşlığın kodu ayrıdır ve ilk giren kişi oturur. Masa kalıcıdır: kapatıp açsanız da oyun, rövanşlar ve skor sürer.
- **Tanımadığınız biriyle.** **Rakip bul**, o an arayan başka biriyle eşleştirir. Bekleyen kimse yoksa arama beş dakika sonra durur. Eşleştiğiniz kişi 20 saniyede masaya gelmezse masadan kalkılır ve arama sürer.

Rakibiniz çevrimdışıyken de oynayabilirsiniz; hamleniz, ikiniz de ChessTab'ı açtığınızda ulaşır. Hamle gelince ses çalar ve haberi menü çubuğunda görünür. Masada serbest yazı yoktur, yalnızca hazır sözler vardır.

**Bilinmesi gerekenler**

- Arkadaş oyunları davet kodundan türetilen anahtarla uçtan uca şifrelenir; röle hamleleri ve adları göremez. **Rakip bul** ile kurulan masaların anahtarını ise röle üretir (saklamaz), dolayısıyla bu oyunlar sunucudan gizli sayılmaz.
- Tanımadığınız rakiplere, elle yazdığınız ad yerine uygulamanın ürettiği bir ad gösterilir.
- Süre (satranç saati) yoktur, gerçek rakiplerle oyunlar puanınızı değiştirmez ve rakibin bilgisayar yardımı alması engellenemez.
- Masalar Mac'e özeldir; senkron açık olsa da diğer Mac'inize taşınmaz. Kodlar yalnızca sizin okuyabildiğiniz `friends.json` dosyasında durur.
- Röle oyunun yalnızca son halini tutar; barındırma sağlayıcısının yedeklerinde eski haller 30 güne kadar kalabilir. 180 gün değişmeyen masa silinir; oyun iki Mac'te kayıtlı olduğundan sonraki bağlantıda yeniden kurulur.

## Bilgisayarlar arası senkron

Kapalı gelir. Açmak için:

1. Bir Mac'te **Ayarlar > Bilgisayarlar arası senkron > Anahtar oluştur** düğmesine basın ve anahtarı kopyalayın.
2. Diğer Mac'te **Anahtarım var** deyip aynı anahtarı girin.

Hesap açılmaz, ücret ödenmez. İki Mac de açıkken hamle, geri alma ve yeni oyun diğerinde hemen görünür; rakibin cevabını yalnızca hamleyi yaptığınız Mac hesaplar. İnternet yokken oynamaya devam edebilirsiniz, bağlantı gelince eşitlenir. İki Mac'te ayrı ayrı oynadıysanız hangi oyunun süreceği size sorulur; hiçbiri sessizce silinmez. Biten oyunlar ve çözülen bulmacalar tek defterde birleşir. Yarım kalan bulmaca, tema ve ses gibi ayarlar taşınmaz.

**Anahtar gizlidir.** Onu bilen herkes oyununuzu görür ve sizin yerinize oynayabilir. Kaybederseniz açık olan Mac'inizin ayarlarından yeniden kopyalayın. Anahtar, yalnızca sizin okuyabildiğiniz `~/Library/Application Support/ChessTab/sync-key` dosyasında durur; senkronu kapatınca silinir.

### Ne gönderilir

- Senkron açıkken uygulama `chesstab-sync.afatiht.workers.dev` adresindeki röleye şifreli bir bağlantı (WebSocket) kurar ve açık tutar. Senkron kapalıyken ve gerçek rakiplerle masanız yokken bu adrese hiç bağlanmaz.
- Oyun ve defter Mac'inizden çıkmadan AES-256-GCM ile şifrelenir. Şifreleme anahtarı röleye gönderilmez; röle içeriği okuyamaz.
- Röle şunları görür: anahtardan türetilen rastgele görünümlü oda kimliği, IP adresiniz, bağlantı zamanları, verinin boyutu ve o an kaç Mac'in bağlı olduğu. Ayrıca her açılışta değişen rastgele bir bağlantı numarası gönderilir; eski bağlantınız başka bir Mac ya da rakibiniz sanılmasın diye kullanılır.
- Rölede yalnızca son şifreli kopya tutulur; 180 gün boyunca değişmezse silinir. Barındırma sağlayıcısı (Cloudflare) eski şifreli kopyaları yedek olarak 30 güne kadar saklayabilir. Senkronu kapatmak bu kopyaları hemen silmez.
- Şifreli verinin içinde adınız ya da bilgisayarınızın adı yoktur; Mac'leri ayırt etmek için yalnızca rastgele bir cihaz numarası bulunur.

Rölenin kaynağı: [sync-server/worker.js](sync-server/worker.js)

## Verileriniz

Oyun ve istatistikler Mac'inizde, `~/Library/Application Support/ChessTab` klasöründe durur. Uygulama internete üç nedenle bağlanır: GitHub'da yeni sürüm olup olmadığına bakıp güncellemeyi indirmek ve, yalnızca siz kullanırsanız, yukarıda anlatılan gerçek rakipler ve senkron.

Uygulamayı kaldırmak için ChessTab'dan çıkıp `ChessTab.app` dosyasını silin. Kayıtlı oyunu da silmek isterseniz yukarıdaki klasörü kaldırın.

## Geliştirme

```sh
swift test                         # kurallar, motor, sudoku ve oyun akışı testleri
swift run ChessTab                 # paketlemeden çalıştırır (yalnızca macOS); kayıtları ayrı durur
./scripts/build-app.sh             # dist/ içine evrensel uygulama ve ChessTab.zip
./scripts/make-dmg.sh              # dist/ içindeki uygulamadan ChessTab.dmg
./scripts/build-app.sh --native    # yalnızca bu Mac'in mimarisi, daha hızlı
```

`swift run` ile çalışan kopya kurulu uygulamanın oyununa dokunmaz; kayıtlarını `~/Library/Application Support/ChessTab-gelistirme` klasöründe tutar.

Arayüzü PNG görüntülerine dökmek için uygulamayı `--snapshot <klasör>`, senkronu rastgele bir anahtarla gerçek röle üzerinden denemek için `--sync-selftest`, iki oyuncuyu gerçek röle üzerinden aynı masaya oturtmak için `--duel-selftest`, temaların yazı karşıtlığını denetlemek için `--contrast-check` ile çalıştırın. Çekirdek ve oyun mantığı Linux'ta da derlenip test edilebilir; arayüz yalnızca macOS'ta derlenir. Dış bağımlılık yoktur.

Web sürümü aynı Swift çekirdeğini WebAssembly olarak çalıştırır. Derlemek için Swift 6.4.4, onun wasm SDK'sı ve Node 22 gerekir:

```sh
cd web && npm ci
npm run build                      # web/dist içine yayımlanacak siteyi koyar
npm test                           # derlenmiş siteyi sınar
```

Yayımlamak için `web/dist` klasörünün tamamı Spacefast'teki `chesstab` Space'ine yüklenir; açık olan sayfalar yeni sürüme kendiliğinden geçer.

Rölenin testleri yerelde çalışır, canlı röleye bağlanmaz (Node 22 gerekir): `cd sync-server && npm ci && npm test`.

### Yeni sürüm yayımlamak

1. `VERSION` dosyasını güncelleyin.
2. `surum-notlari/<sürüm>.md` dosyasını yazın. İlk satır uygulamadaki güncelleme şeridinde görünür: en çok 80 karakterlik düz bir cümle olsun. Kurulum bölümü kendiliğinden eklenir. `./scripts/release-notes.sh <sürüm>` sonucu gösterir.
3. Değişiklikleri gönderin, derleme yeşilse aynı numarayla bir etiket gönderin (örneğin `v1.5.0`).

Gerisini GitHub Actions yapar: sınar, paketler, arşivdeki uygulamayı açıp dener, dosyaları taslak sürüme yükler ve hepsi doğrulanınca yayımlar. Sürümü siteden açmanız gerekmez; açtıysanız dosyaları hazır olana kadar taslağa alınır, elle yazdığınız notlar korunur. Not dosyası eksikse yayın durur. Yayımlanmış sürümün dosyaları değiştirilmez; düzeltme için yeni numara verin.

### Güncellemeleri imzalamak

Uygulama indirdiği arşivi GitHub'ın bildirdiği SHA-256 özetiyle karşılaştırır. Bu, GitHub hesabını ele geçiren birine karşı korumaz. Depo sahibi isterse güncellemeleri ayrı bir anahtarla da imzalayabilir. Kendi Mac'inizde bir kez:

```sh
./scripts/make-update-key.sh
```

Betik bir Ed25519 anahtarı üretir, gizli yarısını deponun `UPDATE_SIGNING_KEY` sırrına kaydeder (`gh` yoksa elle nasıl ekleneceğini yazar) ve kaynağa yalnızca açık yarısını koyar. Bu değişikliği içeren sürümden sonra uygulama, imzası tutmayan hiçbir güncellemeyi kurmaz. Gizli anahtarı çevrimdışı yedekleyin: kaybolursa kurulu uygulamalar bir daha kendiliğinden güncellenemez.

Modüller, kayıt biçimi ve tasarım kararları: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
