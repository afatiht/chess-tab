<p align="center">
  <img src="Resources/simge.png" width="160" alt="ChessTab simgesi: ahşap tahtanın üzerinde fildişi bir at">
</p>

<h1 align="center">ChessTab</h1>

<p align="center">macOS menü çubuğunda yaşayan küçük bir satranç kıraathanesi.</p>

Simgeye tıklayın, tahta açılsın; hamlenizi yapıp işinize dönün. Oyun bıraktığınız yerde sizi bekler. Karşınızda bilgisayar vardır ama her biri kendi gücü, tarzı ve diliyle oynayan kıraathane müdavimleri kılığında. Rakip düşünürken çay bardağı dolar.

## Özellikler

- **Menü çubuğunda**: Dock'ta yer kaplamaz. Paneli sabitleyip diğer pencerelerin üstünde tutabilirsiniz.
- **Kaldığınız yerden devam**: Son diziliş ve bütün hamle geçmişi her hamlede kaydedilir.
- **Beyaz, siyah ya da rastgele**: Rengi yeni oyunda siz seçersiniz.
- **Farklı güçte rakipler**: Taşları yeni öğrenen çıraktan kıraathanenin ustalarına kadar.
- **Koç**: Hamlelerinizi değerlendirir, hataları kısaca açıklar, isterseniz ipucu verir.
- **Zaman makinesi**: Oyunda geriye gidip eski konumlara bakar, sonra canlı oyuna dönersiniz.
- **Bulmacalar ve istatistikler**: Kısa taktik soruları, galibiyet serisi ve tahmini puan.
- **Beş tema, iki taş takımı**: Ceviz, İznik, Gece Kahvesi, Mermer ve Ebru; Klasik ve Selçuklu taşlar.
- **PGN ve FEN**: Oyunu kopyalayın, panodaki bir konumu yükleyin.
- **Uygulama içinden güncelleme**: Yeni sürümler GitHub Releases üzerinden indirilir.

macOS 14 (Sonoma) veya üstü gerekir. Apple silicon ve Intel Mac'lerde çalışır.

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

## Oynanış ve kısayollar

Taşı sürükleyin ya da önce taşa, sonra gideceği kareye tıklayın. Rakip düşünürken yapılan hamle ön hamle olarak bekler. Sağ düğmeyle sürükleyerek tahtaya ok çizebilirsiniz.

| Tuş | İşlev |
|---|---|
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>S</kbd> | Paneli her yerden aç veya kapat (ayarlardan kapatılabilir) |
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

## Verileriniz

Oyun ve istatistikler yalnızca Mac'inizde, `~/Library/Application Support/ChessTab` klasöründe durur. Uygulama internete yalnızca GitHub'da yeni sürüm olup olmadığına bakmak ve güncellemeyi indirmek için bağlanır; oyun verisi göndermez.

Uygulamayı kaldırmak için ChessTab'dan çıkıp `ChessTab.app` dosyasını silin. Kayıtlı oyunu da silmek isterseniz yukarıdaki klasörü kaldırın.

## Geliştirme

```sh
swift test                         # kurallar, motor ve oyun akışı testleri
swift run ChessTab                 # paketlemeden çalıştırır (yalnızca macOS)
./scripts/build-app.sh             # dist/ içine evrensel uygulama ve ChessTab.zip
./scripts/make-dmg.sh              # dist/ içindeki uygulamadan ChessTab.dmg
./scripts/build-app.sh --native    # yalnızca bu Mac'in mimarisi, daha hızlı
```

Arayüzü PNG görüntülerine dökmek için uygulamayı `--snapshot <klasör>` ile çalıştırın. Çekirdek ve oyun mantığı Linux'ta da derlenip test edilebilir; arayüz yalnızca macOS'ta derlenir. Dış bağımlılık yoktur.

Yeni sürüm yayımlamak için `VERSION` dosyasını güncelleyin ve aynı numarayla bir etiket gönderin (örneğin `v1.1.0`); gerisini GitHub Actions yapar.

Modüller, kayıt biçimi ve tasarım kararları: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
