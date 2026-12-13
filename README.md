# MIDI Klavye

Tablet ve telefonda (iPad, iPhone, Android) ve bilgisayarda tarayıcıdan çalışan dokunmatik MIDI klavye ve sampler. Kurulum veya uygulama mağazası gerekmez. Ana ekrana eklenince uygulama gibi açılır ve internetsiz de çalışır.

## Özellikler
- **Çoklu dokunuş klavye**: aynı anda birden fazla parmakla akor çalınır. Parmağı kaydırınca notalar art arda çalar (glissando). Tuşa basılan yer şiddeti belirler: tuşun aşağısı daha güçlü çalar.
- **8 dahili ses**: Piyano, Elektrik Piyano, Org, Synth Lead, Pad, Bas, Pluck ve Yaylılar.
- **Kendi seslerin**: WAV, MP3, M4A, AAC gibi dosyalar yüklenebilir ya da mikrofonla kayıt yapılabilir. Ses, seçilen kök notada orijinal perdesinde çalar, diğer tuşlarda perdesi otomatik değişir. Dosya adında nota varsa (`piano_C4.wav`, `bas-F#2.mp3`) kök nota otomatik bulunur. Döngü (loop) seçeneği var. Sesler cihazda (IndexedDB) saklanır.
- **Pad modu**: 16 pad. Her pada davul sesi, kendi sesin veya bir enstrüman notası atanabilir. Her pad tek vuruş ya da basılı tutunca çalma şeklinde ayarlanabilir.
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
