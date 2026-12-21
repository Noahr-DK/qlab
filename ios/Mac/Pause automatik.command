#!/bin/bash
# Stopper den automatiske fornyelse, fx under eksamen. Intet kører i baggrunden, før du starter den igen.
S="$HOME/Library/Application Support/QLab"
mkdir -p "$S"; touch "$S/paused"
launchctl bootout "gui/$(id -u)/dk.noahbr.qlab.renew" 2>/dev/null
clear
echo "Automatisk fornyelse er sat på pause."
echo "Q Lab virker stadig, indtil den udløber. Dobbeltklik på 'Forny nu', når du selv vil forny den,"
echo "eller på 'Start automatik' for at slå det til igen."
echo; read -n 1 -s -r -p "Tryk på en tast for at lukke vinduet …"; echo
