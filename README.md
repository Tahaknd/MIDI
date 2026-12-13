# MIDI Klavye

Tablet ve telefonda (iPad, iPhone, Android) ve bilgisayarda tarayıcıdan çalışan dokunmatik MIDI klavye ve sampler. Kurulum veya uygulama mağazası gerekmez. Ana ekrana eklenince uygulama gibi açılır ve internetsiz de çalışır.

## Özellikler
- **Çoklu dokunuş klavye**: aynı anda birden fazla parmakla akor çalınır. Parmağı kaydırınca notalar art arda çalar (glissando). Tuşa basılan yer şiddeti belirler: tuşun aşağısı daha güçlü çalar.
- **8 dahili ses**: Piyano, Elektrik Piyano, Org, Synth Lead, Pad, Bas, Pluck ve Yaylılar.
- **Kendi seslerin**: WAV, MP3, M4A, AAC gibi dosyalar yüklenebilir ya da mikrofonla kayıt yapılabilir. Ses, seçilen kök notada orijinal perdesinde çalar, diğer tuşlarda perdesi otomatik değişir. Dosya adında nota varsa (`piano_C4.wav`, `bas-F#2.mp3`) kök nota otomatik bulunur. Döngü (loop) seçeneği var. Sesler cihazda (IndexedDB) saklanır.
- **Pad modu**: 4 banka (A–D) × 16 = 64 pad. 8×8 düzende 64 padin hepsi aynı anda görünür. Pad 1 sol alt köşededir, donanım pad cihazlarındaki gibi.
  - **Pad tipleri**: *Kauçuk (noktalı)*: dokulu lastik yüzey, renkli LED çerçeve ve vuruşta arkadan ışık. *Işıklı grid*: arkadan aydınlatmalı kare tuşlar. *Neon*. *Düz renkli*.
  - **Gerçekçi tepki**: pad ortasına vurmak daha güçlü çalar, kenara vurmak daha hafif. Apple Pencil basıncı da algılanır. Vurulan noktadan bir ışık dalgası yayılır ve parlaklık vuruşun şiddetine göre değişir.
  - **17 davul sesi**: Kick, 808 Kick, Snare, 808 Snare, Rim, Clap, Snap, Hi-hat, Açık hi-hat, Ride, Crash, 3 Tom, Conga, Shaker, Cowbell. Her vuruşta perde ve seviye biraz değişir, bu yüzden makine gibi tekdüze duyulmaz. Kapalı hi-hat açık hi-hat'i susturur.
  - **Note Repeat**: padi basılı tutunca seçilen tempoda (BPM) ve aralıkta (1/4 – 1/32, triole dahil) tekrar çalar.
  - Her pada davul, kendi ses veya enstrüman notası atanabilir. Renk, tek vuruş veya basılı tutma davranışı da pad başına seçilir. Harici MIDI'ye davullar General MIDI davul notalarıyla gönderilir.
- **Sustain**, oktav değiştirme, tuş genişliği ayarı ve tek/iki sıra klavye.
- **Nota isimleri**: C D E veya Do Re Mi olarak gösterilebilir.
- **MIDI çıkış/giriş**: Web MIDI destekleyen tarayıcılarda (Android ve masaüstü Chrome/Edge) DAW'a veya synth'e MIDI gönderilebilir. Harici bir MIDI klavyeyle bu sesler de çalınabilir.
- Bilgisayar klavyesiyle çalma: `A W S E D F T G Y H U J K O L`, `Z`/`X` oktav, `Boşluk` sustain.

## Cihaz notları
| | iPhone / iPad (Safari) | Android (Chrome) | Masaüstü (Chrome/Edge) |
|---|---|---|---|
| Klavye, padler, kendi sesler | ✅ | ✅ | ✅ |
| Mikrofonla kayıt | ✅ | ✅ | ✅ |
| Harici MIDI çıkışı | ❌ Apple, Safari'de Web MIDI'ye izin vermiyor | ✅ (USB/Bluetooth) | ✅ |

- iPhone/iPad'de ses gelmezse yan taraftaki sessiz anahtarını kapatın (iOS 17 ve sonrasında genelde gerekmez).
- Mikrofon ve uygulama yükleme özellikleri için sayfanın **HTTPS** üzerinden açılması gerekir.

## Yayınlama (ücretsiz)
Hepsi statik dosya, sunucu tarafı yok. Seçenekler:
1. **GitHub Pages**: Settings → Pages → *Deploy from a branch* → dalı ve `/ (root)` klasörünü seç. Özel (private) depolarda bu özellik ücretli plan gerektirir.
2. **Netlify / Cloudflare Pages / Vercel**: klasörü sürükleyip bırakmak yeterli.

Sonra tablette adresi açın:
- **iPad/iPhone**: Safari → Paylaş → *Ana Ekrana Ekle*
- **Android**: Chrome menüsü → *Uygulamayı yükle*

## Yerelde deneme
```bash
python3 -m http.server 8000
# http://localhost:8000
```
Aynı Wi-Fi'daki tabletten `http://<bilgisayar-ip>:8000` adresiyle açılabilir. Bu adres HTTPS olmadığı için mikrofon ve çevrimdışı mod burada çalışmaz.

## Dosyalar
- `index.html` – arayüz
- `style.css` – görünüm
- `app.js` – ses motoru, klavye, padler, ses yükleme, MIDI
- `sw.js` – çevrimdışı önbellek (dosyaları değiştirince `VERSION` değerini artırın)
- `manifest.webmanifest`, `icons/` – ana ekran uygulaması
