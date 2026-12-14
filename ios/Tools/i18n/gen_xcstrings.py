"""String Catalog üretici.
Kullanım:  python3 ios/Tools/i18n/gen_xcstrings.py
Koddaki metinleri bulur (extract.py), translations.py'deki çevirilerle
MIDIKlavye/Resources/Localizable.xcstrings ve InfoPlist.xcstrings dosyalarını yazar.
Yeni bir metin eklediğinizde çevirisini translations.py'ye ekleyip betiği yeniden çalıştırın."""
import json, os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(HERE, '..', '..', 'MIDIKlavye')
sys.path.insert(0, HERE)
from translations import T, LANGS
import glob
# Ek diller: extra/<dil>.json  {İngilizce metin: çeviri}; "__NS..." anahtarları Info.plist izin metinleri
EXTRA = {os.path.basename(f)[:-5]: json.load(open(f)) for f in sorted(glob.glob(os.path.join(HERE, 'extra', '*.json')))}
os.chdir(APP)
out = subprocess.run([sys.executable, os.path.join(HERE, 'extract.py')], capture_output=True, text=True).stdout
keys = set(eval(l) for l in out.splitlines() if l.strip())
keys = {k for k in keys if '\\(' not in k}
keys.add('Could not read: %@')
NO_TRANSLATE = {'KLAVYE','MIDI','SUS','808 Kick','808 Snare','MIDI Klavye','gearshape.fill','tray.full.fill','·','REC','BPM','minus','plus','M','arrow.uturn.backward','trash','MIDI KLAVYE','TAP'}
missing = sorted(k for k in keys if k not in T and k not in NO_TRANSLATE)
unused = sorted(k for k in T if k not in keys)
print('missing:', missing); print('unused:', unused)
if missing: sys.exit('Eksik çeviriler var: ' + ', '.join(missing))
strings = {}
for k in sorted(keys | set(T)):
    if k in NO_TRANSLATE:
        strings[k] = {"shouldTranslate": False}; continue
    vals = T.get(k)
    if not vals: continue
    assert len(vals) == len(LANGS), k
    loc = {}
    for lang, v in zip(LANGS, vals):
        assert v.count('%') == k.count('%'), (k, lang, v)
        loc[lang] = {"stringUnit": {"state": "translated", "value": v}}
    for lang, d in EXTRA.items():
        v = d.get(k)
        assert v, (k, lang)
        assert v.count('%') == k.count('%'), (k, lang, v)
        loc[lang] = {"stringUnit": {"state": "translated", "value": v}}
    strings[k] = {"localizations": loc}
cat = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
json.dump(cat, open('Resources/Localizable.xcstrings','w'), ensure_ascii=False, indent=2)

# Info.plist metinleri
mic = ["Kendi seslerinizi kaydetmek için mikrofon kullanılır.", "Das Mikrofon wird verwendet, um eigene Sounds aufzunehmen.", "El micrófono se usa para grabar tus propios sonidos.", "Le micro sert à enregistrer vos propres sons.", "Il microfono serve per registrare i tuoi suoni.", "O microfone é usado para gravar seus próprios sons.", "Микрофон используется для записи собственных звуков.", "自分のサウンドを録音するためにマイクを使用します。", "직접 사운드를 녹음하기 위해 마이크를 사용합니다.", "麦克风用于录制你自己的声音。"]
bt = ["Bluetooth MIDI klavye ve kontrolcülere bağlanmak için kullanılır.", "Wird verwendet, um Bluetooth-MIDI-Keyboards und -Controller zu verbinden.", "Se usa para conectar teclados y controladores MIDI Bluetooth.", "Sert à connecter des claviers et contrôleurs MIDI Bluetooth.", "Serve per collegare tastiere e controller MIDI Bluetooth.", "Usado para conectar teclados e controladores MIDI Bluetooth.", "Используется для подключения Bluetooth MIDI-клавиатур и контроллеров.", "Bluetooth MIDIキーボードやコントローラに接続するために使用します。", "Bluetooth MIDI 키보드와 컨트롤러를 연결하는 데 사용합니다.", "用于连接蓝牙 MIDI 键盘和控制器。"]
photos = ["Performans videolarını Fotoğraflar'a kaydetmek için kullanılır.", "Wird verwendet, um deine Performance-Videos in Fotos zu sichern.", "Se usa para guardar tus vídeos en Fotos.", "Sert à enregistrer vos vidéos dans Photos.", "Serve per salvare i tuoi video in Foto.", "Usado para salvar seus vídeos no app Fotos.", "Используется для сохранения видео выступлений в «Фото».", "演奏ビデオを写真に保存するために使用します。", "연주 영상을 사진 앱에 저장하는 데 사용합니다.", "用于将你的演奏视频保存到“照片”。"]
def entry(key, en, vals):
    loc = {"en": {"stringUnit": {"state": "translated", "value": en}}}
    for lang, v in zip(LANGS, vals): loc[lang] = {"stringUnit": {"state": "translated", "value": v}}
    for lang, d in EXTRA.items(): loc[lang] = {"stringUnit": {"state": "translated", "value": d['__' + key]}}
    return {"localizations": loc}
info = {"sourceLanguage": "en", "version": "1.0", "strings": {
    "NSMicrophoneUsageDescription": entry("NSMicrophoneUsageDescription", "The microphone is used to record your own sounds.", mic),
    "NSPhotoLibraryAddUsageDescription": entry("NSPhotoLibraryAddUsageDescription", "Used to save your performance videos to Photos.", photos),
    "NSBluetoothAlwaysUsageDescription": entry("NSBluetoothAlwaysUsageDescription", "Used to connect Bluetooth MIDI keyboards and controllers.", bt),
    "CFBundleDisplayName": {"shouldTranslate": False},
}}
json.dump(info, open('Resources/InfoPlist.xcstrings','w'), ensure_ascii=False, indent=2)
print('keys:', len(strings))
