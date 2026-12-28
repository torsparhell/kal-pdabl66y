#!/bin/bash
# Lager React Native-biblioteket Hjem-appen lenker til: hjem-rn/artifacts/HjemRNPakke-release (Tor 28.12.2026).
# Kjøres før hvert bygg av hjem-ios. Uendret kode hentes ferdig fra ~/Library/Caches/hjem-rn.
# CocoaPods på MacBooken ligger i ~/.cocoapods-env (slett mappa for å fjerne det): systemets Ruby er for gammel.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-$(ls -d /Applications/Xcode*.app | grep -vi beta | sort -V | tail -1)/Contents/Developer}"

# Motoren: det som ikke kan endres over nett. Kode som hentes, må være laget for samme motor.
# Bare pakkene med innebygd kode teller (publiser/motor.py), så en ren JavaScript-pakke kan sendes over nett.
MOTOR=$(python3 publiser/motor.py)
ALT=$( { echo "$MOTOR"; xcodebuild -version; git ls-files -s . ; } | shasum -a 256 | cut -c1-16)
LAGER="$HOME/Library/Caches/hjem-rn"; FERDIG="$LAGER/$ALT"; UT="artifacts/HjemRNPakke-release"

if [ ! -f "$FERDIG/Package.swift" ]; then
  MILJO="$HOME/.cocoapods-env"
  if [ -x "$MILJO/gems/bin/pod" ]; then
    export GEM_HOME="$MILJO/gems" PATH="$MILJO/gems/bin:$MILJO/bin:$PATH"
  elif ! command -v pod >/dev/null; then
    T=$(mktemp -d)
    (cd "$T" && curl -fsSL https://micro.mamba.pm/api/micromamba/osx-arm64/latest | tar -xj bin/micromamba)
    MAMBA_ROOT_PREFIX="$T/mamba" "$T/bin/micromamba" create -y -p "$MILJO" -c conda-forge "ruby=3.3" make pkg-config libffi yaml
    mkdir -p "$MILJO/gems/bin"; ln -sf "$MILJO/bin/ruby" "$MILJO/gems/bin/ruby"
    PATH="$MILJO/bin:$PATH" GEM_HOME="$MILJO/gems" gem install --no-document --bindir "$MILJO/gems/bin" cocoapods -v 1.17.0
    export GEM_HOME="$MILJO/gems" PATH="$MILJO/gems/bin:$MILJO/bin:$PATH"
    rm -rf "$T"
  fi
  pod --version
  if ! command -v node >/dev/null; then
    NODE=$(ls -d "${RUNNER_TOOL_CACHE:-/nei}"/node/22*/arm64/bin 2>/dev/null | sort -V | tail -1 || true)
    [ -n "$NODE" ] || { echo "::error::Node mangler på byggemaskinen (hjem-rn/skript/bygg.sh)"; exit 1; }
    export PATH="$NODE:$PATH"
  fi
  npm ci --no-audit --no-fund
  rm -rf ios artifacts
  npx expo prebuild --platform ios --clean
  python3 skript/tilpass.py "$MOTOR"
  npx expo-brownfield build:ios --release --package HjemRNPakke
  mkdir -p "$LAGER"
  # De tre nyeste beholdes
  ls -dt "$LAGER"/*/ 2>/dev/null | tail -n +3 | xargs -I{} rm -rf "{}" || true
  rm -rf "$FERDIG.ny$$" "$FERDIG"; cp -R "$UT" "$FERDIG.ny$$"; mv "$FERDIG.ny$$" "$FERDIG"
else
  rm -rf "$UT"; mkdir -p artifacts; cp -R "$FERDIG" "$UT"
fi
echo "React Native-biblioteket er klart (motor $MOTOR)"; cat "$UT/Package.swift" | head -20
