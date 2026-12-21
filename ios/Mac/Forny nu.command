#!/bin/bash
# Fornyer Q Lab med det samme (gyldig 7 dage fra nu).
S="$HOME/Library/Application Support/QLab"
clear
if [ ! -f "$S/renew.sh" ]; then echo "Kør 'Installer Q Lab' først."; else
  echo "Fornyer Q Lab … (tager et minut eller to)"
  /bin/bash "$S/renew.sh" now
fi
echo; read -n 1 -s -r -p "Tryk på en tast for at lukke vinduet …"; echo
