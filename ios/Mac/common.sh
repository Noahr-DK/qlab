#!/bin/bash
# Fælles indstillinger for Q Labs Mac-scripts.
SUPPORT="$HOME/Library/Application Support/QLab"
SRC="$SUPPORT/src"
DD="$SUPPORT/DerivedData"
LABEL="dk.noahbr.qlab.renew"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
APP="$DD/Build/Products/Release-iphoneos/QLab.app"
BUNDLE="dk.noahbr.qlab"
mkdir -p "$SUPPORT"
[ -f "$SUPPORT/config" ] && source "$SUPPORT/config"

# Brug Xcode, selv hvis kun "Command Line Tools" er valgt (kræver ingen adgangskode).
if ! /usr/bin/xcode-select -p 2>/dev/null | grep -q "\.app/"; then
  for x in /Applications/Xcode.app /Applications/Xcode-beta.app; do
    [ -d "$x/Contents/Developer" ] && { export DEVELOPER_DIR="$x/Contents/Developer"; break; }
  done
fi

log() { echo "$(date '+%Y-%m-%d %H:%M:%S')  $*" >> "$SUPPORT/renew.log"; }

# Finder din iPhone. Skriver "UDID<TAB>ID<TAB>NAVN" eller ingenting.
# Med "reachable" tæller kun en iPhone, der kan nås lige nu (kabel eller Wi-Fi).
find_iphone() {
  local mode="${1:-}" json="$SUPPORT/devices.json"
  rm -f "$json"
  xcrun devicectl list devices --json-output "$json" >/dev/null 2>&1 || return 0
  /usr/bin/python3 - "$json" "${UDID:-}" "$mode" <<'PY'
import json, re, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
want, mode = sys.argv[2], sys.argv[3]
found = []
for x in d.get("result", {}).get("devices", []):
    hp = x.get("hardwareProperties") or {}
    dp = x.get("deviceProperties") or {}
    cp = x.get("connectionProperties") or {}
    udid = hp.get("udid", "") or ""
    # kun en rigtig iPhone – ingen simulatorer
    if hp.get("platform") != "iOS" or hp.get("reality") != "physical":
        continue
    if re.match(r"^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$", udid):
        continue
    if "simulator" in json.dumps(x).lower():
        continue
    if hp.get("deviceType") not in (None, "iPhone"):
        continue
    if mode == "reachable" and cp.get("tunnelState") == "unavailable":
        continue
    found.append((hp.get("udid", ""), x.get("identifier", ""), dp.get("name", "iPhone")))
for f in found:
    if want and f[0] == want:
        print("\t".join(f)); sys.exit(0)
if found and not want:
    print("\t".join(found[0]))
PY
}

# Finder dit Apple-team (gratis Personal Team) fra Xcode.
find_team() {
  [ -s "$SUPPORT/team.txt" ] && { head -1 "$SUPPORT/team.txt"; return; }
  local t
  # Søg i alle Xcodes indstillinger efter et team-ID (virker på tværs af Xcode-versioner)
  t=$(defaults export com.apple.dt.Xcode - 2>/dev/null | /usr/bin/python3 -c '
import plistlib, re, sys
try: d = plistlib.loads(sys.stdin.buffer.read())
except Exception: sys.exit(0)
ID = re.compile(r"^[A-Z0-9]{10}$")
best, other = [], []
def walk(x, path=""):
    if isinstance(x, dict):
        tid = next((v for k, v in x.items() if isinstance(v, str) and k.lower() in ("teamid", "teamidentifier", "team_id") and ID.match(v)), None)
        if tid:
            blob = " ".join(str(v) for v in x.values()).lower()
            (best if ("personal" in blob or x.get("isFreeProvisioningTeam") in (1, True)) else other).append(tid)
        for k, v in x.items():
            if isinstance(v, str) and "team" in k.lower() and ID.match(v): other.append(v)
            walk(v, path + "/" + str(k))
    elif isinstance(x, list):
        for v in x: walk(v, path)
    elif isinstance(x, (bytes, bytearray)):
        try: walk(plistlib.loads(bytes(x)), path)
        except Exception: pass
walk(d)
r = best or other
if r: print(r[0])
' 2>/dev/null)
  [ -n "$t" ] && { echo "$t"; return; }
  t=$(grep -hoE 'DEVELOPMENT_TEAM = "?[A-Z0-9]{10}' "$SRC/QLab.xcodeproj/project.pbxproj" 2>/dev/null | head -1 | grep -oE '[A-Z0-9]{10}$')
  [ -n "$t" ] && { echo "$t"; return; }
  security find-certificate -a -c "Apple Development" -p 2>/dev/null | openssl x509 -noout -subject 2>/dev/null \
    | sed -nE 's/.*OU ?= ?([A-Z0-9]{10}).*/\1/p' | head -1
}

# Skriver nøglenavne (ingen værdier) fra Xcodes indstillinger, så fejl kan findes.
team_diagnose() {
  {
    echo "Xcode: $(xcodebuild -version 2>&1 | head -1)"
    echo "Nøgler i com.apple.dt.Xcode med account/team/provision:"
    defaults export com.apple.dt.Xcode - 2>/dev/null | /usr/bin/python3 -c '
import plistlib, sys
d = plistlib.loads(sys.stdin.buffer.read())
def walk(x, p, depth):
    if depth > 4: return
    if isinstance(x, dict):
        for k, v in x.items():
            kp = p + "/" + str(k)
            if any(w in kp.lower() for w in ("account", "team", "provision")):
                print(kp, "-", type(v).__name__)
            walk(v, kp, depth + 1)
    elif isinstance(x, list) and x:
        walk(x[0], p + "[0]", depth + 1)
walk(d, "", 0)' 2>&1 | head -60
    echo "Certifikater: $(security find-identity -v -p codesigning 2>/dev/null | tail -1)"
  } > "$1" 2>&1
}

# Sletter gemte tilladelser til Q Lab, så Apple laver en ny, der gælder 7 dage.
fresh_profiles() {
  local dir f
  for dir in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" "$HOME/Library/MobileDevice/Provisioning Profiles"; do
    [ -d "$dir" ] || continue
    for f in "$dir"/*; do
      [ -f "$f" ] || continue
      if security cms -D -i "$f" 2>/dev/null | grep -q "\.$BUNDLE"; then rm -f "$f"; fi
    done
  done
}

# build_app [destination]  – standard er "generic/platform=iOS"
build_app() {
  local dest="${1:-generic/platform=iOS}"
  xcodebuild -project "$SRC/QLab.xcodeproj" -scheme QLab -configuration Release \
    -destination "$dest" -derivedDataPath "$DD" \
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
    DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic build > "$SUPPORT/build.log" 2>&1
}

install_app() {
  xcrun devicectl device install app --device "$DEVID" "$APP" >> "$SUPPORT/build.log" 2>&1
}

write_agent() {
  mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$SUPPORT/renew.sh</string></array>
  <key>StartInterval</key><integer>3600</integer>
  <key>RunAtLoad</key><false/>
  <key>ProcessType</key><string>Background</string>
  <key>LowPriorityIO</key><true/>
  <key>Nice</key><integer>10</integer>
  <key>StandardOutPath</key><string>$SUPPORT/launchd.log</string>
  <key>StandardErrorPath</key><string>$SUPPORT/launchd.log</string>
</dict>
</plist>
PLIST
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
  launchctl bootstrap "gui/$(id -u)" "$AGENT"
}
