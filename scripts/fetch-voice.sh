#!/usr/bin/env bash
# Scarica le librerie e la voce neurale "Paola" usate da Pulse, con verifica dei checksum.
# Non sono nel repository: hanno licenze proprie (sherpa-onnx Apache-2.0, onnxruntime MIT,
# espeak-ng GPL-3.0, voce Paola con dataset CC0). Eseguire una volta prima di aprire Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fetch() { # url sha256 output
  curl -fsSL --retry 3 -o "$3" "$1"
  echo "$2  $3" | shasum -a 256 -c -
}

mkdir -p Vendor
fetch https://github.com/k2-fsa/sherpa-onnx/releases/download/xcframework/sherpa-onnx-v1.13.8-ios-static.xcframework.zip \
  6b8e769cb153343270fdccbe92e3b3db0d1c421d67fa0989ab01fdf5b2fcf2de "$TMP/sherpa.zip"
fetch https://github.com/csukuangfj/onnxruntime-libs/releases/download/v1.28.2/onnxruntime-ios-static-xcframework-1.28.2.xcframework.zip \
  2c2299acbb461d26d4bac4bc85985d40e7c7177ed6072703ae0846d88b0b4599 "$TMP/ort.zip"
rm -rf Vendor/sherpa-onnx.xcframework Vendor/onnxruntime.xcframework
unzip -q "$TMP/sherpa.zip" -d Vendor
unzip -q "$TMP/ort.zip" -d Vendor

fetch https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-it_IT-paola-medium.tar.bz2 \
  7541f75778afa164e44e34baaef63befad7698595df26a95ca944b63ef1a16b4 "$TMP/paola.tar.bz2"
tar xjf "$TMP/paola.tar.bz2" -C "$TMP"
SRC="$TMP/vits-piper-it_IT-paola-medium"
B=Pulse224/PaolaVoice.bundle
rm -rf "$B" && mkdir -p "$B/espeak-ng-data"
cp "$SRC/it_IT-paola-medium.onnx" "$SRC/it_IT-paola-medium.onnx.json" "$SRC/tokens.txt" "$SRC/MODEL_CARD" "$B/"
# Solo i dati di pronuncia dell'italiano.
(cd "$SRC/espeak-ng-data" && cp -R lang voices phondata phondata-manifest phonindex phontab intonations it_dict "$OLDPWD/$B/espeak-ng-data/")
cp scripts/PaolaVoice-README.txt "$B/README.txt" 2>/dev/null || true
echo "Voce Paola pronta in $B"
