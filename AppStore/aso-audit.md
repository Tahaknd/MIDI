# ASO denetimi: Glowpad (iOS), 2026-12-15

**Yöntem:** `.claude/skills/aso` (coreyhaines31/marketingskills). Lullo'da kullanılan skill buraya kopyalandı.
**Uygulama henüz yayında değil.** Bu yüzden canlı sayfa yerine şu kaynaklar kullanıldı:
- App Store Connect'e girilen metinler (`AppStore/localized/*.json` ve 14 Aralık'ta yapılan isim değişikliği).
- Rakipler için herkese açık App Store sayfaları (US mağazası).

Arama hacmi gibi ücretli araç verisi kullanılmadı.

| | |
|---|---|
| App id | 6846887001 · `com.tahaknd.midiklavye` |
| Sürüm | 1.0 (9) incelemede · 1.1.0 (10) TestFlight'ta |
| Fiyat | $2.99, ücretli. Uygulama içi satın alma yok |
| Marka seviyesi | Challenger: yeni uygulama, 0 oy. Her karakter kurala göre puanlandı |

## Puan kartı

Puanlar 1.0'ın mağazaya girdiği hâli için.

| Boyut | Puan | Ana sorun |
|---|---|---|
| Başlık ve alt başlık (%20) | 5/10 | İsim değişince 25 dilin neredeyse hepsinde alt başlık adı tekrar ediyor. Anahtar kelime alanı da aynı kelimeleri yeniden harcıyor |
| Açıklama (%15) | 7/10 | Açılış ve bölümler iyi, promo metni kullanılıyor. Sosyal kanıt yok |
| Görseller (%25) | 7/10 | 6 başlıklı ve yerelleştirilmiş görsel var, iPad seti de var. Önizleme videosu yok |
| Puan ve yorumlar (%20) | 0/10 | 0 oy. **Uygulamada puan isteme kodu yok** |
| Metadata ve güncellik (%10) | 8/10 | 25 dil, yeni sürüm. Uygulama içi etkinlik yok |
| Dönüşüm sinyalleri (%10) | 6/10 | Rakiplerin hepsi ücretsiz, Glowpad $2.99. "Hesap yok, reklam yok, abonelik yok" vurgusu bunu dengeliyor, ama daha öne çıkmalı |
| **Toplam** | **52/100 (C)** | 20 puanlık kayıp oylardan geliyor. 10 puan alt başlık ve anahtar kelime tekrarından |

1.1 bu dosyadaki metinlerle çıkarsa başlık ve alt başlık puanı 8/10'a çıkar, toplam yaklaşık 58 olur.

## İlk 3 hızlı kazanç

### 1. Adı tekrar eden alt başlıkları değiştir (25 dil, 1.1 ile)
İsim "Glowpad: Beat Maker & Loops" olunca eski alt başlıklar aynı kelimeleri ikinci kez söylemeye başladı. Apple her kelimeyi bir kez indeksliyor; tekrar eden kelime boşa giden alan demek.

| Dil | Ad | Eski alt başlık | Yeni alt başlık |
|---|---|---|---|
| en-US | Glowpad: Beat Maker & Loops | Drum Pads, Looper, Music **Maker** | Drum Pads, Looper & DJ Mixer (28) |
| tr | Glowpad: Beat Yap & Loop Kur | **Beat Yap, Loop Kur**, Paylaş | Davul Pad, Looper ve DJ Mikser (30) |
| de | Glowpad: Beats & Loops machen | **Beats, Loops** & Soundpad | Drum Pads, Looper & DJ-Mixer (28) |
| es | Glowpad: Crear Beats y Loops | **Beats, loops** y soundpad | Pads de batería, looper y DJ (28) |
| id | Glowpad: Beat Maker & Loop | **Beat Maker & Loop** Soundpad | Drum Pad, Looper & Mixer DJ (27) |

Diğer diller de aynı mantıkla değiştirildi: ad "beat ve loop" diyor, alt başlık "drum pad, looper, DJ mikser" diyor. Rakiplerin altısı da başlık ya da alt başlıkta "drum pad" veya "DJ" kullanıyor.

### 2. Anahtar kelime alanından ad ve alt başlıktaki kelimeleri çıkar, boşalan yeri doldur
Örneğin en-US'ta `beat maker`, `drum pad`, `loops` ve `music maker` zaten ad ve alt başlıkta geçiyordu. Boşalan yere uygulamadaki tarzlar ve rakip boşluğu kondu:

- **en-US önce:** `beat maker,drum pad,loops,sampler,music maker,soundpad,dj,hip hop,trap,remix,groove,rhythm,lofi` (95)
- **en-US sonra:** `music,sampler,soundpad,hip hop,trap,remix,groove,rhythm,lofi,edm,house,techno,reggaeton,studio,jam` (100)

House, Techno ve Reggaeton uygulamada hazır tarz olarak var, ama hiçbir indekslenen alanda geçmiyordu.

### 3. CJK anahtar kelime alanlarını doldur
App Store Connect sınırı 100 *karakter* olarak uyguluyor. Bu dillerde alanın yarısı boştu:

| Dil | Önce | Sonra |
|---|---|---|
| zh-Hans | 53/100 | 94/100 |
| ko | 56/100 | 90/100 |
| zh-Hant | 60/100 | 93/100 |
| ja | 75/100 | 97/100 |

25 dilin hepsinde yeni değerler `AppStore/localized/store_*.json` dosyalarında. Kontrol edilenler:
- Ad 30, alt başlık 30, anahtar kelime 100 karakter sınırını aşan yok.
- Virgülden sonra boşluk yok.
- Ad, alt başlık ve anahtar kelime alanları arasında kelime tekrarı yok ("og", "और" gibi bağlaçlar dışında).

İngilizce dışındaki dilleri ana dili olan biri bir kez gözden geçirse iyi olur.

## Puan ve yorumlar: en büyük kayıp
- Kodda `requestReview` ya da `SKStoreReviewController` yok. Puan toplamın %20'si ve aynı zamanda bir sıralama sinyali.
- **Öneri (1.1):** olumlu bir anda puan iste. Örneğin ilk video dışa aktarımından ya da üçüncü loop kaydından sonra. Apple bunu yılda en fazla 3 kez gösteriyor.
- Rakiplerin oy sayısı 662 ile 675 bin arasında, puanları 4,5–4,8.

## Görseller
- iPhone ve iPad için 6'şar başlıklı görsel var, 25 dilde yerelleştirilmiş.
  - İlk üçü: ana ekran, looper, pada ses atama.
  - Görsel başlıkları Haziran 2025'ten beri indeksleniyor. "Make beats in seconds", "Loop what you play" gibi başlıklar zaten anahtar kelime taşıyor.
- **Video yok.** Pad'ler ışıklı ve hareketli, bu yüzden 15–30 saniyelik sessiz bir önizleme bu uygulamada özellikle işe yarar. Uygulamanın kendi video dışa aktarımı hazır bir kaynak.
- Yeni Arcade pad görünümü 1.1'in ilk görseli olmaya aday. Rakiplerin hiçbirinde krom kapaklı, gerçekçi buton görünümü yok.

## Dönüşüm
- Rakiplerin hepsi ücretsiz ve abonelikli. Glowpad tek seferlik $2.99, reklam ve abonelik yok. Bu şu an açıklamanın son satırında.
- **Öneri:** promo metninin başına al. Örneğin "One price, no subscription, no ads." Promo metni sürüm gerektirmeden değiştirilebiliyor.

## Rakip karşılaştırması (US)

| Uygulama | Alt başlık | Puan | Oy |
|---|---|---|---|
| **Glowpad: Beat Maker & Loops** | Drum Pads, Looper & DJ Mixer *(1.1)* | – | 0 |
| Groovepad - Music & Beat Maker | Make & mix beats on a DJ pad! | 4,8 | 520.016 |
| Drum Pad Machine - Beat Maker | Make music & play DJ beats! | 4,6 | 675.444 |
| Launchpad - Music & Beat Maker | Play, Record & Remix like a DJ | 4,8 | 35.257 |
| BandLab – Music Maker & Beats | AI Music Tools, Editor & DAW | 4,7 | 520.373 |
| Drum Pads 24 Beat Maker Music | Make EDM, trap, dubstep beats | 4,7 | 12.476 |
| Beat Looper Pro - Music Maker | Drum pad, dj mix & launchpad | 4,7 | 35.526 |

Rakiplerin başlık ve alt başlığında geçip eski metinlerimizde olmayan kelimeler: **dj** (alt başlıkta), **mix**, **edm**, **remix**.
- dj, edm ve remix eklendi.
- "launchpad" ve "dubstep" kullanılmadı. Launchpad bir donanım markası; dubstep tarzı uygulamada yok.

## Uygulama sırası
1. **1.1 ile (hazır, bekliyor):** 25 dilde yeni alt başlık ve anahtar kelimeler (`store_*.json`). Alt başlık ve anahtar kelimeler ancak yeni bir sürümle değişebiliyor.
2. **1.1'e kod olarak:** puan isteme akışı.
3. **1.1 görselleri:** Arcade görünümüyle yeni ilk görsel ve 15–30 saniyelik önizleme videosu.
4. **Yayından sonra, istediğin zaman:** promo metninde "tek fiyat, abonelik yok" vurgusu.
5. **Sonra:** es-MX'e es-ES'ten farklı anahtar kelimeler. US mağazası es-MX alanını da indeksliyor; şu an iki alan aynı kelimeleri taşıyor.

## Ölçülemeyenler
Şunlar ücretli araç ya da App Store Connect Analytics verisi gerektiriyor:
- Kelime arama hacmi ve zorluğu
- Sıralama
- İndirme ve dönüşüm oranı

Rakiplerin gizli anahtar kelime alanı da görülemiyor.
