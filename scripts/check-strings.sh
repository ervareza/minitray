#!/bin/bash
# Fails when an L("…") key in the app has no Indonesian translation.
set -euo pipefail
cd "$(dirname "$0")/.."

for file in Resources/*.lproj/Localizable.strings; do
  plutil -lint -s "$file"
done

missing=0
while IFS= read -r key; do
  if ! grep -qF "\"$key\" =" Resources/id.lproj/Localizable.strings; then
    echo "missing id translation: $key"
    missing=1
  fi
done < <(grep -rhoE 'L\("[^"]+"\)' Sources/MiniTray | sed -E 's/^L\("(.*)"\)$/\1/' | sort -u)
exit $missing
