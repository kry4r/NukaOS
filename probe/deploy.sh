#!/usr/bin/env bash
# ==============================================================================
# NukaOS Server Probe One-Click Installer (ServerStatus-inspired + CF Tunnel)
#
# Quick Tunnel (zero-config HTTPS via Cloudflare, zero open firewall ports):
#   curl -fsSL https://raw.githubusercontent.com/kry4r/NukaOS/main/probe/deploy.sh \
#     | sudo bash -s -- --name hk-prod-01 --region HK --cf-tunnel
#
# Named Cloudflare Zero Trust Tunnel (permanent custom domain):
#   curl -fsSL https://raw.githubusercontent.com/kry4r/NukaOS/main/probe/deploy.sh \
#     | sudo bash -s -- --name hk-prod-01 --region HK --token "my-secret" \
#       --cf-token "<CLOUDFLARE_TUNNEL_TOKEN>" --cf-hostname "https://hk.probe.example.com"
#
# Uninstall:
#   curl -fsSL https://raw.githubusercontent.com/kry4r/NukaOS/main/probe/deploy.sh \
#     | sudo bash -s -- --uninstall
# ==============================================================================
set -euo pipefail

REPO="${NUKA_PROBE_REPO:-kry4r/NukaOS}"
BRANCH="${NUKA_PROBE_BRANCH:-main}"
SERVER_NAME="$(hostname -s 2>/dev/null || echo 'nuka-node')"
REGION=""
TOKEN=""
PORT="9735"
BIND=""
CF_TUNNEL="0"
CF_TOKEN=""
CF_HOSTNAME=""
PUSH_URL=""
PING_TARGETS="CF:1.1.1.1:443,GG:8.8.8.8:443,CN:223.5.5.5:443"
UNINSTALL="0"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --name)         SERVER_NAME="$2"; shift 2 ;;
    --region)       REGION="$2"; shift 2 ;;
    --token)        TOKEN="$2"; shift 2 ;;
    --port)         PORT="$2"; shift 2 ;;
    --bind)         BIND="$2"; shift 2 ;;
    --cf-tunnel)    CF_TUNNEL="1"; shift ;;
    --cf-token)     CF_TOKEN="$2"; CF_TUNNEL="1"; shift 2 ;;
    --cf-hostname)  CF_HOSTNAME="$2"; shift 2 ;;
    --push)         PUSH_URL="$2"; shift 2 ;;
    --ping-targets) PING_TARGETS="$2"; shift 2 ;;
    --repo)         REPO="$2"; shift 2 ;;
    --branch)       BRANCH="$2"; shift 2 ;;
    --uninstall)    UNINSTALL="1"; shift ;;
    -h|--help)
      sed -n '2,18p' "$0"
      exit 0
      ;;
    *)
      echo "[nuka-probe] Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "[nuka-probe] Please run as root (e.g. pipe into 'sudo bash -s -- ...')." >&2
  exit 1
fi

if [[ "$UNINSTALL" == "1" ]]; then
  echo "[nuka-probe] Uninstalling NukaOS Server Probe & Cloudflare Tunnel..."
  systemctl disable --now nuka-probe-cf-tunnel.service 2>/dev/null || true
  systemctl disable --now nuka-probe-agent.service 2>/dev/null || true
  rm -f /etc/systemd/system/nuka-probe-cf-tunnel.service \
        /etc/systemd/system/nuka-probe-agent.service
  systemctl daemon-reload
  rm -rf /opt/nuka-probe /etc/nuka-probe
  echo "[OK] Removed NukaOS Server Probe cleanly."
  exit 0
fi

# Auto-generate strong bearer secret when omitted
if [[ -z "$TOKEN" ]]; then
  if command -v openssl >/dev/null 2>&1; then
    TOKEN="$(openssl rand -hex 18)"
  else
    TOKEN="$(tr -dc 'a-f0-9' </dev/urandom | head -c 36)"
  fi
fi

# Auto-detect server region via Cloudflare trace when omitted
if [[ -z "$REGION" ]]; then
  REGION="$(curl -fsS --max-time 3 https://cloudflare.com/cdn-cgi/trace 2>/dev/null | awk -F= '/^loc=/{print $2}' || true)"
  REGION="${REGION:-NODE}"
fi
REGION="$(printf '%s' "$REGION" | tr '[:lower:]' '[:upper:]')"

# Default bind: loopback-only when protected by Cloudflare Tunnel, LAN/0.0.0.0 otherwise
if [[ -z "$BIND" ]]; then
  if [[ "$CF_TUNNEL" == "1" ]]; then
    BIND="127.0.0.1"
  else
    BIND="0.0.0.0"
  fi
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "[nuka-probe] python3 is required on the target server." >&2
  exit 1
fi

install_agent() {
  local raw_url="https://raw.githubusercontent.com/${REPO}/${BRANCH}/probe/agent.py"
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-.}")" 2>/dev/null && pwd || echo "")"

  mkdir -p /opt/nuka-probe /etc/nuka-probe
  if [[ -n "$script_dir" && -f "${script_dir}/agent.py" ]]; then
    cp -f "${script_dir}/agent.py" /opt/nuka-probe/agent.py
  else
    echo "[nuka-probe] Downloading probe/agent.py from ${REPO}@${BRANCH}..."
    curl -fsSL "$raw_url" -o /opt/nuka-probe/agent.py
  fi
  chmod 0755 /opt/nuka-probe/agent.py

  cat >/etc/nuka-probe/env <<EOF
NUKA_PROBE_NAME=${SERVER_NAME}
NUKA_PROBE_REGION=${REGION}
NUKA_PROBE_BIND=${BIND}
NUKA_PROBE_PORT=${PORT}
NUKA_PROBE_TOKEN=${TOKEN}
NUKA_PROBE_PINGS=${PING_TARGETS}
NUKA_PROBE_PUSH_URL=${PUSH_URL}
EOF
  chmod 0600 /etc/nuka-probe/env

  cat >/etc/systemd/system/nuka-probe-agent.service <<'UNIT'
[Unit]
Description=NukaOS Server Telemetry Probe Agent
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
EnvironmentFile=/etc/nuka-probe/env
ExecStart=/usr/bin/python3 /opt/nuka-probe/agent.py
Restart=always
RestartSec=3
NoNewPrivileges=yes
PrivateTmp=yes

[Install]
WantedBy=multi-user.target
UNIT

  systemctl daemon-reload
  systemctl enable --now nuka-probe-agent.service
}

install_cloudflared() {
  if command -v cloudflared >/dev/null 2>&1; then
    echo "[nuka-probe] cloudflared already installed: $(cloudflared --version 2>&1 | head -n1)"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64)  arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    armv7*|armhf)  arch="arm" ;;
    i386|i686)     arch="386" ;;
    *)
      echo "[nuka-probe] Unsupported CPU arch for cloudflared: $(uname -m)" >&2
      return 1
      ;;
  esac

  echo "[nuka-probe] Installing official cloudflared binary (linux-${arch})..."
  local dl_url="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${arch}"
  curl -fsSL "$dl_url" -o /usr/local/bin/cloudflared
  chmod 0755 /usr/local/bin/cloudflared
  echo "[OK] Installed $(cloudflared --version 2>&1 | head -n1)"
}

configure_cf_tunnel() {
  install_cloudflared
  local cf_bin
  cf_bin="$(command -v cloudflared)"

  if [[ -n "$CF_TOKEN" ]]; then
    printf 'CF_TUNNEL_TOKEN=%s\n' "$CF_TOKEN" >/etc/nuka-probe/cf.env
    chmod 0600 /etc/nuka-probe/cf.env
    cat >/etc/systemd/system/nuka-probe-cf-tunnel.service <<UNIT
[Unit]
Description=NukaOS Probe Cloudflare Named Tunnel
After=network-online.target nuka-probe-agent.service
Wants=network-online.target

[Service]
Type=simple
EnvironmentFile=/etc/nuka-probe/cf.env
ExecStart=${cf_bin} tunnel --no-autoupdate run --token \${CF_TUNNEL_TOKEN}
Restart=always
RestartSec=5
NoNewPrivileges=yes

[Install]
WantedBy=multi-user.target
UNIT
  else
    cat >/etc/systemd/system/nuka-probe-cf-tunnel.service <<UNIT
[Unit]
Description=NukaOS Probe Cloudflare Quick Tunnel
After=network-online.target nuka-probe-agent.service
Wants=network-online.target

[Service]
Type=simple
ExecStart=${cf_bin} tunnel --no-autoupdate --protocol http2 --url http://127.0.0.1:${PORT}
Restart=always
RestartSec=5
NoNewPrivileges=yes

[Install]
WantedBy=multi-user.target
UNIT
  fi

  systemctl daemon-reload
  systemctl enable --now nuka-probe-cf-tunnel.service
}

install_agent

ENDPOINT="http://$(hostname -I 2>/dev/null | awk '{print $1}' || echo '127.0.0.1'):${PORT}/metrics"

if [[ "$CF_TUNNEL" == "1" ]]; then
  configure_cf_tunnel
  if [[ -n "$CF_TOKEN" ]]; then
    if [[ -n "$CF_HOSTNAME" ]]; then
      ENDPOINT="${CF_HOSTNAME%/}/metrics"
    else
      ENDPOINT="https://<your-cf-tunnel-domain>/metrics"
    fi
  else
    echo "[nuka-probe] Waiting for Cloudflare Quick Tunnel HTTPS URL..."
    TUNNEL_URL=""
    for _ in $(seq 1 18); do
      TUNNEL_URL="$(journalctl -u nuka-probe-cf-tunnel.service --no-pager -n 60 2>/dev/null \
        | grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' | tail -n 1 || true)"
      if [[ -n "$TUNNEL_URL" ]]; then
        break
      fi
      sleep 1
    done
    if [[ -n "$TUNNEL_URL" ]]; then
      ENDPOINT="${TUNNEL_URL}/metrics"
      echo "$ENDPOINT" >/etc/nuka-probe/tunnel.url
    else
      ENDPOINT="https://<check-journalctl-nuka-probe-cf-tunnel>/metrics"
    fi
  fi
fi

cat <<SUMMARY

========================================================================
  NukaOS Server Probe Deployed Successfully
========================================================================
  Node      : ${SERVER_NAME} (${REGION})
  Agent     : http://${BIND}:${PORT}/metrics  [active]
  CF Tunnel : $( [[ "$CF_TUNNEL" == "1" ]] && echo "enabled (zero public ports)" || echo "disabled" )
  Endpoint  : ${ENDPOINT}
  Token     : ${TOKEN}

  Run this on your NukaOS desktop to add this server:
  nuka-probe add "${SERVER_NAME}" "${ENDPOINT}" --token "${TOKEN}" --region "${REGION}"
========================================================================
SUMMARY
