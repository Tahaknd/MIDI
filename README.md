# MIDI Klavye (iOS / iPadOS)

iPhone ve iPad için **native** (Swift + SwiftUI) MIDI klavye ve pad kontrolcüsü. App Store'a gönderilmek üzere hazırlandı.

## Özellikler

- **Gerçekçi arayüz:** fırçalanmış metal panel, ceviz yan paneller, yeşil arka ışıklı LCD, metal düğmeler, LED'li donanım butonları, kırmızı keçe şeridi, gölgeli tuşlar
- **Klavye:** çoklu dokunuş, glissando, 1 veya 2 sıra, ayarlanabilir tuş genişliği, nota adları (C-D-E / Do-Re-Mi), oktav kaydırma, sustain
- **Pitch bend ve modülasyon tekerlekleri** (bend aralığı ±1…12 yarım ton)
- **Pad modu:** 4×4 veya 8×8, A–D arası 4 bank (64 pad). Stiller:
  - **Kauçuk:** MPC tarzı, noktalı yüzey
  - **Grid:** Launchpad tarzı
  - **Neon**
  - **Düz**
- **Note Repeat:** örnek doğruluğunda, BPM ve bölüm (1/4 … 1/32T) ayarlı
- **Velocity:** dokunuş konumuna, dokunuş boyutuna veya Apple Pencil basıncına göre; ya da sabit
- **Sesler:** 8 sentez enstrümanı (piyano, e-piyano, org, synth, pad, bas, pluck, yaylı) ve 17 sentezlenmiş davul
- **Kendi sesini yükle:** WAV, MP3, M4A, AIFF, CAF dosyaları içe aktarılabilir veya mikrofonla kaydedilebilir. Kök nota, loop ve baştaki sessizliğin otomatik kırpılması desteklenir. Yüklenen sesler klavyede çalınabilir veya padlere atanabilir.
- **MIDI:**
  - CoreMIDI sanal kaynak ve hedef ("MIDI Klavye"): GarageBand, AUM, Logic gibi uygulamalarla çalışır
  - USB MIDI cihazları, Bluetooth MIDI ve ağ üzerinden MIDI (Network Session)
  - MIDI giriş: harici bir klavyeyle uygulamanın seslerini çalabilirsin
  - Kanal seçimi, davullar için kanal 10 (GM eşlemesi), CC1/CC64/pitch bend gönderimi
- **11 dil:** English, Türkçe, Deutsch, Español, Français, Italiano, Português (BR), Русский, 日本語, 한국어, 简体中文. Dil, iOS Ayarlar → MIDI Klavye → Dil bölümünden uygulamaya özel seçilebilir.
- Arka planda çalma (başka bir müzik uygulamasına MIDI gönderirken de)

## Proje yapısı

```
ios/
  project.yml                 XcodeGen tanımı (.xcodeproj bundan üretilir)
  MIDIKlavye/
    App/                      Uygulama girişi ve AppState
    Audio/                    AVAudioEngine, sample kütüphanesi, kayıt
    MIDI/                     CoreMIDI yöneticisi
    UI/                       Panel, klavye, padler ve sayfalar
    Resources/                Localizable.xcstrings, InfoPlist.xcstrings, Assets
  Packages/MIDICore/          Platformdan bağımsız ses motoru + modeller (testli)
  Tools/i18n/                 Çeviri kataloğu üretici
  Tools/ci/                   CI betikleri
```

`MIDICore` gerçek zamanlı güvenli bir ses motorudur: render sırasında bellek ayırmaz ve kilit beklemez, sesler önceden ayrılmış havuzlardan kullanılır. Linux'ta da derlenip test edilebilir:

```bash
swift test --package-path ios/Packages/MIDICore
```

## Xcode'da açma

Gereksinimler: Xcode 15 veya üzeri (String Catalog desteği için), iOS 16 ve üzeri hedef.

```bash
brew install xcodegen
cd ios
xcodegen generate
open MIDIKlavye.xcodeproj
```

> `.xcodeproj` git'e eklenmez. `project.yml` değiştiğinde `xcodegen generate` komutunu yeniden çalıştır.

### İmzalama

1. Xcode'da **MIDIKlavye** hedefi → *Signing & Capabilities* → *Team* olarak geliştirici hesabını seç. İstersen bunu kalıcı yapmak için `project.yml` içindeki `DEVELOPMENT_TEAM` değerini doldurabilirsin.
2. Bundle ID varsayılan olarak `com.tahaknd.midiklavye`. Değiştirmek istersen `project.yml` içindeki `PRODUCT_BUNDLE_IDENTIFIER` değerini güncelle.

## App Store'a gönderme

1. [App Store Connect](https://appstoreconnect.apple.com)'te aynı Bundle ID ile yeni bir uygulama oluştur.
2. Sürüm numarasını `project.yml` içindeki `MARKETING_VERSION` ile, build numarasını `CURRENT_PROJECT_VERSION` ile belirle. Build numarası her yüklemede artmalı.
3. Xcode'da hedef cihaz olarak *Any iOS Device* seç, ardından **Product → Archive → Distribute App → App Store Connect** adımlarını izle.
4. Yüklenen buildi önce TestFlight'ta dene, sonra incelemeye gönder.
5. Gizlilik etiketi: uygulama veri toplamaz. Mikrofon yalnızca kullanıcı kayıt yaparken, Bluetooth yalnızca BLE MIDI için kullanılır; kullanım açıklamaları 11 dilde hazır.
6. Şifreleme beyanı `ITSAppUsesNonExemptEncryption = NO` olarak ayarlı.

## Çeviriler

Metinler `Resources/Localizable.xcstrings` dosyasında tutulur. Yeni bir metin eklediğinde:

```bash
cd ios
# Tools/i18n/translations.py dosyasına yeni anahtarın çevirilerini ekle
python3 Tools/i18n/gen_xcstrings.py
```

Betik, koddaki `Text("…")`, `String(localized: "…")` gibi anahtarları bulur ve çevirisi eksik olanları listeler. Xcode'un kendi String Catalog düzenleyicisi de kullanılabilir.

## CI

`.github/workflows/ios.yml` her push'ta iki iş çalıştırır:

- Linux'ta MIDICore testleri
- macOS'ta simülatör için uygulama derlemesi

Commit mesajında `[screenshots]` geçerse simülatörde ekran görüntüleri de alınır.

## Web sürümü

Önceki PWA (web) sürümü kaldırıldı, çünkü uygulama yalnızca App Store'da yayınlanacak. Bu sürüm git geçmişinde ve `main` dalının ilk halinde duruyor.
