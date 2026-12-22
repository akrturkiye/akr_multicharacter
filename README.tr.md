# akr_multicharacter

[English](README.md) · **Türkçe**

Bigrise Technologies · FiveM / QBox · [akr_spawn](https://github.com/akrturkiye/akr_spawn/blob/main/README.tr.md)

Kartal Studio V için Türkçe ve İngilizce karakter seçim ekranı. Oyuncu karakterini oyun içinde önizleyip döndürebilir, yeni karakter oluşturabilir ve tam adını yazarak silebilir. Mevcut karakterler doğma konumunu haritadan seçer. Yeni karakterler daire seçimine ve görünüm düzenleyicisine geçer.

> [!IMPORTANT]
> Bu kılavuz `qbx_core` **1.24.1** sürümünü esas alır. Kurulumun 3. ve 4. adımlarındaki **iki sunucu korumasını da** uygulayın. Her QBox güncellemesinden sonra tekrar kontrol edin.

## İki sunucu koruması neden gerekli?

QBox 1.24.1'de yerleşik karakter menüsünü kapatmak, istemcilerin sunucuda kayıtlı eski karakter işlemlerine erişimini engellemez. Bu işlemlere doğrudan gelen istekler [akr_multicharacter](server/main.lua) içindeki hız sınırlarından ve aynı hesapta eş zamanlı işlemleri önleyen kilitlerden geçmez.

- **Karakter seçimi ve oluşturma.** `server/character.lua` koruması listeleme, önizleme, giriş ve oluşturma işlemleriyle eski silme olayını kapatır. QBox karakter yuvası sınırını kendisi kontrol eder. Ancak yerleşik oluşturma işlemi AKR'nin [en az 18 yaş ve uyruk kurallarını](server/identity.lua) uygulamaz. Yerleşik giriş işlemi de AKR'nin doğma yeri seçiminden bağımsız çalışır.
- **Karakter silme.** `server/player.lua` koruması silme olayıyla aynı adı taşıyan ayrı bir callback'i kapatır. QBox burada karakterin hesaba ait olduğunu doğrular, ancak tam ad istemez. Bu kayıt açık kalırsa oyuncu AKR'nin tam adla silme onayını atlayabilir.

İki koruma da `characters.useExternalCharacters` ayarına bağlıdır. Değeri `false` yapıp sunucuyu yeniden başlattığınızda QBox yerleşik işlemleri tekrar kaydeder. AKR'nin kullandığı sunucu export'larını koruyun.

## V1.2’den güncelleme

Özel ayarlarınızı yedekleyin ve iki kaynağın da V1.3 paketlerini eksiksiz kurun. Arayüz mesajları değiştiği için aynı kaynağın Lua ve web dosyalarını birlikte güncelleyin. Özel ayarlarınızı geri yükleyip sunucuyu yeniden başlatın. Mevcut QBox korumaları ve veritabanı yapısı aynı kalır.

## Kurulum

### 1. Bağımlılıklar ve dizinler

OneSync'i etkinleştirin. [Manifestteki](fxmanifest.lua) kaynakları ve kendi bağımlılıklarını kurun. `spawnmanager`, `ox_lib`, `oxmysql`, `qbx_core`, `ox_inventory`, `qbx_idcard`, `qbx_properties` ve `illenium-appearance` iki AKR kaynağından önce çalışmalıdır.

QBox, görünüm ve mülk tabloları (`players`, `playerskins`, `properties`) hazırsa ek SQL aktarımı gerekmez. NUI dosyaları doğrudan çalışır. Bu depoyu ve [akr_spawn](https://github.com/akrturkiye/akr_spawn/blob/main/README.tr.md) deposunu indirin. ZIP'ten çıkarırken `-main` ekini ve iç içe klasörleri kaldırın. Klasör adlarını aynen koruyun.

```text
resources/
├── [AKR]/
│   ├── akr_multicharacter/fxmanifest.lua
│   └── akr_spawn/fxmanifest.lua
└── [qbx]/
    └── qbx_core/
```

### 2. QBox ayarları

Sunucuyu durdurup aşağıdaki üç dosyanın yedeğini alın. Yollar `resources/[qbx]/qbx_core/` dizinine göredir. Grubunuz farklıysa kendi `qbx_core` dizininizi kullanın.

**`config/client.lua`** içindeki mevcut `characters` tablosunda şu iki değeri ayarlayın. Tablonun diğer alanlarını koruyun.

```lua
useExternalCharacters = true,
startingApartment = true,
```

### 3. Birinci koruma — `server/character.lua`

**Dosyanın en başına**, mevcut `local config` satırından önce aşağıdaki `if` satırını ekleyin. Dosyanın başlangıcı şöyle görünmeli.

```lua
if require 'config.client'.characters.useExternalCharacters then return end

local config = require 'config.server'
```

Böylece harici modda QBox'ın `getCharacters`, `getPreviewPedData`, `loadCharacter` ve `createCharacter` callback'leri ile eski `qbx_core:server:deleteCharacter` ağ olayı kaydedilmez.

### 4. İkinci koruma — `server/player.lua`

`DeleteCharacter` ve `ForceDeleteCharacter` fonksiyonları arasındaki **tek satırlık callback kaydını** bulun.

```lua
lib.callback.register('qbx_core:server:deleteCharacter', DeleteCharacter)
```

Bu satırı yerinde aşağıdaki blokla **değiştirin**. Eski satırın ayrıca kalmadığını kontrol edin.

```lua
if not require 'config.client'.characters.useExternalCharacters then
    lib.callback.register('qbx_core:server:deleteCharacter', DeleteCharacter)
end
```

Bu dosyada aynı isimle ayrı bir silme callback'i kaydedilir. Yalnızca bu kaydı koşula bağlayın. İki fonksiyonu, `Login` işlemini ve `exports('DeleteCharacter', ForceDeleteCharacter)` satırını koruyun. AKR silme işleminde bu sunucu export'unu kullanır.

Farklı bir sürümde kod taşınmışsa kayıtları adlarıyla arayın. Eşdeğer koruma varsa tekrar eklemeyin. `server/character.lua` başka görevler de üstleniyorsa dosyanın tamamını durdurmadan önce bu görevleri inceleyin.

### 5. Başlatma

`server.cfg` içinde bağımlılıklardan sonra bu sırayı kullanın.

```cfg
ensure akr_spawn
ensure akr_multicharacter
```

Zaten `ensure [AKR]` kullanıyorsanız ek satırlara gerek yoktur. Manifest `akr_spawn` bağımlılığını bildirir. Çakışan karakter ve doğma menülerini devre dışı bırakın. Bu akış `qbx_spawn` gerektirmez. `ensure [qbx]` gibi grup başlangıçlarını da kontrol edin. FiveM'in `spawnmanager` kaynağını açık tutun. Sunucuyu tamamen yeniden başlatın.

## Arayüz dili

`akr_multicharacter` ve `akr_spawn` aynı `akr_locale` ayarını kullanır. Ayar yoksa veya desteklenmeyen bir değer girilirse **iki ekran da varsayılan olarak İngilizce açılır**. Bu durumda `qb_locale` Türkçe olsa bile AKR İngilizce kalır.

`server.cfg` dosyasına `ensure [AKR]` veya ayrı AKR başlatma satırlarından önce aşağıdaki satırlardan birini ekleyin. Ayarın oyunculara iletilmesi için `setr` kullanın.

| Dil | `server.cfg` satırı |
| --- | --- |
| İngilizce (varsayılan) | `setr akr_locale "en"` |
| Türkçe | `setr akr_locale "tr"` |

Bu kaynağın metinlerini [locales/en.json](locales/en.json) veya [locales/tr.json](locales/tr.json) dosyasından düzenleyin. JSON anahtarlarını koruyun. Eksik çeviriler için İngilizce karşılıklar kullanılır. Yeni bir dil eklemek için her iki kaynakta da `en.json` dosyasını kopyalayın, dosya adı olarak iki harfli dil kodunu kullanın ve `akr_locale` değerini bu koda ayarlayın.

Değişiklikten sonra sunucuyu yeniden başlatın. Daire seçimi ve görünüm düzenleme dahil diğer kaynaklar kendi dil ayarlarını kullanır.

Uyruk listesi açıkken yeni karakter formunda hiçbir uyruk seçili gelmez. Liste her açılışta en üstten başlar ve arayüz diline göre sıralanır. Oyuncu çevrilmiş etiketi seçtiğinde QBox’ın özgün değeri kaydedilir. Meslek ve rütbe adları QBox’tan gelir.

## Özelleştirme

| Dosya | Ayar |
| --- | --- |
| [config.lua](config.lua) | `brand`, `location` (QBox `characters.locations` sıra numarası), `cameraDistance`, `cameraFov` ve milisaniye cinsinden `modelTimeout` |
| `qbx_core/config/server.lua` | `characters.defaultNumberOfCharacters` ve `characters.playersNumberOfCharacters`. Önce `license2`, sonra `license` kontrol edilir. Limit düşerse mevcut karakterler korunur. |
| `qbx_core/config/client.lua` | `enableDeleteButton`, `profanityWords`, `limitNationalities` ve `dateMin`. Tarih biçimini `YYYY-MM-DD` olarak tutun. AKR üst sınırı sunucu tarihinden 18 yıl geriye giderek hesaplar. |
| `qbx_core/data/nationalities.lua` | Uyruk listesi. Etiketler her dil dosyasının `ui.nationalities` bölümündedir. Anahtarlar QBox kayıtlarıyla eşleştiği için yalnızca değerleri değiştirin. |
| `qbx_core/config/shared.lua` | `starterItems` yalnızca yeni karaktere verilir. Envanter 15 saniyede hazır olmazsa veya ekleme başarısız olursa sunucu konsolunu kontrol edin. Sonraki girişte otomatik tekrar yapılmaz. |
| `akr_spawn/config.lua` | Haritadaki sabit doğma noktaları ve sıraları |

Ad ve soyad ayrı ayrı en az iki harf, en fazla beş kelime ve 50 UTF-8 baytı olabilir. Türkçe harfler, boşluk, tire ve kesme işareti desteklenir. Silme için sunucu lisansı, oturumu ve tam adın birebir eşleşmesini kontrol eder. `qbx_core:server:characterDeleted` olayı 15 saniye içinde gelmezse başarı gösterilmez. Yeniden denemeden önce kayıtları kontrol edin.

## Doğrulama

Sunucu veri dizininden Lua 5.4 ile çalıştırın.

```sh
lua "resources/[AKR]/akr_multicharacter/tests/check_core.lua"
lua "resources/[AKR]/akr_multicharacter/tests/server.lua"
lua "resources/[AKR]/akr_multicharacter/tests/client.lua"
lua "resources/[AKR]/akr_multicharacter/tests/server.lua" tr
lua "resources/[AKR]/akr_multicharacter/tests/client.lua" tr
```

- [check_core.lua](tests/check_core.lua) yukarıdaki ayarları, iki korumayı ve silme export'unu dosyalarda arar. Farklı bir dizin için ilk argüman olarak `qbx_core` yolunu verin. `REVIEW` çıkan satırları elle inceleyin. Bu metin kontrolü çalışan sunucudaki olayları denetlemez.
- Diğer iki test örnekteki klasör yapısını, QBox ayarlarını ve her iki AKR kaynağını kullanır. [bridge.lua](tests/bridge.lua) FiveM çağrılarını taklit eder. Veritabanı bağlantısı gerekmez. Testler yarıda kalan girişleri, eski harita işlemlerini, mülk erişimini, önizlemenin yeniden kullanımını ve başlangıç eşyalarını kapsar. Sunucu testi kilidin serbest kaldığını doğrulamak için kasıtlı bir veritabanı hatası üretir.

### FiveM kontrol listesi

1. Test hesabıyla bugün 18 yaşını dolduran ve yarın dolduracak iki doğum tarihi deneyin. Yalnızca ilk tarih kabul edilmeli.
2. Yeni karakterle daire seçip görünümü kaydedin. Başlangıç eşyalarının sonraki girişte tekrarlanmadığını kontrol edin.
3. Önizlemeyi döndürün. Haritadan geri dönün, başka karaktere geçin ve mülk listesini kontrol edin. Harita açıkken bağlantıyı kesip son konumun korunduğunu doğrulayın.
4. Daire seçiminden sonra görünüm kaydetmeden çıkın. Aktif görünümü olmayan mülk sahibi karakterde doğma seçiminden sonra düzenleyici yeniden açılmalı.
5. **Yalnızca silinebilir bir test karakterinde** önce yanlış, sonra doğru tam adı deneyin. Silme işlemi QBox'ın `characterDataTables` listesindeki ilişkili kayıtları da kalıcı olarak kaldırır.

Geri almak için sunucuyu durdurun, iki AKR kaynağını başlangıçtan çıkarın, yedeklediğiniz QBox dosyalarını ve önceki karakter/doğma yapılandırmasını geri yükleyin. Ardından sunucuyu yeniden başlatın.

## Lisans

Paketle birlikte gelen Barlow Condensed yazı tipleri [SIL Open Font License 1.1](web/Barlow-OFL.txt) kapsamında dağıtılır.

Kod ve belgeler [MIT](LICENSE) lisanslıdır. © 2026 Bigrise Technologies. Kartal Studio V logosu (`logo.png`) bu lisansın kapsamı dışındadır.
