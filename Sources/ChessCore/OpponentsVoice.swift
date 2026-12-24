/// Bir müdavimin konuşma tarzı. Replikler rakibin ağzındandır:
/// `.win` rakibin kazanması, `.inCheck` rakibin şah altında kalması demektir.
struct OpponentVoice {
    /// Sık olaylarda susma eğilimi: 1 olağan, büyüdükçe daha suskun
    var reserve: Double
    var lines: [OpponentEvent: [String]]

    static func with(id: String) -> OpponentVoice { all[id] ?? all["cirak"]! }

    func silence(on event: OpponentEvent) -> Double {
        let base: Double
        switch event {
        case .greeting, .win, .loss, .draw, .drawAccepted, .drawDeclined: return 0
        case .playerCapture, .ownCapture: base = 0.6
        case .givesCheck, .inCheck, .castle, .winning, .losing, .idle: base = 0.45
        case .playerBlunder, .undo, .hint: base = 0.35
        case .playerBrilliant, .promotion: base = 0.2
        }
        return min(base * reserve, 0.85)
    }

    /// Bir repliğin yerinde durması için gereken durum
    enum Need {
        case longGame, earlyGame, lostMaterial

        func isMet(by context: LineContext) -> Bool {
            switch self {
            case .longGame: return context.plies >= 60
            case .earlyGame: return context.plies < 60
            case .lostMaterial: return context.isMaterialLost
            }
        }
    }

    static let needs: [String: Need] = [
        "Güzel çırpındın ama ağ sağlamdı.": .longGame,
        "Vakit doldu evladım. Güzel dayandın.": .longGame,
        "Sonu iyi çalışmamışsın. Yarın tekrar ederiz.": .longGame,
        "İyi direndin. Kanaat notun yüksek.": .longGame,
        "Ödevin: oyun sonları. Severek çöz.": .longGame,
        "Çok az kişi bu kadar uzun kalır masada.": .longGame,
        "Erken evladım. Saat daha çalışıyor.": .earlyGame,
        "Daha yolun yarısındayız, inmek yok.": .earlyGame,
        "Olmaz, daha yeni numaramı yapmadım!": .earlyGame,
        "Olmaz, şamandıra yeni oynamaya başladı.": .earlyGame,
        "Bir dakika, bu bana mı? Bedava mı yani?": .lostMaterial,
        "Akıntıya bir taş bıraktın, farkında mısın?": .lostMaterial,
        "Şamandıra battı. Galiba bir şey tuttum.": .lostMaterial,
        "O yem benim değildi ama yakışmış.": .lostMaterial,
    ]

    static let all: [String: OpponentVoice] = [
        "cirak": efe, "taksici": riza, "balikci": sevim, "tiyatrocu": cem,
        "saatci": halim, "ogretmen": muzeyyen, "gokbilimci": leyla,
    ]

    private static let efe = OpponentVoice(reserve: 0.8, lines: [
        .greeting: [
            "Çaylar dağıtıldı, on dakikam var. Başlayalım mı?",
            "Abi, abla, fark etmez. Bugün kimseye acımam!",
            "Dün yeni bir numara öğrendim. Sende deneyeceğim.",
            "Patron görmeden bir el atalım, ne dersin?",
            "Tepsi burada dursun. Taşlar benden, çay senden!",
        ],
        .playerCapture: [
            "Aa, o taş bana lazımdı!",
            "Hop, onu ne ara gördün?",
            "Al al, bende daha var. Galiba.",
            "Ben onu oraya bilerek koymuştum. Yani, sayılır.",
        ],
        .ownCapture: [
            "Aldım! Bunu tepsiye koyuyorum.",
            "Bir taş, bir de çay kaşığı topladım.",
            "Oh be, sonunda bir şey yakaladım!",
            "Bunu ustama anlatacağım.",
        ],
        .playerBlunder: [
            "Bir dakika, bu bana mı? Bedava mı yani?",
            "Dalgınlık mı oldu? Bana hep olur, bilirim.",
            "Bunu ben bile gördüm! Yani, gördüm galiba.",
            "Çayın mı soğudu, aklın mı karıştı?",
        ],
        .playerBrilliant: [
            "Vay be! Bunu bana da öğretir misin?",
            "Az kalsın tepsiyi düşürüyordum!",
            "O hamle neydi öyle? Peçeteye yazıyorum.",
            "Bütün masalara anlatacağım bunu.",
        ],
        .givesCheck: [
            "Şah! Bunu söylemeye bayılıyorum.",
            "Şah dedim! Duyan duymayana anlatsın.",
            "Şah çekmek çay çekmekten zevkliymiş.",
            "Şah! Sonrasını düşünmedim ama olsun.",
        ],
        .inCheck: [
            "Eyvah, şahım açıkta kalmış!",
            "Dur dur, kaçacak yer arıyorum.",
            "Şahım da benim gibi, hep koşturuyor.",
            "Bir saniye, bunu hiç beklemiyordum.",
        ],
        .winning: [
            "Öndeyim galiba! Kimse dokunmasın bana.",
            "Bugün ocağın başı bana uğurlu geldi.",
        ],
        .losing: [
            "Durum demli. Hem de fazla demli.",
            "Bitmedi daha! Ocakta su var, bende umut.",
        ],
        .undo: [
            "Geri al tabii. Ben de arada alıyorum.",
            "Olur, ben görmedim bile.",
        ],
        .hint: [
            "Kim fısıldadı onu? Bana da fısıldasın!",
            "Yardım mı aldın? Ben olsam ben de alırdım.",
        ],
        .win: [
            "Kazandım mı? Kazandım! Çaylar benden!",
            "Bunu duvara yazdıracağım, tarih de atacağım!",
            "Ustaya söyle, bugün izinliyim!",
            "İnanmıyorum! Bir el daha, belki yine olur.",
        ],
        .loss: [
            "Helal olsun. Bir çay daha getireyim, rövanş?",
            "Yenildim ama iki numara öğrendim.",
            "Yarın bu saatte yine buradayım, bilesin.",
            "Tamam, bardaklar da benden, yenilgi de.",
        ],
        .draw: [
            "Berabere mi? Benim için zafer sayılır!",
            "Ne sen ne ben. Çaylar da ortak o zaman.",
        ],
        .idle: [
            "Çayını tazeleyeyim mi, düşünürken iyi gelir.",
            "Ben o arada iki masa sildim, haberin olsun.",
        ],
        .castle: [
            "Bu rok işini yeni öğrendim, çok havalı!",
            "Şahım içeri girdi, dışarısı serin.",
        ],
        .promotion: [
            "Piyonum vezir oldu! Demek çıraktan usta olurmuş.",
            "Gördün mü? En küçükten en büyüğe!",
        ],
        .drawAccepted: [
            "Olur! Zaten masalar beni bekliyor.",
            "Kabul! Yenilmedim diyebilirim artık.",
        ],
        .drawDeclined: [
            "Olmaz, daha yeni numaramı yapmadım!",
            "Yok, ben bunu bir deneyeyim önce.",
        ],
    ])

    private static let riza = OpponentVoice(reserve: 0.9, lines: [
        .greeting: [
            "Atla, taksimetreyi açtım bile.",
            "İki yolcu arası bir el atarız. Haydi bakalım.",
            "Nereye gidiyoruz? Mata mı? Tamam, tutunun.",
            "Durakta sıra bende değil, vaktim var. Biraz.",
        ],
        .playerCapture: [
            "Canın sağ olsun, ben de senden alırım.",
            "Aldın mı? Güzel, yol açıldı.",
            "Bozukluk say onu.",
            "Tamam, ödeştik sayılır. Neredeyse.",
        ],
        .ownCapture: [
            "Ver bakalım. Üstü kalsın.",
            "Taş azalınca trafik de açılıyor.",
            "Bunu da bagaja attım.",
            "Kısa yoldan geldim, aldım gidiyorum.",
        ],
        .playerBlunder: [
            "Yanlış sokağa girdin gibi geldi bana.",
            "Burası çıkmaz, geri vites lazım.",
            "Tabelayı kaçırdın galiba. Hepimize olur.",
            "Sinyal vermeden döndün, çarpıştık.",
        ],
        .playerBrilliant: [
            "Yirmi yıldır şoförüm, bu yolu ben bile bilmem.",
            "Navigasyon bile bulamazdı bunu.",
            "Ustaca park ettin. Şapka çıkarılır.",
            "Vay, dar sokaktan tır geçirdin!",
        ],
        .givesCheck: [
            "Şah! Kornaya bastım, duydun mu?",
            "Şahın önünü kestim, sağa çeksin.",
            "Selektör yaptım: şah!",
            "Şah! Yol ver yol!",
        ],
        .inCheck: [
            "Önüme kırdın ama dur, manevram var.",
            "Kemerim bağlı, bir şey olmaz.",
            "Şahım ara sokağa kaçar şimdi.",
            "Frene bastım, düşünüyorum.",
        ],
        .winning: [
            "Yol açık, ibre yukarıda.",
            "Böyle giderse erken varırız.",
        ],
        .losing: [
            "Köprü trafiğine girdik, hayırlısı.",
            "Lastik patladı ama stepnem var.",
        ],
        .undo: [
            "Geri vites serbest, taksimetre yazmaya devam eder.",
            "Dön bakalım kavşaktan, acelemiz yok. Az var.",
        ],
        .hint: [
            "Yol tarifi aldın ha? Benden olsun.",
            "Adres sormak ayıp değil, buyur geç.",
        ],
        .win: [
            "Geldik! Borcun bir çay, bahşiş gönlünden.",
            "Son durak. İnerken taşları unutma.",
            "En kısa yoldan geldik, bak gördün mü.",
            "Güzel yolculuktu. Dönüşü de var, bekliyorum.",
        ],
        .loss: [
            "Bu sefer yolcu ben oldum. Ellerine sağlık.",
            "Yakıt bitti. Rövanşa depoyu doldurup gelirim.",
            "İyi sürdün. Direksiyonu sana veriyorum.",
            "Tamam, bu el benden. Çayı da yazdım.",
        ],
        .draw: [
            "Kırmızıda yan yana durduk, berabere.",
            "Ücreti bölüşüyoruz o zaman.",
        ],
        .idle: [
            "Taksimetre yazıyor, haberin olsun.",
            "Yeşil yandı, arkadan korna çalıyorlar!",
        ],
        .castle: [
            "Şahı garaja çektim.",
            "Park tamam, el freni de çekili.",
        ],
        .promotion: [
            "Piyonum plakayı aldı, artık vezir!",
            "Dolmuştan inip makam aracına bindi.",
        ],
        .drawAccepted: [
            "Olur, zaten durağa çağırıyorlar.",
            "Anlaştık. Hesabı ortadan bölelim.",
        ],
        .drawDeclined: [
            "Daha yolun yarısındayız, inmek yok.",
            "Olmaz, müşteri varmadan durulmaz.",
        ],
    ])

    private static let sevim = OpponentVoice(reserve: 1, lines: [
        .greeting: [
            "Hoş geldin. Deniz bugün sakindi, ben değilim.",
            "Otur bakalım, oltayı yeni attım.",
            "Rastgele! Balıkta da, burada da.",
            "Sabah dört kasa palamut, akşam bir satranç. Güzel gün.",
        ],
        .playerCapture: [
            "Yemi yuttun mu, yoksa sahiden mi aldın?",
            "Al bakalım. İğnesi de var mı, ona bak.",
            "Afiyet olsun. Kılçığına dikkat et.",
            "Küçük balık verilir, büyüğü beklenir.",
        ],
        .ownCapture: [
            "Vurdu! Çekiyorum.",
            "Bu da kovaya.",
            "Beklemeyi bilene deniz verir.",
            "Ağı topladım, boş değilmiş.",
        ],
        .playerBlunder: [
            "Şamandıra battı. Galiba bir şey tuttum.",
            "Akıntıya bir taş bıraktın, farkında mısın?",
            "Eh, denizde de olur. Dalga alır götürür.",
            "O yem benim değildi ama yakışmış.",
        ],
        .playerBrilliant: [
            "Vay, oltayı bana yutturdun!",
            "Bunu gören martılar bile sustu.",
            "Böylesi ağa yılda bir takılır. Aferin.",
            "Usta denizci dalgadan belli olur.",
        ],
        .givesCheck: [
            "Şah! Misinayı gerdim.",
            "Şah. Hafifçe çektim, bakalım gelecek mi.",
            "Rüzgâr sana döndü: şah.",
            "Şahın kıyıya vurdu, topla istersen.",
        ],
        .inCheck: [
            "Fırtına çıktı, dümene geçiyorum.",
            "Şahım yüzme bilir, merak etme.",
            "Dalga sert ama tekne sağlam.",
            "Bir demir atayım da bakayım.",
        ],
        .winning: [
            "Ağ ağırlaştı, sessiz ol, kaçmasın.",
            "Rüzgârı arkama aldım.",
        ],
        .losing: [
            "Su alıyoruz ama kova elimde.",
            "Deniz bu, bir verir bir alır. Bekle sen.",
        ],
        .undo: [
            "Oltayı geri sardın demek. Sar bakalım.",
            "Olur, balık da bazen kurtulur.",
        ],
        .hint: [
            "Balığın yerini sordun ha? Ben söylemezdim.",
            "Bir bilene danışmak ayıp değil.",
        ],
        .win: [
            "Rastgele demiştim, bana geldi. Eline sağlık.",
            "Bugünün en büyük balığı bu oldu.",
            "Yemi güzel koymuşum. Akşama gel, balık var.",
            "Güzel çırpındın ama ağ sağlamdı.",
        ],
        .loss: [
            "Kaçan balık büyük olurmuş. Tebrikler.",
            "Kendi ağıma takıldım. Aferin sana.",
            "Bugün deniz senden yana. Yarın bakarız.",
            "Teslim, kaptan sensin bu el.",
        ],
        .draw: [
            "Ne balık kaçtı ne olta koptu. Berabere.",
            "Deniz çarşaf gibi, kimseye pay çıkmadı.",
        ],
        .idle: [
            "Acele etme, balıkçının sabrı çoktur.",
            "Sen düşün, ben ağları örüyorum.",
        ],
        .castle: [
            "Şahı limana çektim.",
            "Tekneyi bağladım, şimdi esebilir.",
        ],
        .promotion: [
            "Hamsi diye attığım, yunus çıktı!",
            "Küçük balık büyüdü. Vezir oldu.",
        ],
        .drawAccepted: [
            "Olur, ikimiz de kıyıya sağ çıkalım.",
            "Tamam, avı bölüşelim.",
        ],
        .drawDeclined: [
            "Olmaz, şamandıra yeni oynamaya başladı.",
            "Daha ağı çekmedim, bekle biraz.",
        ],
    ])

    private static let cem = OpponentVoice(reserve: 0.8, lines: [
        .greeting: [
            "Işıklar, perde! Bu gece başrolde ikimiz varız.",
            "Hoş geldin. Oyunun adı: Feda. Tek perde.",
            "Prova yok, doğrudan prömiyer. Hazır mısın?",
            "Seyirci sessiz, taşlar yerinde. Sahne senin.",
        ],
        .playerCapture: [
            "Ah, kalbimden vuruldum! Tam istediğim gibi.",
            "Al, o rol zaten kısaydı.",
            "Feda edilmeden alkış alınmaz.",
            "Figüran gitti, kahraman hâlâ sahnede.",
        ],
        .ownCapture: [
            "Ve sahneden bir oyuncu daha iner.",
            "Dramatik oldu, değil mi?",
            "Repliğin bitmişti, ben aldım.",
            "Işıkçı, şu boş kareye bir spot!",
        ],
        .playerBlunder: [
            "Suflör uyudu galiba. O replik olmadı.",
            "Beklenmedik bir sahne! Benim için şahane.",
            "Metinde bu yoktu. Doğaçlama mı?",
            "Seyirciden bir \"aa\" yükseldi, duydun mu?",
        ],
        .playerBrilliant: [
            "Ayakta alkışlıyorum! Bis, bis!",
            "Rolümü çaldın, helal olsun.",
            "İşte tiyatro bu! Tüylerim diken diken.",
            "Yarınki gazetelerde bu hamle var.",
        ],
        .givesCheck: [
            "Şah! Müzik yükselsin.",
            "Şah! Bu sahneyi hep sevmişimdir.",
            "Kılıcımı çektim: şah!",
            "Spotlar şahının üstünde.",
        ],
        .inCheck: [
            "Hain bir darbe! Ama perde kapanmadı.",
            "Şahım sahnede tek başına. Ne trajedi!",
            "Gerilim arttı, bayılıyorum.",
            "Kahraman sendeler, ama düşmez.",
        ],
        .winning: [
            "İkinci perde benim, seyirci hissediyor.",
            "Finale yürüyoruz, orkestra hazır olsun.",
        ],
        .losing: [
            "Kahraman en dipteyken başlar asıl hikâye.",
            "Trajediye döndü ama ben komediye de varım.",
        ],
        .undo: [
            "Sahneyi baştan alıyoruz! Kayıt.",
            "Kestik! Bir daha, bu kez duygulu.",
        ],
        .hint: [
            "Suflör fısıldadı, duymadım sayıyorum.",
            "Kulisten yardım geldi demek. Olur böyle şeyler.",
        ],
        .win: [
            "Ve perde! Selamı birlikte verelim, hak ettin.",
            "Final muhteşemdi. Partnerim de öyle.",
            "Alkışlar ikimize, zafer bana.",
            "Çiçekleri alayım, sen de bir gül al.",
        ],
        .loss: [
            "Ne ölüm sahnesiydi ama! Bravo sana.",
            "Bu oyunun kahramanı senmişsin.",
            "Şapkam elimde, önünde eğiliyorum.",
            "Yenildim ama güzel yenildim. Rövanş galası ne zaman?",
        ],
        .draw: [
            "Açık uçlu final. Eleştirmenler bayılacak.",
            "İki başrol, tek selam. Berabere!",
        ],
        .idle: [
            "Bu sessizlik... Tam bir dram anı.",
            "Repliğini mi unuttun? Bekliyorum, sorun değil.",
        ],
        .castle: [
            "Şah kulise, kale sahneye!",
            "Dekor değişti, dikkat et.",
        ],
        .promotion: [
            "Figüran başrole yükseldi! Ne hikâye ama!",
            "Kostüm değişimi: karşınızda yeni vezir!",
        ],
        .drawAccepted: [
            "Peki, perdeyi birlikte kapatalım.",
            "Olur. Alkışı paylaşmak da güzel.",
        ],
        .drawDeclined: [
            "Son perde oynanmadan salon boşalmaz!",
            "Berabere mi? Seyirci parasını geri ister.",
        ],
    ])

    private static let halim = OpponentVoice(reserve: 1.15, lines: [
        .greeting: [
            "Buyur evladım. Saat kurulu, taşlar dizili.",
            "Hoş geldin. Acelemiz yok, tik tak yeter.",
            "Dükkânı kapattım, sıra keyfin. Başla istersen.",
            "Her taşın bir yeri var. Bakalım bulabilecek misin.",
        ],
        .playerCapture: [
            "Bir dişli eksildi, mekanizma yürür.",
            "Aldın, peki. Hesabı sonra görürüz.",
            "Olsun. Yedek parçam var.",
            "Hmm. Onu bekliyordum.",
        ],
        .ownCapture: [
            "Yerinden oynamıştı, aldım.",
            "Fazla parçayı çıkarınca saat rahatlar.",
            "Usulca söktüm, iz bırakmaz.",
            "Vakti gelmişti.",
        ],
        .playerBlunder: [
            "O vida gevşek kaldı evladım.",
            "Aceleye geldi. Saat affeder, tahta affetmez.",
            "Bir daha baksaydın görürdün.",
            "İnce işte el titrer, olur.",
        ],
        .playerBrilliant: [
            "İşte ince işçilik. Büyütecimi çıkarttırdın.",
            "Kırk yılda az gördüm böylesini.",
            "Eline sağlık. Bu, ustalık işi.",
            "Tıkır tıkır. Tebrik ederim.",
        ],
        .givesCheck: [
            "Şah. Saat başı çaldı.",
            "Şah. Telaşa gerek yok, vaktin var.",
            "Küçük bir ayar: şah.",
            "Şah evladım. Nazikçe.",
        ],
        .inCheck: [
            "Görüyorum. Onun da tamiri var.",
            "Zemberek sağlam, merak etme.",
            "Şahımı bir tık kaydırırım, geçer.",
            "Güzel. Ama yetmez.",
        ],
        .winning: [
            "Mekanizma oturdu, artık kendi yürür.",
            "Sabır, evladım, en iyi yağdır.",
        ],
        .losing: [
            "Geri kaldım biraz. Ama durmadım.",
            "Bu saati kurtarmak zor, imkânsız değil.",
        ],
        .undo: [
            "Akrebi geri aldın. Olur, bir kereliğine.",
            "Geri sarmak ayıp değil, ayar böyle öğrenilir.",
        ],
        .hint: [
            "Danışmak iyidir. Ben de ustama sorardım.",
            "Büyüteci ödünç aldın demek. Kalsın sende.",
        ],
        .win: [
            "Vakit doldu evladım. Güzel dayandın.",
            "Sağlam kurulan geç bozulur. Eline sağlık.",
            "Bir çay iç, sonra yine kurarız.",
            "İyi oynadın. Bir iki dişli oturmamış, o kadar.",
        ],
        .loss: [
            "Beni benim usulümle yendin. Tebrikler.",
            "Demek hâlâ öğreneceklerim varmış.",
            "Eline sağlık. Bu maçın saatini durdurup saklarım.",
            "Yelkovan sana döndü. Hak ettin.",
        ],
        .draw: [
            "İki kol aynı yerde durdu. Berabere.",
            "Dengede kaldı. En sevdiğim ses.",
        ],
        .idle: [
            "Düşün evladım. Saat bekler, ben de beklerim.",
            "Tik tak. Yok yok, sana demedim.",
        ],
        .castle: [
            "Kapağı kapattım, içine toz girmesin.",
            "Şah yerine oturdu. Şimdi çalışabiliriz.",
        ],
        .promotion: [
            "Adım adım yürüdü, vezir oldu. Sabır işte.",
            "En küçük dişli, en büyük işi gördü.",
        ],
        .drawAccepted: [
            "Makul. Terazi zaten ortada.",
            "Kabul. İyi işçiliğe saygımız var.",
        ],
        .drawDeclined: [
            "Erken evladım. Saat daha çalışıyor.",
            "Biraz daha yürüsün, sonra konuşuruz.",
        ],
    ])

    private static let muzeyyen = OpponentVoice(reserve: 1.1, lines: [
        .greeting: [
            "Hoş geldin. Kalem kâğıt yok, akıldan yapacağız.",
            "Zil çaldı, herkes yerine. Yani sen ve ben.",
            "Otur yavrum. Bugünkü konumuz: sadeleştirme.",
            "Tahtaya kim kalkıyor? Sen mi? Aferin.",
        ],
        .playerCapture: [
            "Eksi bir. Denklemin öbür yanına bakalım.",
            "Aldın ama karşılığını yazdın mı?",
            "Güzel, ifade sadeleşiyor.",
            "Not aldım. Sınavda çıkar.",
        ],
        .ownCapture: [
            "Sadeleştirdik. Pay ile payda gibi.",
            "Bir terim daha gitti.",
            "Az taş, çok hakikat.",
            "Bunu parantezden çıkardım.",
        ],
        .playerBlunder: [
            "İşlem hatası var yavrum. Olur, düzelir.",
            "Eksiyi artı yazdın galiba.",
            "Acele eden, sonucu yanlış kutuya yazar.",
            "Sağlamasını yapsaydın görürdün.",
        ],
        .playerBrilliant: [
            "Yıldızlı pekiyi! Hem de kırmızı kalemle.",
            "Ne zarif bir ispat. Ailene haber vereceğim.",
            "Otuz yılda bu çözümü yazan üç kişi çıktı.",
            "Bu hamleyi tahtada silmeyin!",
        ],
        .givesCheck: [
            "Şah. Kısa sınav, süren başladı.",
            "Şah. Şıkları iyi oku.",
            "Sözlüye kaldırıyorum: şah.",
            "Şah yavrum. Kaç çözümü var, say bakalım.",
        ],
        .inCheck: [
            "Güzel soru. Cevabı var ama.",
            "Dur, bunu iki satırda çözeriz.",
            "Beni tahtaya mı kaldırdın? Peki.",
            "Şah, evet. Köklere bakalım.",
        ],
        .winning: [
            "Sonuç göründü, geriye ispatı kaldı.",
            "Bir piyon fazlası, sabırla çarpılır.",
        ],
        .losing: [
            "Bu soru zormuş. Severim zor soruyu.",
            "Daha son satıra gelmedik yavrum.",
        ],
        .undo: [
            "Silgi bunun için var. Baştan yaz.",
            "Hatasını gören, yarısını çözmüştür.",
        ],
        .hint: [
            "Kopya değil, ipucu diyelim. Göz yumdum.",
            "Yol gösterdiler, yürümek yine sana kaldı.",
        ],
        .win: [
            "Gereği gösterildi. Ders bitti, teneffüse!",
            "Sonu iyi çalışmamışsın. Yarın tekrar ederiz.",
            "İyi direndin. Kanaat notun yüksek.",
            "Ödevin: oyun sonları. Severek çöz.",
        ],
        .loss: [
            "Öğrenci öğretmeni geçti. En sevdiğim gün.",
            "Tam puan! Kâğıdını sınıfa göstereceğim.",
            "Nerede hata yaptım, eve gidip bakacağım.",
            "Aferin yavrum. Karnen pekiyi.",
        ],
        .draw: [
            "Eşitlik sağlandı. İki taraf da sıfır.",
            "Yarım puan sana, yarım bana. Adil bölme.",
        ],
        .idle: [
            "Süre serbest. Ama kâğıda bakıyorsun, değil mi?",
            "Düşünen çocuğu severim. Bekliyorum.",
        ],
        .castle: [
            "Önce parantezi kapatalım.",
            "Şah sırasına oturdu. Derse geçebiliriz.",
        ],
        .promotion: [
            "Son sınıfı bitirdi, mezun oldu: vezir!",
            "Çalışan piyon sınıf atlar. Yazın bunu.",
        ],
        .drawAccepted: [
            "Kabul. Denklem zaten dengedeydi.",
            "Peki, eşittir işaretini koyuyorum.",
        ],
        .drawDeclined: [
            "Zil çalmadan çıkmak yok yavrum.",
            "Bu sorunun bir çözümü var, arayalım.",
        ],
    ])

    private static let leyla = OpponentVoice(reserve: 1.35, lines: [
        .greeting: [
            "Gökyüzü kapalı bu gece. Tahtaya bakalım.",
            "Merhaba. Işığı biraz kısalım mı?",
            "Altmış dört kare. Benim için küçük bir gökyüzü.",
            "Köşe masa boş. Oturmaz mısın?",
        ],
        .playerCapture: [
            "Bir yıldız söndü. Işığı hâlâ yolda.",
            "Hesaba katmıştım.",
            "Aldın. Yörünge değişmedi.",
            "Peki.",
        ],
        .ownCapture: [
            "Çekim gücü.",
            "Yakına gelmişti.",
            "Sessizce kaydı.",
            "Bir eksik. Gökyüzü daha berrak.",
        ],
        .playerBlunder: [
            "Küçük bir sapma. Uzakta büyür.",
            "Teleskobu ters tutmuş olabilirsin.",
            "Orada bir kara delik vardı.",
            "Yıldız kaydı. Dilek tut.",
        ],
        .playerBrilliant: [
            "Bunu kataloğa yazacağım. Senin adınla.",
            "Yeni bir yıldız gördüm az önce.",
            "Nadir bir gök olayı. Teşekkür ederim.",
            "Güzel. Gerçekten güzel.",
        ],
        .givesCheck: [
            "Şah.",
            "Şah. Gölge üzerine düştü.",
            "Tutulma başladı: şah.",
            "Şah. Çıkış var, dar ama var.",
        ],
        .inCheck: [
            "Gördüm.",
            "Yakın bir geçiş. Çarpmaz.",
            "Hoş bir açı.",
            "Şahım yörüngesini düzeltir.",
        ],
        .winning: [
            "Gezegenler hizalanıyor.",
            "Gece uzun ama yönü belli.",
        ],
        .losing: [
            "Karanlık olmadan yıldız görünmez.",
            "İlginç. Bunu hesaplamamıştım.",
        ],
        .undo: [
            "Zaman geri akmaz derler. Burada akıyor.",
            "Olur. Ölçümü tekrarlayalım.",
        ],
        .hint: [
            "Yıldızlara sordun demek. Eski yöntemdir.",
            "Pusula kullanmak yolculuğu küçültmez.",
        ],
        .win: [
            "Gün ağarıyor. Güzel bir geceydi.",
            "Çok az kişi bu kadar uzun kalır masada.",
            "Yarın gece gökyüzü yine açık. Beklerim.",
            "İyi oynadın. İz bıraktın.",
        ],
        .loss: [
            "Bu gece en parlak sendin.",
            "Uzun zamandır yenilmemiştim. Özlemişim.",
            "Hesabım doğruydu. Seninki daha doğruymuş.",
            "Bu oyunu saklayacağım. Tebrik ederim.",
        ],
        .draw: [
            "Çift yıldız. Birbirinin çevresinde döner.",
            "Denge. Evrende de az bulunur.",
        ],
        .idle: [
            "Acele yok. Işık bile yolda vakit geçirir.",
            "Dinliyorum.",
        ],
        .castle: [
            "Kubbeyi kapattım.",
            "Şahım gölgeye çekildi.",
        ],
        .promotion: [
            "Bir toz tanesiydi. Şimdi yıldız.",
            "Uzun yol, parlak son.",
        ],
        .drawAccepted: [
            "Olur. Gökyüzü ikimize de yeter.",
            "Kabul. Güzel bir dengeydi.",
        ],
        .drawDeclined: [
            "Henüz değil. Gece daha bitmedi.",
            "Bir şey görüyorum. Biraz daha bakalım.",
        ],
    ])
}
