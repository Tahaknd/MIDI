#!/usr/bin/env bash
# Tek bir ekran görüntüsü alır: simülatörde uygulamayı açar, görüntüyü küçültür ve
# base64 parçaları halinde "notice" notlarına yazar (GitHub not başına 4096 karakter,
# adım başına 10 not sınırı var; bu yüzden en fazla 10 x 4000 karakter).
# Kullanım: screenshot.sh APP CIHAZ_ADI_ONEKI AD [uygulama argümanları...]
set -euo pipefail
APP="$1"; DEVICE="$2"; NAME="$3"; shift 3
BUNDLE=com.tahaknd.midiklavye
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
for rt in sorted(d, reverse=True):
    if 'iOS' not in rt: continue
    for dev in d[rt]:
        if dev['name'].startswith(sys.argv[1]): print(dev['udid']); sys.exit()
" "$DEVICE")
echo "Device: $DEVICE -> $UDID"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time 9:41 >/dev/null 2>&1 || true
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" "$BUNDLE" "$@"
sleep 10
xcrun simctl io "$UDID" screenshot /tmp/shot.png
for spec in "1400 60" "1200 50" "1000 45" "900 40" "800 35" "700 30" "600 25"; do
  set -- $spec
  sips -Z "$1" -s format jpeg -s formatOptions "$2" /tmp/shot.png --out /tmp/shot.jpg >/dev/null
  b64=$(base64 -i /tmp/shot.jpg | tr -d '\n')
  [ ${#b64} -le 40000 ] && break
done
echo "jpeg: size=$1 q=$2 chars=${#b64}"
total=$(( (${#b64} + 3999) / 4000 ))
for ((i = 0; i < total; i++)); do
  echo "::notice title=shot:$NAME:$((i + 1))/$total::${b64:$((i * 4000)):4000}"
done
