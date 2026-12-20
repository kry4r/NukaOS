# NukaOS Remote Server Probe (`probe/`)

Lightweight, zero-dependency Linux telemetry agent modeled on [`cppla/ServerStatus`](https://github.com/cppla/ServerStatus), designed for one-click deployment directly from the NukaOS repository with automatic **Cloudflare Tunnel (`cloudflared`)** zero-port-exposure HTTPS provisioning.

## One-Click Deploy with Automatic Cloudflare Quick Tunnel (Recommended)

Binds the probe strictly to `127.0.0.1:9735` (no public firewall port opened), auto-installs `cloudflared`, starts `nuka-probe-cf-tunnel.service`, and prints the exact `nuka-probe add` command for your NukaOS desktop:

```bash
curl -fsSL https://raw.githubusercontent.com/kry4r/NukaOS/main/probe/deploy.sh \
  | sudo bash -s -- --name hk-prod-01 --region HK --cf-tunnel
```

## Named Cloudflare Zero Trust Tunnel (Permanent Custom Domain)

Point your Zero Trust Tunnel public hostname (e.g. `https://hk.probe.example.com`) to `http://127.0.0.1:9735`, then run:

```bash
curl -fsSL https://raw.githubusercontent.com/kry4r/NukaOS/main/probe/deploy.sh \
  | sudo bash -s -- \
    --name hk-prod-01 \
    --region HK \
    --token "your-strong-secret" \
    --cf-token "<CLOUDFLARE_TUNNEL_TOKEN>" \
    --cf-hostname "https://hk.probe.example.com"
```

## ServerStatus-Style Push Mode (NAT / Behind Firewall)

Run `nuka-probe ingest --listen 127.0.0.1:9736 --token "your-strong-secret"` on your NukaOS workstation (exposed via your desktop Cloudflare Tunnel), then deploy nodes with:

```bash
curl -fsSL https://raw.githubusercontent.com/kry4r/NukaOS/main/probe/deploy.sh \
  | sudo bash -s -- \
    --name sg-nat-01 \
    --region SG \
    --token "your-strong-secret" \
    --push "https://ingest.example.com/api/v1/ingest"
```

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/kry4r/NukaOS/main/probe/deploy.sh \
  | sudo bash -s -- --uninstall
```
