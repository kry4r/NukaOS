#!/usr/bin/env bash
# NukaOS Rofi Actions Provider (clean single-line items, zero gray subtitles)
set -euo pipefail

if [[ $# -eq 0 ]]; then
  printf 'Toggle Theme\0icon\x1fweather-clear-night\n'
  printf 'Proxy · Rule\0icon\x1fnetwork-vpn\n'
  printf 'Proxy · Global\0icon\x1fnetwork-workgroup\n'
  printf 'Proxy · Direct\0icon\x1fnetwork-wired\n'
  printf 'Nuka Settings\0icon\x1fpreferences-system\n'
  printf 'Nuka Files\0icon\x1fsystem-file-manager\n'
  printf 'Nuka Mail\0icon\x1fmail-client\n'
  printf 'Create Snapshot\0icon\x1fdrive-harddisk\n'
  printf 'Screenshot\0icon\x1fcamera-photo\n'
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
  "Create Snapshot")
    coproc ( ghostty -e bash -lc 'sudo snapper create --description "Manual NukaOS snapshot" && echo "Snapshot created" && read -n1 -r' >/dev/null 2>&1 )
    ;;
  "Screenshot")
    coproc ( bash -lc 'sleep 0.25 && mkdir -p "$HOME/Pictures/Screenshots" && grim -g "$(slurp)" - | tee "$HOME/Pictures/Screenshots/nuka-$(date +%Y%m%d-%H%M%S).png" | wl-copy' >/dev/null 2>&1 )
    ;;
esac
