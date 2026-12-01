#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if (( $# != 2 )) || [[ ! "$1" =~ ^[1-9][0-9]*$ ]]; then
  echo 'Usage: bash tool/build_fork_android.sh BUILD_NUMBER TARGET_PLATFORMS' >&2
  exit 2
fi
if [[ ! -s android/key.properties && "${RYAN_UNSIGNED_CI_BUILD:-}" != 'true' ]]; then
  echo 'Configure the fork Android signing key in android/key.properties first.' >&2
  exit 1
fi

build_number=$1
target_platforms=$2
version_name=1.0

if [[ ! -e lib/secrets/fallback.dart ]]; then
  mkdir -p lib/secrets
  printf "const String siliconflowFallbackKey = '';\n" > lib/secrets/fallback.dart
fi

export ORG_GRADLE_PROJECT_ryanForkBuild=true
flutter build apk --release \
  --build-name "$version_name" \
  --build-number "$build_number" \
  --target-platform "$target_platforms" \
  --dart-define=RYAN_APP_NAME=Ryan \
  --dart-define=RYAN_ANDROID_RELEASES_URL=https://ryan-android-10019-download.glassytapioca.chatgpt.site

python3 tool/verify_android_apk.py build/app/outputs/flutter-apk/app-release.apk "$target_platforms"
