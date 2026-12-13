#!/usr/bin/env bash
# Uygulamayı simülatörde açar, ekran görüntüsü alır ve küçültülmüş JPEG'i
# base64 parçaları halinde "notice" notlarına yazar (CI çıktısından okunabilsin diye).
set -euo pipefail
APP="$1"
BUNDLE=com.tahaknd.midiklavye
pick() { xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
for rt in sorted(d, reverse=True):
    if 'iOS' not in rt: continue
    for dev in d[rt]:
        if dev['name'].startswith('$1'): print(dev['udid']); sys.exit()
"; }
shoot() {  # cihaz, ad, argümanlar...
  local dev="$1" name="$2"; shift 2
  xcrun simctl terminate "$dev" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl launch "$dev" "$BUNDLE" "$@" >/dev/null
  sleep 7
  xcrun simctl io "$dev" screenshot "/tmp/$name.png" >/dev/null 2>&1
  sips -Z 1000 -s format jpeg -s formatOptions 45 "/tmp/$name.png" --out "/tmp/$name.jpg" >/dev/null
  local b64; b64=$(base64 -i "/tmp/$name.jpg" | tr -d '\n')
  local total=$(( (${#b64} + 59999) / 60000 ))
  for ((i = 0; i < total; i++)); do
    echo "::notice title=shot:$name:$((i + 1))/$total::${b64:$((i * 60000)):60000}"
  done
}
IPAD=$(pick "iPad Pro")
IPHONE=$(pick "iPhone 16 Pro")
for dev in "$IPAD" "$IPHONE"; do
  xcrun simctl boot "$dev" || true
  xcrun simctl bootstatus "$dev" -b >/dev/null
  xcrun simctl status_bar "$dev" override --time 9:41 >/dev/null 2>&1 || true
  xcrun simctl install "$dev" "$APP"
done
shoot "$IPAD" ipad-keys -uiMode keys -uiPressNotes 60,64,67 -uiSustain YES -uiMod 0.4
shoot "$IPAD" ipad-pads-rubber -uiMode pads -uiPadStyle rubber -uiPressPads 0,5
shoot "$IPAD" ipad-pads-grid-8x8 -uiMode pads -uiPadStyle grid -uiPadLayout eightByEight -uiPressPads 3,20,45
shoot "$IPHONE" iphone-keys-tr -AppleLanguages "(tr)" -uiMode keys -uiPressNotes 62
shoot "$IPHONE" iphone-pads-neon-ja -AppleLanguages "(ja)" -uiMode pads -uiPadStyle neon -uiPressPads 1
