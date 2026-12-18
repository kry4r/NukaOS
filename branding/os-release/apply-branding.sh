#!/usr/bin/env bash
set -euo pipefail

BRAND_DIR="/usr/share/nuka/branding"

install -Dm644 "${BRAND_DIR}/os-release" /usr/lib/os-release
ln -sf ../usr/lib/os-release /etc/os-release
install -Dm644 "${BRAND_DIR}/lsb-release" /etc/lsb-release
install -Dm644 "${BRAND_DIR}/issue" /etc/issue
