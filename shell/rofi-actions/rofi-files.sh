#!/usr/bin/env bash
# NukaOS Rofi Ultra-Fast File Search Provider (`files` mode)
# Primary path: queries resident Rust `nuka-indexd` in-memory Path Arena over
# `$XDG_RUNTIME_DIR/nuka/indexd.sock` (~1-3ms, zero disk walk!).
# Automatic fallback to `fd` / `find` if the daemon is not running yet.
set -euo pipefail

if [[ $# -eq 0 ]]; then
  printf '~/Desktop\0icon\x1fnuka-files\n'
  printf '~/Documents\0icon\x1fnuka-files\n'
  printf '~/Downloads\0icon\x1fnuka-files\n'
  printf '~/Videos\0icon\x1fnuka-player\n'
  printf '~/Music\0icon\x1fnuka-player\n'
  printf '~/.config/nuka\0icon\x1fnuka-settings\n'

  SOCK="${NUKA_INDEXD_SOCK:-${XDG_RUNTIME_DIR:-/tmp}/nuka/indexd.sock}"
  if command -v nuka-indexd >/dev/null 2>&1; then
    # Start resident index daemon asynchronously if it isn't warm yet
    if [[ ! -S "${SOCK}" ]]; then
      nohup nuka-indexd serve >/dev/null 2>&1 &
    fi
    if [[ -S "${SOCK}" ]] && nuka-indexd list --rofi --limit 4000 2>/dev/null; then
      exit 0
    fi
  fi

  if command -v fd >/dev/null 2>&1; then
    fd --max-depth 5 --color=never --strip-cwd-prefix \
      --exclude .git --exclude node_modules --exclude target \
      --exclude .cache --exclude .venv --exclude __pycache__ \
      --exclude .local/share/Trash --exclude .cargo \
      . "${HOME}" 2>/dev/null \
    | head -n 2500 \
    | awk -v home="${HOME}" '
      {
        p = $0
        sub("^" home "/", "~/", p)
        low = tolower(p)
        icon = "nuka-files"
        if (low ~ /\.(mp4|mkv|webm|mov|avi|flv|ts|m4v|mp3|flac|ogg|opus|wav|m4a|aac|m3u8?)$/) {
          icon = "nuka-player"
        }
        printf "%s\0icon\x1f%s\n", p, icon
      }
    '
  else
    find "${HOME}" -maxdepth 4 \
      \( -name .git -o -name node_modules -o -name target -o -name .cache \) -prune -o \
      -print 2>/dev/null \
    | head -n 1500 \
    | awk -v home="${HOME}" '
      $0 != home {
        p = $0
        sub("^" home "/", "~/", p)
        printf "%s\0icon\x1fnuka-files\n", p
      }
    '
  fi
  exit 0
fi

TARGET="$1"
TARGET="${TARGET/#\~/$HOME}"

if [[ -d "${TARGET}" ]]; then
  if command -v nuka-files-gui >/dev/null 2>&1; then
    coproc ( nuka-files-gui "${TARGET}" >/dev/null 2>&1 )
  else
    coproc ( xdg-open "${TARGET}" >/dev/null 2>&1 )
  fi
elif [[ -f "${TARGET}" ]]; then
  case "${TARGET,,}" in
    *.mp4|*.mkv|*.webm|*.mov|*.avi|*.flv|*.ts|*.m2ts|*.m4v|*.wmv|*.mpg|*.mpeg|*.mp3|*.flac|*.ogg|*.opus|*.wav|*.m4a|*.aac|*.ape|*.m3u|*.m3u8|*.pls)
      if command -v nuka-player-gui >/dev/null 2>&1; then
        coproc ( nuka-player-gui "${TARGET}" >/dev/null 2>&1 )
      elif command -v nuka-player >/dev/null 2>&1; then
        coproc ( nuka-player play "${TARGET}" >/dev/null 2>&1 )
      else
        coproc ( xdg-open "${TARGET}" >/dev/null 2>&1 )
      fi
      ;;
    *)
      coproc ( xdg-open "${TARGET}" >/dev/null 2>&1 )
      ;;
  esac
fi
