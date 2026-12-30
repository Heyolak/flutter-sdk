#!/bin/sh
# Copies the native SDKs, at the versions below, into this package, which ships them as source.
# Never edit a copy: change ios-sdk or android-sdk, release it, then raise the version here.
# To try a change before its release: IOS_SDK=../ios ANDROID_SDK=../android ./scripts/sync-native.sh
set -eu
cd "$(dirname "$0")/.."

ios_version=0.1.0
android_version=0.1.0

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Downloads a release of a repository and prints its folder.
release() {
  curl -fsSL "https://github.com/heyolak/$1/archive/refs/tags/$2.tar.gz" -o "$tmp/$1.tar.gz"
  tar -xzf "$tmp/$1.tar.gz" -C "$tmp"
  echo "$tmp/$1-$2"
}

copy() {
  rm -rf "$2"
  mkdir -p "$(dirname "$2")"
  cp -R "$1" "$2"
}

ios=${IOS_SDK:-$(release ios-sdk "$ios_version")}
android=${ANDROID_SDK:-$(release android-sdk "$android_version")}

copy "$ios/Sources/Heyolak" ios/heyolak_flutter/Sources/Heyolak
copy "$android/heyolak/src/main/kotlin/app/heyolak/sdk" android/src/main/kotlin/app/heyolak/sdk
echo "Native sources copied."
