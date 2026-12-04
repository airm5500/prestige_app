#!/bin/bash
# Choix de Xcode sur un exécuteur macOS de GitHub (ci.yml, testflight.yml) — 3.20.0.
# Apple (avertissement ITMS-90725) : à partir d'avril 2027, les envois à App Store Connect / TestFlight devront être
# construits avec le SDK iOS 27 (Xcode 27). On prend donc le Xcode STABLE le plus récent >= 27 ; s'il n'y en a pas
# sur la machine, le plus récent >= 26 (encore accepté par Apple jusqu'en avril 2027) avec un AVERTISSEMENT, sans
# bloquer ; aucun Xcode >= 26 : erreur (Apple refuse les envois faits avec un SDK plus ancien).
# Les bêtas et versions candidates (« beta », « RC », « Release_Candidate ») sont ignorées.
# Écrit la version retenue dans $GITHUB_STEP_SUMMARY et $GITHUB_OUTPUT (xcode=<version>) quand ils existent.
set -euo pipefail

stables=$(ls -d /Applications/Xcode_[0-9]*.app 2>/dev/null | grep -viE 'beta|_rc|release_candidate' || true)
version_de() { basename "$1" .app | sed 's/^Xcode_//'; }
majeure_de() { version_de "$1" | cut -d. -f1; }

choisir() { # $1 : version majeure minimale
  local x
  for x in $(printf '%s\n' $stables | sort -V -r); do
    if [ "$(majeure_de "$x")" -ge "$1" ] 2>/dev/null; then echo "$x"; return; fi
  done
}

echo "Xcode présents :"; ls -d /Applications/Xcode*.app 2>/dev/null || true
xcode=$(choisir 27)
if [ -z "$xcode" ]; then
  xcode=$(choisir 26)
  if [ -z "$xcode" ]; then
    echo "::error title=Xcode::aucun Xcode 26 (ou plus) stable sur cette machine : Apple refuse les envois faits avec un SDK plus ancien."
    exit 1
  fi
  echo "::warning title=Xcode 27 absent::$(basename "$xcode") retenu (SDK iOS 26) : accepté par Apple jusqu'en avril 2027 seulement (ITMS-90725). Passer à une image macOS qui contient Xcode 27."
fi
sudo xcode-select -s "$xcode/Contents/Developer"
# Sorties lues EN ENTIER avant tout filtrage : xcodebuild s'arrête (exit 134) si on lui ferme le tube (head).
infos=$(xcodebuild -version)
echo "$infos"
sdks=$(xcodebuild -showsdks 2>/dev/null || true)
sdk=$(printf '%s\n' "$sdks" | grep -oE 'iphoneos[0-9.]+' | sort -V | tail -1 || true)
version=$(printf '%s\n' "$infos" | sed -n '1s/^Xcode //p')
echo "::notice title=Xcode retenu::Xcode $version ($(basename "$xcode")), SDK ${sdk:-inconnu}, macOS $(sw_vers -productVersion 2>/dev/null || echo '?')"
if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "xcode=$version" >> "$GITHUB_OUTPUT"; fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "Xcode retenu : **$version** ($(basename "$xcode")), SDK ${sdk:-inconnu}" >> "$GITHUB_STEP_SUMMARY"; fi
