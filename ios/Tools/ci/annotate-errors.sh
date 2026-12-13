#!/usr/bin/env bash
# xcodebuild çıktısındaki derleme hatalarını GitHub notlarına (annotation) çevirir.
log="$1"
esc() { local s="$1"; s="${s//'%'/'%25'}"; s="${s//$'\r'/}"; printf '%s' "$s"; }
grep -E ": (error|fatal error): " "$log" | sed -E 's#^.*/ios/##' | sort -u > errors.txt || true
if [ -s errors.txt ]; then
  n=0; batch=""
  while IFS= read -r line; do
    batch+="$(esc "$line")%0A"; n=$((n + 1))
    if (( n % 6 == 0 )); then echo "::error title=Swift errors::$batch"; batch=""; fi
  done < errors.txt
  [ -n "$batch" ] && echo "::error title=Swift errors::$batch"
elif ! grep -q "BUILD SUCCEEDED" "$log"; then
  echo "::error title=Build log tail::$(tail -40 "$log" | while IFS= read -r l; do printf '%s%%0A' "$(esc "$l")"; done)"
fi
