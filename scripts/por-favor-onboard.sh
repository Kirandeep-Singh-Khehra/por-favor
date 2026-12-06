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

readonly DOCKER_BIN_DIR="/usr/local/bin"
readonly PORFAVOR_USER="${PORFAVOR_USER:-"porfavor-run"}"
readonly user="${1:?Failed to get username. Add username as first argument to this script}"

[[ "$user" =~ ^[a-z_][a-z0-9_-]*\$?$ ]] ||
    die "Invalid username: '$user'"

if getent passwd "$user" >/dev/null; then
    die "User '$user' already exists; refusing to modify an existing account."
fi

if getent group "$user" >/dev/null; then
    die "Group '$user' already exists; refusing to reuse an existing group."
fi

id "$PORFAVOR_USER" >/dev/null 2>&1 ||
    die "Required user '$PORFAVOR_USER' does not exist."

log "Creating restricted user '$user'"

# ---------------------------------------------------------------------------
# Create a dedicated primary group
# ---------------------------------------------------------------------------

groupadd "$user"

# ---------------------------------------------------------------------------
# Create user
#
# useradd normally allocates /etc/subuid and /etc/subgid ranges according
# to /etc/login.defs.
# ---------------------------------------------------------------------------

useradd \
    --create-home \
    --gid "$user" \
    --shell /bin/bash \
    "$user"

home="$(getent passwd "$user" | cut -d: -f6)"
uid="$(id -u "$user")"
gid="$(id -g "$user")"

[[ -n "$home" ]] ||
    die "Unable to determine home directory for '$user'"

log "Created:"
echo "    user: $user"
echo "    uid:  $uid"
echo "    gid:  $gid"
echo "    home: $home"

# ---------------------------------------------------------------------------
# Allow porfavor-run to access resources owned by this user's group
# ---------------------------------------------------------------------------

log "Adding '$PORFAVOR_USER' to group '$user'"

usermod \
    --append \
    --groups "$user" \
    "$PORFAVOR_USER"

runtime_dir="/run/user/${uid}"
dbus_address="unix:path=${runtime_dir}/bus"

# ---------------------------------------------------------------------------
# Persistent user service
# ---------------------------------------------------------------------------

log "Enabling systemd lingering"

loginctl enable-linger "$user"

# Starting this creates /run/user/$uid and the per-user D-Bus instance.
systemctl start "user@${uid}.service"

[[ -d "$runtime_dir" ]] ||
    die "Runtime directory was not created: $runtime_dir"

[[ -S "${runtime_dir}/bus" ]] ||
    die "User D-Bus socket was not created: ${runtime_dir}/bus"

# ---------------------------------------------------------------------------
# Install this user's Docker service
# ---------------------------------------------------------------------------

log "Configuring rootless Docker for '$user'"

runuser --user "$user" -- \
    env \
        HOME="$home" \
        USER="$user" \
        LOGNAME="$user" \
        PATH="$DOCKER_BIN_DIR:/usr/bin:/bin:/usr/local/bin" \
        XDG_RUNTIME_DIR="$runtime_dir" \
        DBUS_SESSION_BUS_ADDRESS="$dbus_address" \
        docker-rootless-install.sh

setfacl -m user:porfavor-run:--x "/run/user/${uid}/"
setfacl -m user:porfavor-run:rw- "/run/user/${uid}/docker.sock"

# ---------------------------------------------------------------------------
# Shell environment
# ---------------------------------------------------------------------------

profile_marker="# Rootless Docker managed by onboard-rootless-docker-user"

if ! grep -Fq "$profile_marker" "$home/.profile"; then
    cat >>"$home/.profile" <<EOF

$profile_marker
export PATH=\$PATH:$DOCKER_BIN_DIR
export XDG_RUNTIME_DIR=/run/user/${uid}
export DOCKER_HOST=unix:///run/user/${uid}/docker.sock
EOF
fi

chown "$user:$user" "$home/.profile"

# ---------------------------------------------------------------------------
# Add Symlinks
# ---------------------------------------------------------------------------

mkdir -p "$home/.local/bin/"
for cmd in ssh docker; do
    ln -sf "/usr/local/bin/por-favor" "$home/.local/bin/$cmd"
done
chown "$user:$user" "$home/.local/bin/"

# ---------------------------------------------------------------------------
# Verify daemon
# ---------------------------------------------------------------------------

log "Verifying Docker daemon"

runuser --user "$user" -- \
    env \
        HOME="$home" \
        USER="$user" \
        LOGNAME="$user" \
        PATH="$DOCKER_BIN_DIR:/usr/bin:/bin" \
        XDG_RUNTIME_DIR="$runtime_dir" \
        DBUS_SESSION_BUS_ADDRESS="$dbus_address" \
        DOCKER_HOST="unix://${runtime_dir}/docker.sock" \
        docker info >/dev/null

echo
echo "User onboarding complete."
echo
echo "User:        $user"
echo "UID:         $uid"
echo "Home:        $home"
echo "Docker host: unix://${runtime_dir}/docker.sock"
echo
echo "Test:"
echo "  sudo -iu $user"
echo "  docker info"
