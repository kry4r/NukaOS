#!/usr/bin/env bash
# NukaOS Rofi Actions Provider (clean single-line items, zero gray subtitles)
set -euo pipefail

if [[ $# -eq 0 ]]; then
  printf 'Toggle Theme\0icon\x1fnukaos\n'
  printf 'Proxy · Rule\0icon\x1fnukaos\n'
  printf 'Proxy · Global\0icon\x1fnukaos\n'
  printf 'Proxy · Direct\0icon\x1fnukaos\n'
  printf 'Nuka Settings\0icon\x1fnukaos\n'
  printf 'Nuka Files\0icon\x1fnukaos\n'
  printf 'Nuka Mail\0icon\x1fnukaos\n'
  printf 'Clipboard History\0icon\x1fnukaos\n'
  printf 'Notification Center\0icon\x1fnukaos\n'
  printf 'Screenshot & Annotate\0icon\x1fnukaos\n'
  printf 'System Monitor (btop)\0icon\x1fnukaos\n'
  printf 'Displays Layout (nwg-displays)\0icon\x1fnukaos\n'
  printf 'Soundcard Mixer (pavucontrol-qt)\0icon\x1fnukaos\n'
  printf 'Create Snapshot\0icon\x1fnukaos\n'
  printf 'Lock Screen\0icon\x1fnukaos\n'
  exit 0
fi

case "$1" in
  "Toggle Theme")
    coproc ( nuka-theme apply --toggle >/dev/null 2>&1 )
    ;;
  "Proxy · Rule")
    coproc ( nuka-proxy mode rule >/dev/null 2>&1 )
    ;;
  "Proxy · Global")
    coproc ( nuka-proxy mode global >/dev/null 2>&1 )
    ;;
  "Proxy · Direct")
    coproc ( nuka-proxy mode direct >/dev/null 2>&1 )
    ;;
  "Nuka Settings")
    coproc ( (command -v nuka-settings-gui >/dev/null 2>&1 && nuka-settings-gui || ghostty -e nuka-theme validate) >/dev/null 2>&1 )
    ;;
  "Nuka Files")
    coproc ( (command -v nuka-files-gui >/dev/null 2>&1 && nuka-files-gui || xdg-open "$HOME") >/dev/null 2>&1 )
    ;;
  "Nuka Mail")
    coproc ( (command -v nuka-mail-gui >/dev/null 2>&1 && nuka-mail-gui || ghostty -e nuka-mail providers) >/dev/null 2>&1 )
    ;;
  "Clipboard History")
    coproc ( bash -lc 'sleep 0.15 && cliphist list | rofi -dmenu -p "Clipboard" -theme ~/.config/rofi/nuka.rasi | cliphist decode | wl-copy' >/dev/null 2>&1 )
    ;;
  "Notification Center")
    coproc ( swaync-client -t -sw >/dev/null 2>&1 )
    ;;
  "Screenshot & Annotate")
    coproc ( bash -lc 'sleep 0.25 && mkdir -p "$HOME/Pictures/Screenshots" && grim -g "$(slurp)" - | satty --filename - --output-filename "$HOME/Pictures/Screenshots/nuka-$(date +%Y%m%d-%H%M%S).png" --copy-command wl-copy' >/dev/null 2>&1 )
    ;;
  "System Monitor (btop)")
    coproc ( ghostty --title="System Monitor" -e btop >/dev/null 2>&1 )
    ;;
  "Displays Layout (nwg-displays)")
    coproc ( nwg-displays >/dev/null 2>&1 )
    ;;
  "Soundcard Mixer (pavucontrol-qt)")
    coproc ( pavucontrol-qt >/dev/null 2>&1 )
    ;;
  "Create Snapshot")
    coproc ( ghostty -e bash -lc 'sudo snapper create --description "Manual NukaOS snapshot" && echo "Snapshot created" && read -n1 -r' >/dev/null 2>&1 )
    ;;
  "Lock Screen")
    coproc ( (pidof hyprlock || hyprlock) >/dev/null 2>&1 )
    ;;
esac
