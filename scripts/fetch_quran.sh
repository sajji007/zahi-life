#!/usr/bin/env bash
# Downloads the Quran text (Uthmani script, Arabic only) from the Tanzil
# Project, unchanged, into apps/mobile/assets/quran/quran-uthmani.txt.
# Tanzil's terms allow verbatim copies with attribution and a link to
# tanzil.net; the file keeps Tanzil's own copyright/terms lines at its end.
# The app's test (test/quran/quran_text_test.dart) checks the structure and a
# pinned SHA-256 so a changed or damaged file fails the build.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
out="$here/apps/mobile/assets/quran/quran-uthmani.txt"
url='https://tanzil.net/pub/download/index.php?quranType=uthmani&outType=txt-2&agree=true'
tmp="$(mktemp)"
curl -fsSL --retry 3 --retry-delay 5 -A 'zahi-life-ci' -o "$tmp" "$url"
lines=$(grep -c '^[0-9]\+|[0-9]\+|' "$tmp" || true)
if [ "$lines" != "6236" ]; then
  echo "Unexpected Tanzil file: $lines verse lines" >&2
  head -c 600 "$tmp" >&2 || true
  exit 1
fi
mv "$tmp" "$out"
echo "Saved $out"
sha256sum "$out"
grep '^#' "$out" | head -20 || true
echo "verse lines sha256:"
grep -v '^#' "$out" | grep -v '^$' | sha256sum
