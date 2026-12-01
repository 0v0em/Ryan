#!/usr/bin/env bash
set -euo pipefail

output=${1:?Provide the Android build output directory}
mkdir -p "$(dirname "$output")"
staging=$(mktemp -d "${output}.XXXXXX")
trap 'rm -rf -- "$staging"' EXIT
voice="$staging/assets/voices"
mkdir -p "$voice"

fetch() {
  local url=$1 destination=$2 digest=$3
  curl --fail --silent --show-error --location --retry 3 \
    --connect-timeout 20 --max-time 240 "$url" -o "$destination"
  printf '%s  %s\n' "$digest" "$destination" | sha256sum --check --status
}

releases=https://github.com/k2-fsa/sherpa-onnx/releases/download
model=sherpa-onnx-zipvoice-distill-int8-zh-en-emilia
fetch "$releases/v2.0.3/sherpa-onnx-static-link-onnxruntime-2.0.3.aar" \
  "$staging/sherpa-onnx.aar" 7744a3a8f08f017d59c2d8ed8d9b700345561f5abe9f4e06dc6eaef3a0b977b4
fetch "$releases/tts-models/$model.tar.bz2" \
  "$staging/model.tar.bz2" 77219c8b40f4ee8d73a7f902305ff6c1128ef9b54461c41b4ca6ed890b6c2803
tar -xjf "$staging/model.tar.bz2" -C "$voice" --strip-components=1 \
  "$model/encoder.int8.onnx" "$model/decoder.int8.onnx" \
  "$model/lexicon.txt" "$model/tokens.txt"
fetch "$releases/vocoder-models/vocos_24khz.onnx" \
  "$voice/vocos_24khz.onnx" bcb3b970e384161c4d634f0bb9e999ff1c471b34c9bc0b1049a5014065ed3cc0
fetch "$releases/tts-models/lexicon-en-us.txt" \
  "$voice/lexicon-en-us.txt" 8b67ae549a465eee78f92ecb74644ad90c3c58ce65f19c68baf85878a10ef73a
cp "$(dirname "$0")/bundled_voice_notice.txt" "$voice/NOTICE.txt"
rm -- "$staging/model.tar.bz2"
mkdir -p "$output"
mv -f -- "$staging/sherpa-onnx.aar" "$output/"
mkdir -p "$output/assets"
rm -rf -- "$output/assets/voices"
mv -- "$voice" "$output/assets/"
