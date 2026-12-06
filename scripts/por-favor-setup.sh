#!/usr/bin/env bash
set -euo pipefail

die() {
    echo "ERROR: $*" >&2
    exit 1
}

log() {
    echo "==> $*"
}

[[ $EUID -eq 0 ]] ||
    die "This script must run as root."

readonly user="${PORFAVOR_USER:-"porfavor-run"}"

if getent passwd "$user" >/dev/null; then
    die "User '$user' already exists; refusing to modify an existing account."
fi

log "Creating service user '$user'"

useradd -r -s /usr/sbin/nologin "$user"
passwd -l "$user"

log "Installing rootless Docker host prerequisites"

apt-get update
apt-get install -y --no-install-recommends \
    uidmap \
    dbus-user-session

log "Installing Docker rootless .deb"

DOCKER_ROOTLESS_DEB="$(basename /root/docker.install/docker-ce_* | sed 's/^docker-ce_/docker-ce-rootless-extras_/')"
wget -O "/root/docker.install/$DOCKER_ROOTLESS_DEB" \
    "https://download.docker.com/linux/debian/dists/trixie/pool/stable/amd64/$DOCKER_ROOTLESS_DEB"

dpkg -i "/root/docker.install/$DOCKER_ROOTLESS_DEB"

log "Setup Completed"
