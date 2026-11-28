#!/bin/sh
# Install a pre-built trans_proxy binary from GitHub Releases.
#
#   curl -fsSL https://raw.githubusercontent.com/Oinkweil/trans_proxy/main/scripts/install.sh | sudo sh
#
# Options (environment variables):
#   REPO=owner/trans_proxy   GitHub repo to download from (default below)
#   VERSION=v0.9.1           release tag (default: latest)
#   PREFIX=/usr/local/bin    install directory
#
# After installing, set up the systemd service and nftables rules with, e.g.:
#   sudo trans_proxy --upstream-proxy 127.0.0.1:8100 --interface ens18 --sni --install
set -eu

REPO="${REPO:-Oinkweil/trans_proxy}"
VERSION="${VERSION:-latest}"
PREFIX="${PREFIX:-/usr/local/bin}"

case "$(uname -s)" in
  Linux) ;;
  *) echo "Pre-built binaries are Linux-only; build from source on $(uname -s)." >&2; exit 1 ;;
esac

case "$(uname -m)" in
  x86_64|amd64) arch=x86_64 ;;
  aarch64|arm64) arch=aarch64 ;;
  *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac

asset="trans_proxy-linux-${arch}"
if [ "$VERSION" = latest ]; then
  base="https://github.com/${REPO}/releases/latest/download"
else
  base="https://github.com/${REPO}/releases/download/${VERSION}"
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

echo "Downloading ${asset} (${VERSION}) from ${REPO}..."
curl -fsSL -o "$tmp/$asset" "$base/$asset"
curl -fsSL -o "$tmp/$asset.sha256" "$base/$asset.sha256"
(cd "$tmp" && sha256sum -c "$asset.sha256")

# Stop a running service so the binary isn't busy, then swap it in.
was_active=0
if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet trans_proxy 2>/dev/null; then
  was_active=1
  systemctl stop trans_proxy
fi

install -m 755 "$tmp/$asset" "$PREFIX/trans_proxy"
echo "Installed $("$PREFIX/trans_proxy" --version 2>/dev/null || echo trans_proxy) to $PREFIX/trans_proxy"

if [ "$was_active" = 1 ]; then
  systemctl start trans_proxy
  echo "Restarted trans_proxy service."
fi
