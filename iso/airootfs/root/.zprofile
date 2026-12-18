if [[ "$(tty)" == "/dev/tty1" ]] && [[ -x /usr/local/bin/nuka-live-entry ]]; then
  exec /usr/local/bin/nuka-live-entry
fi
