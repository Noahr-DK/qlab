#!/bin/bash
# Slår den automatiske fornyelse til igen (hver 2. dag, usynligt i baggrunden).
S="$HOME/Library/Application Support/QLab"
clear
if [ ! -f "$S/common.sh" ]; then echo "Kør 'Installer Q Lab' først."; else
  rm -f "$S/paused"
  source "$S/common.sh"
  write_agent
  echo "Automatisk fornyelse er slået til igen. Den kører usynligt og fornyer Q Lab hver 2. dag."
fi
echo; read -n 1 -s -r -p "Tryk på en tast for at lukke vinduet …"; echo
