#!/bin/bash
# Q Lab – installerer appen på din iPhone og slår automatisk fornyelse til.
cd "$(dirname "$0")" || exit 1
HERE="$(pwd)"
pause() { echo; read -n 1 -s -r -p "Tryk på en tast for at lukke vinduet …"; echo; }
clear
echo "Q Lab – installation"
echo "--------------------"

# Find Xcode, også hvis Mac'en står til "Command Line Tools"
if ! /usr/bin/xcode-select -p 2>/dev/null | grep -q "\.app/"; then
  for x in /Applications/Xcode.app /Applications/Xcode-beta.app "$HOME/Applications/Xcode.app"; do
    [ -d "$x/Contents/Developer" ] && { export DEVELOPER_DIR="$x/Contents/Developer"; break; }
  done
fi
if [ -z "${DEVELOPER_DIR:-}" ] && ! /usr/bin/xcode-select -p 2>/dev/null | grep -q "\.app/"; then
  echo "✗ Jeg kan ikke finde Xcode i Programmer. Installér Xcode fra App Store og kør mig igen."; pause; exit 1
fi

OUT=$(xcodebuild -version 2>&1)
if echo "$OUT" | grep -qi "license"; then
  echo "Xcodes licens skal godkendes. Skriv din Mac-adgangskode (der vises ingen tegn, mens du skriver):"
  sudo "${DEVELOPER_DIR:-$(xcode-select -p)}/usr/bin/xcodebuild" -license accept || { pause; exit 1; }
  OUT=$(xcodebuild -version 2>&1)
fi
if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
  echo "Xcode skal lige gøre sig klar første gang. Skriv din Mac-adgangskode, hvis den spørger:"
  sudo "${DEVELOPER_DIR:-$(xcode-select -p)}/usr/bin/xcodebuild" -runFirstLaunch || { pause; exit 1; }
  OUT=$(xcodebuild -version 2>&1)
fi
if ! echo "$OUT" | grep -q "^Xcode "; then
  echo "✗ Xcode svarer ikke som forventet:"; echo "$OUT" | head -5; pause; exit 1
fi
echo "✓ $(echo "$OUT" | head -1)"

SUPPORT="$HOME/Library/Application Support/QLab"
mkdir -p "$SUPPORT/src"
cp "$HERE/App/Mac/common.sh" "$HERE/App/Mac/renew.sh" "$SUPPORT/"
chmod +x "$SUPPORT/renew.sh"
rsync -a --delete --exclude Mac --exclude build "$HERE/App/" "$SUPPORT/src/"
source "$SUPPORT/common.sh"

TEAM=$(find_team)
if [ -z "$TEAM" ]; then
  team_diagnose "$HERE/diagnose.txt"
  echo "✗ Jeg kan ikke finde dit Apple ID i Xcode."
  echo "  Åbn Xcode → Settings → Accounts og log ind med dit Apple ID."
  echo "  Står du allerede dér: åbn App/QLab.xcodeproj, klik QLab → Signing & Capabilities,"
  echo "  og vælg dit navn (Personal Team) under Team. Luk Xcode og kør mig igen."
  pause; exit 1
fi
echo "✓ Apple-team: $TEAM"

UDID=""
LINE=$(find_iphone reachable)
if [ -z "$LINE" ]; then
  echo "✗ Jeg kan ikke finde din iPhone."
  echo "  Sæt den i Mac'en med kabel, lås den op og tryk 'Stol på'."
  echo "  Har den lige genstartet for Udviklertilstand: lås den op og tryk 'Slå til' først."
  echo "  Kør mig så igen."
  pause; exit 1
fi
UDID=$(echo "$LINE" | cut -f1); DEVID=$(echo "$LINE" | cut -f2); NAME=$(echo "$LINE" | cut -f3)
echo "✓ iPhone: $NAME"
printf 'TEAM=%q\nUDID=%q\nDEVID=%q\n' "$TEAM" "$UDID" "$DEVID" > "$SUPPORT/config"

echo
echo "Bygger Q Lab … (første gang tager det et par minutter)"
echo "Hvis Mac'en spørger om adgang til din nøglering: skriv din Mac-adgangskode og vælg 'Tillad altid'."
fresh_profiles
if ! build_app "id=$UDID" && grep -qiE "is not installed|download and install the platform" "$SUPPORT/build.log"; then
  echo "Xcode mangler iOS-delen. Henter den nu (flere GB – det kan tage lidt tid) …"
  xcodebuild -downloadPlatform iOS
  build_app "id=$UDID"
fi
if [ ! -d "$APP" ] || grep -q "BUILD FAILED" "$SUPPORT/build.log"; then
  echo "✗ Bygningen fejlede:"
  grep -E "error:" "$SUPPORT/build.log" | sort -u | head -20
  grep -q "error:" "$SUPPORT/build.log" || tail -15 "$SUPPORT/build.log"
  if grep -qiE "is not installed|platform.*not.*(installed|found)|Unable to find a destination" "$SUPPORT/build.log"; then
    echo "  → Åbn Xcode → Settings → Components og hent iOS. Kør mig så igen."
  fi
  if grep -qiE "Developer Mode" "$SUPPORT/build.log"; then
    echo "  → Slå Udviklertilstand til på iPhonen (Indstillinger → Anonymitet og sikkerhed)."
  fi
  echo "  Hele loggen: $SUPPORT/build.log"
  pause; exit 1
fi
date +%s > "$SUPPORT/last-build"
echo "✓ Bygget"
echo "Lægger Q Lab på $NAME …"
if ! install_app; then
  echo "✗ Kunne ikke lægge appen på iPhonen. Sørg for at den er låst op, stadig forbundet,"
  echo "  og at Udviklertilstand er slået til. Prøv så igen."
  tail -5 "$SUPPORT/build.log"
  pause; exit 1
fi
date +%s > "$SUPPORT/last-success"
rm -f "$SUPPORT/paused"
write_agent
echo "✓ Q Lab er installeret, og automatisk fornyelse er slået til (hver 2. dag, usynligt)."
echo
echo "Første gang på iPhonen:"
echo "  1. Indstillinger → Generelt → VPN og enhedsadministration → dit Apple ID → Stol på"
echo "  2. Åbn Q Lab → Profil → 'Gendan backup' og vælg backup-filen fra den gamle Q Lab"
pause
