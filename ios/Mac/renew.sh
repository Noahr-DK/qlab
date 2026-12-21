#!/bin/bash
# Fornyer Q Lab på din iPhone – usynligt, uden vinduer og beskeder.
# launchd starter scriptet én gang i timen, men det gør kun noget, når:
#   • der er gået mindst 44 timer siden sidste fornyelse (≈ hver 2. dag), og
#   • klokken er mellem 17 og 07 – medmindre appen kun har 3 dage tilbage.
# Alt skrives i renew.log. "renew.sh now" fornyer med det samme.
source "$HOME/Library/Application Support/QLab/common.sh"
NOW_ARG="${1:-}"
say() { [ "$NOW_ARG" = "now" ] && echo "$*"; }

if [ -f "$SUPPORT/renew.log" ]; then tail -n 300 "$SUPPORT/renew.log" > "$SUPPORT/renew.tmp" && mv "$SUPPORT/renew.tmp" "$SUPPORT/renew.log"; fi

if [ "$NOW_ARG" != "now" ]; then
  [ -f "$SUPPORT/paused" ] && exit 0
  LAST=$(cat "$SUPPORT/last-success" 2>/dev/null || echo 0)
  AGE=$(( $(date +%s) - LAST ))
  [ $AGE -lt 158400 ] && exit 0                       # under 44 timer
  HOUR=$((10#$(date +%H)))
  if [ $AGE -lt 345600 ] && [ $HOUR -ge 7 ] && [ $HOUR -lt 17 ]; then exit 0; fi   # dagtimer, og under 4 dage
fi

# Kun én ad gangen (en lås ældre end 2 timer er efterladt og fjernes)
if [ -d "$SUPPORT/lock" ] && [ -n "$(find "$SUPPORT/lock" -maxdepth 0 -mmin +120 2>/dev/null)" ]; then rmdir "$SUPPORT/lock"; fi
mkdir "$SUPPORT/lock" 2>/dev/null || { say "En fornyelse kører allerede."; exit 0; }
trap 'rmdir "$SUPPORT/lock" 2>/dev/null' EXIT

if [ -z "${TEAM:-}" ] || [ -z "${UDID:-}" ]; then log "Mangler opsætning – kør 'Installer Q Lab' først."; say "Kør 'Installer Q Lab' først."; exit 1; fi

LINE=$(find_iphone reachable)
if [ -z "$LINE" ]; then
  [ "$NOW_ARG" = "now" ] || log "iPhonen kan ikke nås (ikke på samme Wi-Fi?). Prøver igen om en time."
  say "Din iPhone kan ikke nås. Sørg for at den er tændt, låst op og på samme Wi-Fi som Mac'en – eller sæt kablet i."
  exit 0
fi
DEVID=$(echo "$LINE" | cut -f2)

# Byg kun, hvis der ikke allerede ligger en frisk bygning (fx hvis kun overførslen fejlede sidst)
BUILT=$(cat "$SUPPORT/last-build" 2>/dev/null || echo 0)
if [ "$NOW_ARG" = "now" ] || [ ! -d "$APP" ] || [ $(( $(date +%s) - BUILT )) -gt 72000 ]; then
  say "Bygger … (et minut eller to)"
  fresh_profiles
  if ! build_app; then
    log "Bygning fejlede – se build.log."
    say "Bygningen fejlede:"; [ "$NOW_ARG" = "now" ] && grep -E "error:" "$SUPPORT/build.log" | sort -u | head -15
    exit 1
  fi
  date +%s > "$SUPPORT/last-build"
fi

say "Lægger Q Lab på iPhonen …"
if ! install_app; then
  log "Kunne ikke lægge appen på iPhonen (låst eller væk fra Wi-Fi?). Prøver igen om en time."
  say "Appen kunne ikke lægges over. Lås iPhonen op og prøv igen."
  exit 0
fi
date +%s > "$SUPPORT/last-success"
log "Q Lab er fornyet (gyldig 7 dage)."
say "✓ Q Lab er fornyet og gyldig i 7 dage."
exit 0
