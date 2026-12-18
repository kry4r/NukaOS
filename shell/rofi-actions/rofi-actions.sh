#!/usr/bin/env bash
# NukaOS Rofi Actions Provider (clean single-line items, custom flat Obsidian-Gold icons)
set -euo pipefail

if [[ $# -eq 0 ]]; then
  printf 'Toggle Theme\0icon\x1fnuka-oobe\n'
  printf 'AI Quick Drawer (ACP / Orca)\0icon\x1fnuka-oobe\n'
  printf 'Keybindings Cheatsheet\0icon\x1fnuka-settings\n'
  printf 'Proxy · Rule\0icon\x1fnuka-settings\n'
  printf 'Proxy · Global\0icon\x1fnuka-settings\n'
  printf 'Proxy · Direct\0icon\x1fnuka-settings\n'
  printf 'Nuka Settings\0icon\x1fnuka-settings\n'
  printf 'Language & Input Method\0icon\x1fnuka-ime\n'
  printf 'Zen Browser\0icon\x1fnuka-browser\n'
  printf 'Nuka Files\0icon\x1fnuka-files\n'
  printf 'Nuka Mail\0icon\x1fnuka-mail\n'
  printf 'Ghostty Terminal\0icon\x1fnuka-terminal\n'
  printf 'Clipboard History\0icon\x1fnuka-files\n'
  printf 'Screenshot · Smart Bar\0icon\x1fnuka-displays\n'
  printf 'Screenshot · Instant OCR\0icon\x1fnuka-displays\n'
  printf 'Screenshot · Ask AI\0icon\x1fnuka-oobe\n'
  printf 'System Monitor (btop)\0icon\x1fnuka-monitor\n'
  printf 'Displays Layout (nwg-displays)\0icon\x1fnuka-displays\n'
  printf 'Soundcard Mixer (pavucontrol-qt)\0icon\x1fnuka-audio\n'
  printf 'Create Snapshot\0icon\x1fnuka-settings\n'
  printf 'Lock Screen\0icon\x1fnuka-oobe\n'
  exit 0
fi

case "$1" in
  "Toggle Theme")
    coproc ( nuka-theme apply --toggle >/dev/null 2>&1 )
    ;;
  "AI Quick Drawer (ACP / Orca)")
    coproc ( nuka-ai-drawer >/dev/null 2>&1 )
    ;;
  "Keybindings Cheatsheet")
    coproc ( bash -lc 'sleep 0.15 && nuka-cheatsheet' >/dev/null 2>&1 )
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
  "Language & Input Method")
    coproc ( (command -v nuka-settings-gui >/dev/null 2>&1 && nuka-settings-gui --tab language || fcitx5-configtool) >/dev/null 2>&1 )
    ;;
  "Zen Browser")
    coproc ( zen-browser >/dev/null 2>&1 )
    ;;
  "Nuka Files")
    coproc ( (command -v nuka-files-gui >/dev/null 2>&1 && nuka-files-gui || xdg-open "$HOME") >/dev/null 2>&1 )
    ;;
  "Nuka Mail")
    coproc ( (command -v nuka-mail-gui >/dev/null 2>&1 && nuka-mail-gui || ghostty -e nuka-mail providers) >/dev/null 2>&1 )
    ;;
  "Ghostty Terminal")
    coproc ( ghostty >/dev/null 2>&1 )
    ;;
  "Clipboard History")
    coproc ( bash -lc 'sleep 0.15 && cliphist list | rofi -dmenu -p "Clipboard" -theme ~/.config/rofi/nuka.rasi | cliphist decode | wl-copy' >/dev/null 2>&1 )
    ;;
  "Screenshot · Smart Bar")
    coproc ( bash -lc 'sleep 0.25 && nuka-shot' >/dev/null 2>&1 )
    ;;
  "Screenshot · Instant OCR")
    coproc ( bash -lc 'sleep 0.25 && nuka-shot --ocr' >/dev/null 2>&1 )
    ;;
  "Screenshot · Ask AI")
    coproc ( bash -lc 'sleep 0.25 && nuka-shot --ask-ai' >/dev/null 2>&1 )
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
