#!/usr/bin/env bash
# Prepare a fresh Ubuntu 24.04 x86_64 server for Vlacky development
# (see docs/dev/linux-server.md). Local, idempotent setup in separate
# subcommands so no step can lock you out:
#
#   system     (root)  apt packages, unprivileged agents' user plus a
#                      separate sudo admin account (SSH keys merged, never
#                      overwritten), swap, unattended security upgrades,
#                      linger, Tailscale (install only; `tailscale up`
#                      stays interactive)
#   tools      (user)  Node.js, Godot + templates, optional Android SDK,
#                      clone to ~/git/vlacky, environment files
#   lock-ssh   (root)  Tailscale-only firewall + key-only SSH, refused
#                      unless this session provably arrives over Tailscale
#   check            read-only summary; non-zero on a missing required part
#
# --dry-run prints the actions of system/lock-ssh/tools without doing
# them (and without requiring root). --test-skip-effects additionally
# skips the effects that must never run in a shared test network
# namespace (swap activation, Tailscale install/service, firewall,
# sshd restart); test mode says so out loud. Never pipe this script
# from the network into a shell: run it from your clone.

set -euo pipefail

# --- Pinned downloads (verify before extracting anything) -------------
# Godot 4.7.2: SHA-512 values are the same pins as
# .github/workflows/build.yml (linux job) and release.yml, from the
# official SHA512-SUMS.txt of godotengine/godot and godot-builds.
GODOT_VERSION="4.7.2"
GODOT_LINUX_SHA512="9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65"
GODOT_TEMPLATES_SHA512="ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079"
# Node.js: latest v22 LTS at the time of writing; SHA-256 from the
# official https://nodejs.org/download/release/latest-v22.x/SHASUMS256.txt
# (node-v22.24.0-linux-x64.tar.gz). Ubuntu 24.04's own Node is too old
# for Relay, hence the official tarball.
NODE_VERSION="22.24.0"
NODE_LINUX_X64_SHA256="041b90ba23e6cdf953295aa9eb437e4eba1e161eb492d52b63c1860ae428a463"
# Android command-line tools 24.0 (latest stable in Google's official
# https://dl.google.com/android/repository/repository2-3.xml); the
# SHA-256 pin was computed from the downloaded zip and cross-checked
# against the SHA-1 recorded for it in that XML.
CMDLINE_TOOLS_ZIP="commandlinetools-linux-17093898_latest.zip"
CMDLINE_TOOLS_SHA256="c71a5ad028f8cd0ed744b0876beb0007f93d082a7ba3e215685bb2b6420da9d3"
ANDROID_PLATFORM="android-36"
ANDROID_BUILD_TOOLS="36.1.0"
ANDROID_NDK="29.0.14206865"
# Tailscale: official signed apt repository for Ubuntu noble
# (https://pkgs.tailscale.com/stable/ubuntu/noble.tailscale-keyring.list
# and noble.noarmor.gpg, as served by pkgs.tailscale.com).
TAILSCALE_KEY_URL="https://pkgs.tailscale.com/stable/ubuntu/noble.noarmor.gpg"
TAILSCALE_LIST_URL="https://pkgs.tailscale.com/stable/ubuntu/noble.tailscale-keyring.list"
REPO_URL="https://github.com/radimdvorak/vlacky.git"

# --- Defaults and option state ----------------------------------------
DRY_RUN=0
TEST_SKIP=0
USER_NAME="vlacky"
ADMIN_NAME=""
SWAP_GB=4
TIMEOUT_SCALE="4"
WITH_ANDROID=0
ACCEPT_ANDROID_LICENSES=0
SSHD_DROPIN="/etc/ssh/sshd_config.d/00-vlacky-lockdown.conf"

usage() {
    cat <<'EOF'
Usage: bash tools/server-setup.sh <system|tools|lock-ssh|check> [options]

  system     root; packages, user, SSH key, swap, unattended upgrades,
             linger, Tailscale install (never `tailscale up`)
  tools      the unprivileged user; Node, Godot, templates, optional
             Android SDK, clone, environment files
  lock-ssh   root; key-only SSH + Tailscale-only firewall, refused
             unless this SSH session arrives over Tailscale
  check      read-only summary; exits non-zero on a missing required part

Options:
  --user NAME            unprivileged agents' user (default: vlacky)
  --admin NAME           separate sudo admin account for SSH after
                         lockdown (default: the invoking SUDO_USER;
                         required when there is none, e.g. a root image)
  --swap-gb N            swap file size in GiB for system (default: 4;
                         0 = none; skipped when swap already exists)
  --timeout-scale N      VLACKY_TIMEOUT_SCALE for tools (default: 4;
                         finite number 1-10)
  --android              tools only: also install the Android SDK
  --accept-android-licenses
                         required with --android; accepts Google's
                         SDK licences for this user (sdkmanager --licenses)
  --dry-run              print the actions; change nothing, no root needed
  --test-skip-effects    test VMs only: skip swap activation, Tailscale
                         install, firewall and sshd restart (printed)
  -h, --help             this text
EOF
}

die() {
    echo "error: $*" >&2
    exit 1
}

die_usage() {
    echo "error: $*" >&2
    usage >&2
    exit 2
}

# Run a command, or only print it in dry-run mode.
run_cmd() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run]'
        printf ' %s' "$@"
        printf '\n'
    else
        "$@"
    fi
}

note() { printf '%s\n' "$*"; }

test_skip_note() {
    note "TEST-SKIP: $* (only because --test-skip-effects was given)"
}

validate_username() {
    case "$1" in
        ""|*[!a-z0-9_-]*)
            die_usage "invalid --user '$1' (lowercase letters, digits, '_' and '-' only)" ;;
    esac
    case "$1" in
        [a-z_]*)
            ;;
        *)
            die_usage "invalid --user '$1' (must start with a letter or '_')" ;;
    esac
    if [ "${#1}" -gt 32 ]; then
        die_usage "invalid --user '$1' (at most 32 characters)"
    fi
}

validate_swap_gb() {
    case "$1" in
        ''|*[!0-9]*)
            die_usage "invalid --swap-gb '$1' (integer 0-64)" ;;
    esac
    if [ "$1" -gt 64 ]; then
        die_usage "invalid --swap-gb '$1' (integer 0-64)"
    fi
}

validate_timeout_scale() {
    case "$1" in
        ""|*[!0-9.]*|*.*.*)
            die_usage "invalid --timeout-scale '$1' (finite number 1-10)" ;;
    esac
    awk -v v="$1" 'BEGIN { exit !(v >= 1 && v <= 10) }' \
        || die_usage "invalid --timeout-scale '$1' (finite number 1-10)"
}

parse_options() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --dry-run)
                DRY_RUN=1 ;;
            --test-skip-effects)
                TEST_SKIP=1 ;;
            --user)
                [ "$#" -ge 2 ] || die_usage "--user needs a value"
                USER_NAME="$2"
                validate_username "$USER_NAME"
                shift ;;
            --user=*)
                USER_NAME="${1#--user=}"
                validate_username "$USER_NAME" ;;
            --admin)
                [ "$#" -ge 2 ] || die_usage "--admin needs a value"
                ADMIN_NAME="$2"
                validate_username "$ADMIN_NAME"
                shift ;;
            --admin=*)
                ADMIN_NAME="${1#--admin=}"
                validate_username "$ADMIN_NAME" ;;
            --swap-gb)
                [ "$#" -ge 2 ] || die_usage "--swap-gb needs a value"
                SWAP_GB="$2"
                validate_swap_gb "$SWAP_GB"
                shift ;;
            --swap-gb=*)
                SWAP_GB="${1#--swap-gb=}"
                validate_swap_gb "$SWAP_GB" ;;
            --timeout-scale)
                [ "$#" -ge 2 ] || die_usage "--timeout-scale needs a value"
                TIMEOUT_SCALE="$2"
                validate_timeout_scale "$TIMEOUT_SCALE"
                shift ;;
            --timeout-scale=*)
                TIMEOUT_SCALE="${1#--timeout-scale=}"
                validate_timeout_scale "$TIMEOUT_SCALE" ;;
            --android)
                WITH_ANDROID=1 ;;
            --accept-android-licenses)
                ACCEPT_ANDROID_LICENSES=1 ;;
            -h|--help)
                usage
                exit 0 ;;
            *)
                die_usage "unknown option '$1'" ;;
        esac
        shift
    done
}

require_root() {
    if [ "$DRY_RUN" -eq 1 ]; then
        note "[dry-run] (a real run requires root here)"
        return 0
    fi
    if [ "${EUID:-$(id -u)}" -ne 0 ]; then
        die "must run as root (use sudo); nothing was changed"
    fi
}

require_ubuntu2404_x86_64() {
    if [ "$DRY_RUN" -eq 1 ]; then
        return 0
    fi
    local arch os_id os_version
    arch="$(uname -m)"
    os_id="$(. /etc/os-release && echo "$ID")"
    os_version="$(. /etc/os-release && echo "$VERSION_ID")"
    if [ "$arch" != "x86_64" ] || [ "$os_id" != "ubuntu" ] \
        || [ "$os_version" != "24.04" ]; then
        die "this setup targets Ubuntu 24.04 x86_64 only (found: $os_id $os_version $arch); nothing was changed"
    fi
}

user_home() {
    getent passwd "$1" 2>/dev/null | cut -d: -f6 || true
}

# Effective admin account: --admin wins, else the invoking SUDO_USER
# (never root). Empty when neither exists; callers decide whether
# that is an error (system/lock-ssh) or a warning (check).
resolve_admin_name() {
    if [ -n "$ADMIN_NAME" ]; then
        printf '%s\n' "$ADMIN_NAME"
    elif [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
        printf '%s\n' "$SUDO_USER"
    else
        printf '%s\n' ""
    fi
}

# A "plain" authorized_keys line: a bare key with no leading options
# (forced commands such as command="...", from=, no-pty and friends
# are restricting options this script must never copy, never trust
# as a login key, and never deduplicate against).
plain_key_filter() {
    # awk program: print the line when $1 is a plain key type and
    # $2 looks like base64 key material.
    printf '%s\n' '$1 ~ /^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp256|ecdsa-sha2-nistp384|ecdsa-sha2-nistp521|sk-ssh-ed25519@openssh.com|sk-ecdsa-sha2-nistp256@openssh.com)$/ && NF >= 2 && $2 ~ /^[A-Za-z0-9+\/=_-]+$/'
}

has_usable_key() {
    local file="$1"
    [ -f "$file" ] || return 1
    awk "$(plain_key_filter)" "$file" 2>/dev/null | grep -q .
}

# Merge plain keys from $1 into $2: existing lines of $2 (including
# keys its owner added later) stay verbatim and first; plain source
# keys missing by (type, material) are appended. Option-prefixed
# source lines are dropped. Returns non-zero when not one usable
# plain key remains. $2 need not exist.
merge_plain_keys() {
    local src="$1" dest="$2" tmp ids
    tmp="$(mktemp "${TMPDIR:-/tmp}/vlacky-keys-XXXXXXXX")"
    ids="$(mktemp "${TMPDIR:-/tmp}/vlacky-keyids-XXXXXXXX")"
    if [ -f "$dest" ]; then
        awk "$(plain_key_filter)" "$dest" 2>/dev/null \
            | cut -d' ' -f1,2 > "$ids" || true
    fi
    # A sentinel keeps NR==FNR simple when there are no existing ids.
    if [ ! -s "$ids" ]; then
        printf '__none__ __none__\n' > "$ids"
    fi
    {
        if [ -f "$dest" ]; then
            cat "$dest"
        fi
        awk '
            function plain() {
                return ($1 ~ /^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp256|ecdsa-sha2-nistp384|ecdsa-sha2-nistp521|sk-ssh-ed25519@openssh.com|sk-ecdsa-sha2-nistp256@openssh.com)$/) && NF >= 2 && $2 ~ /^[A-Za-z0-9+\/=_-]+$/
            }
            NR == FNR { seen[$1 " " $2] = 1; next }
            plain() { k = $1 " " $2; if (!(k in seen)) { seen[k] = 1; print } }
        ' "$ids" "$src"
    } > "$tmp" || true
    rm -f "$ids"
    if awk "$(plain_key_filter)" "$tmp" | grep -q .; then
        if [ -f "$dest" ] && cmp -s "$tmp" "$dest"; then
            rm -f "$tmp"
            return 0
        fi
        mv "$tmp" "$dest"
        return 0
    fi
    rm -f "$tmp"
    return 1
}

# Install $2's content to $1 (mode $3) only when it differs.
# $2 is a path to a prepared temporary file; callers chown as needed.
install_if_changed() {
    local dest="$1" tmp="$2" mode="${3:-0644}"
    if [ -f "$dest" ] && cmp -s "$tmp" "$dest"; then
        note "unchanged: $dest"
        return 0
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] install -m %s %s %s\n' "$mode" "$tmp" "$dest"
        return 0
    fi
    note "write: $dest"
    install -m "$mode" "$tmp" "$dest"
}

# Download $1 to $2 and verify its $3 hash ($4) before returning.
download_verified() {
    local url="$1" dest="$2" algo="$3" hash="$4" tmp
    tmp="$(mktemp "${TMPDIR:-/tmp}/vlacky-download-XXXXXXXX")"
    note "download: $url"
    curl --fail --silent --show-error --location --retry 3 \
        --output "$tmp" "$url"
    printf '%s  %s\n' "$hash" "$tmp" | "${algo}sum" --check --status \
        || die "checksum mismatch for $url (downloaded file kept at $tmp)"
    mv "$tmp" "$dest"
}

# In test mode, keep apt from starting services (notably sshd) in a
# shared network namespace while system packages are installed.
POLICY_RCD_BACKUP=""
policy_rcd_install() {
    POLICY_RCD_BACKUP=""
    if [ -e /usr/sbin/policy-rc.d ]; then
        POLICY_RCD_BACKUP="$(mktemp "${TMPDIR:-/tmp}/vlacky-policy-rcd-backup-XXXXXXXX")"
        cp /usr/sbin/policy-rc.d "$POLICY_RCD_BACKUP"
    fi
    printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d
    chmod +x /usr/sbin/policy-rc.d
}

policy_rcd_restore() {
    if [ -n "$POLICY_RCD_BACKUP" ] && [ -f "$POLICY_RCD_BACKUP" ]; then
        cp "$POLICY_RCD_BACKUP" /usr/sbin/policy-rc.d
        rm -f "$POLICY_RCD_BACKUP"
    else
        rm -f /usr/sbin/policy-rc.d
    fi
}

# --- system (root) ------------------------------------------------------

system_packages() {
    # What the Python tools, doctor, Linux export and Android build
    # actually need (docs/dev/linux-wsl.md), plus the server pieces.
    printf '%s\n' \
        ca-certificates curl gnupg git python3 unzip jq xvfb xauth \
        libgl1-mesa-dri gh openjdk-17-jdk-headless openssh-server ufw \
        unattended-upgrades sudo procps iproute2
}

system_apt_install() {
    local restore_policy=0
    if [ "$TEST_SKIP" -eq 1 ] && [ "$DRY_RUN" -eq 0 ]; then
        policy_rcd_install
        restore_policy=1
        trap policy_rcd_restore EXIT
    fi
    run_cmd apt-get update
    # shellcheck disable=SC2046
    run_cmd apt-get install -y --no-install-recommends $(system_packages)
    if [ "$restore_policy" -eq 1 ]; then
        trap - EXIT
        policy_rcd_restore
        # policy-rc.d does not stop preset-enabled socket activation
        # from starting ssh at the next boot of a shared-netns test
        # distro; disable the units outright in test mode.
        systemctl disable --now ssh.socket ssh.service >/dev/null 2>&1 || true
        test_skip_note "ssh.socket/ssh.service enablement (test mode only)"
    fi
}

system_create_account() {
    local name="$1" is_admin="$2" home
    if id "$name" >/dev/null 2>&1; then
        note "user exists: $name"
    else
        run_cmd useradd --create-home --shell /bin/bash "$name"
    fi
    if [ "$is_admin" -eq 1 ]; then
        # Sudo group only. This script never writes a NOPASSWD sudoers
        # rule; a passwordless rule an image already ships stays the
        # image's own choice. A script-created admin starts with a
        # locked password: set one interactively (passwd <admin>) in
        # a root session before relying on sudo (see the server doc).
        run_cmd usermod -aG sudo "$name"
    fi
    if [ "$DRY_RUN" -eq 0 ]; then
        usermod --shell /bin/bash "$name" \
            || die "could not set the shell of $name to /bin/bash"
        # Locked password by construction: no password login. The
        # agents' user also gets no sudo membership at all.
        home="$(user_home "$name")"
        [ -n "$home" ] || die "no home directory for $name in passwd"
        mkdir -p "$home/.ssh"
        chmod 700 "$home/.ssh"
        chown "$name" "$home/.ssh"
    fi
}

system_keys_for() {
    local name="$1" home src=""
    home="$(user_home "$name")"
    if [ -z "$home" ]; then
        home="/home/$name"
    fi
    if [ -n "${SUDO_USER:-}" ] && [ -s "/home/$SUDO_USER/.ssh/authorized_keys" ]; then
        src="/home/$SUDO_USER/.ssh/authorized_keys"
    elif [ -s /root/.ssh/authorized_keys ]; then
        src="/root/.ssh/authorized_keys"
    fi
    if [ -z "$src" ]; then
        if [ "$DRY_RUN" -eq 1 ]; then
            printf '[dry-run] merge plain SSH keys from /root/.ssh or the invoking sudo user into %s/.ssh/authorized_keys (none found right now)\n' "$home"
            return 0
        fi
        die "no authorized_keys found in /root/.ssh or the invoking sudo user's ~/.ssh to copy; add your public key there first (never a private key)"
    fi
    note "SSH key source for $name: $src (contents are not printed)"
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] merge plain keys from %s into %s/.ssh/authorized_keys (existing keys kept, option-prefixed lines dropped)\n' \
            "$src" "$home"
        return 0
    fi
    merge_plain_keys "$src" "$home/.ssh/authorized_keys" \
        || die "no usable plain SSH key for $name in $src or $home/.ssh/authorized_keys; refusing to leave the account without a login key (keys with forced commands/options do not count)"
    chown "$name" "$home/.ssh/authorized_keys"
    chmod 700 "$home/.ssh"
    chmod 600 "$home/.ssh/authorized_keys"
}

system_swap() {
    if [ "$TEST_SKIP" -eq 1 ]; then
        test_skip_note "swap file creation and activation"
        return 0
    fi
    if [ "$SWAP_GB" -eq 0 ]; then
        note "swap disabled by --swap-gb 0"
        return 0
    fi
    if command -v swapon >/dev/null 2>&1 \
        && [ -n "$(swapon --show=NAME --noheadings 2>/dev/null)" ]; then
        note "swap already active; skipping"
        return 0
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] create and activate a %s GiB swap file at /swapfile\n' "$SWAP_GB"
        return 0
    fi
    if [ ! -f /swapfile ]; then
        if ! fallocate -l "${SWAP_GB}G" /swapfile 2>/dev/null; then
            dd if=/dev/zero of=/swapfile bs=1M count="$((SWAP_GB * 1024))" status=none
        fi
    fi
    chmod 600 /swapfile
    if ! blkid -o value -s TYPE /swapfile 2>/dev/null | grep -qx swap; then
        mkswap /swapfile >/dev/null
    fi
    if ! grep -qxF '/swapfile none swap sw 0 0' /etc/fstab; then
        echo '/swapfile none swap sw 0 0' >> /etc/fstab
    fi
    swapon /swapfile || note "swap file exists but swapon failed (already active?)"
}

system_unattended() {
    local tmp
    tmp="$(mktemp "${TMPDIR:-/tmp}/vlacky-auto-upgrades-XXXXXXXX")"
    cat > "$tmp" <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
APT::Periodic::Unattended-Upgrade "1";
EOF
    install_if_changed /etc/apt/apt.conf.d/20auto-upgrades "$tmp" 0644
    rm -f "$tmp"
    if [ "$TEST_SKIP" -eq 1 ]; then
        test_skip_note "enabling unattended-upgrades.service"
    else
        run_cmd systemctl enable unattended-upgrades.service
    fi
}

system_tailscale() {
    local tmp_key tmp_list
    tmp_key="$(mktemp "${TMPDIR:-/tmp}/vlacky-ts-key-XXXXXXXX")"
    tmp_list="$(mktemp "${TMPDIR:-/tmp}/vlacky-ts-list-XXXXXXXX")"
    if [ "$DRY_RUN" -eq 0 ]; then
        curl --fail --silent --show-error --location --retry 3 \
            --output "$tmp_key" "$TAILSCALE_KEY_URL"
        curl --fail --silent --show-error --location --retry 3 \
            --output "$tmp_list" "$TAILSCALE_LIST_URL"
    else
        printf '[dry-run] curl -o <keyring> %s\n' "$TAILSCALE_KEY_URL"
        printf '[dry-run] curl -o <sources> %s\n' "$TAILSCALE_LIST_URL"
        : > "$tmp_key"
        : > "$tmp_list"
    fi
    install_if_changed /usr/share/keyrings/tailscale-archive-keyring.gpg "$tmp_key" 0644
    install_if_changed /etc/apt/sources.list.d/tailscale.list "$tmp_list" 0644
    rm -f "$tmp_key" "$tmp_list"
    if [ "$TEST_SKIP" -eq 1 ]; then
        test_skip_note "tailscale package install and service enable"
        return 0
    fi
    run_cmd apt-get update
    run_cmd apt-get install -y --no-install-recommends tailscale
    run_cmd systemctl enable tailscaled.service
    if [ "$DRY_RUN" -eq 0 ]; then
        note "Tailscale is installed but NOT connected. Connect it interactively:"
        note "  tailscale up"
    fi
}

cmd_system() {
    local admin
    admin="$(resolve_admin_name)"
    if [ "$USER_NAME" = "root" ]; then
        die_usage "--user must be the unprivileged agents' user, not root"
    fi
    if [ -n "$admin" ] && [ "$admin" = "root" ]; then
        die_usage "--admin must be a separate non-root account"
    fi
    if [ -n "$admin" ] && [ "$admin" = "$USER_NAME" ]; then
        die_usage "--admin must differ from the agents' user (--user $USER_NAME)"
    fi
    if [ -z "$admin" ] && [ "$DRY_RUN" -eq 0 ]; then
        die_usage "--admin NAME is required when not run via sudo (no SUDO_USER): name the separate sudo account that keeps SSH administration after lockdown"
    fi
    if [ -z "$admin" ]; then
        admin="admin"
    fi
    require_root
    require_ubuntu2404_x86_64
    if [ "$TEST_SKIP" -eq 1 ]; then
        note "TEST MODE: swap activation, Tailscale install/service, service"
        note "starts during apt and unattended-upgrades enable are skipped."
    fi
    system_apt_install
    system_create_account "$USER_NAME" 0
    system_create_account "$admin" 1
    system_keys_for "$USER_NAME"
    system_keys_for "$admin"
    system_swap
    system_unattended
    if [ "$DRY_RUN" -eq 0 ]; then
        run_cmd loginctl enable-linger "$USER_NAME" \
            || die "loginctl enable-linger failed (is systemd running?)"
    else
        printf '[dry-run] loginctl enable-linger %s\n' "$USER_NAME"
    fi
    system_tailscale
    note "system done. Next: interactively run 'tailscale up', test a key"
    note "login as $USER_NAME over Tailscale, then (as that user) run:"
    note "  bash tools/server-setup.sh tools --android --accept-android-licenses"
}

# --- tools (the unprivileged user) --------------------------------------

tools_node() {
    local dest="$HOME/opt/node-v$NODE_VERSION" tmpdir archive
    if [ -x "$dest/bin/node" ] \
        && [ "$("$dest/bin/node" --version 2>/dev/null)" = "v$NODE_VERSION" ]; then
        note "unchanged: Node $NODE_VERSION ($dest/bin/node)"
        return 0
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] download, verify (SHA-256) and unpack Node v%s to %s\n' \
            "$NODE_VERSION" "$dest"
        return 0
    fi
    tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/vlacky-node-XXXXXXXX")"
    archive="$tmpdir/node-v$NODE_VERSION-linux-x64.tar.gz"
    download_verified \
        "https://nodejs.org/dist/v$NODE_VERSION/node-v$NODE_VERSION-linux-x64.tar.gz" \
        "$archive" sha256 "$NODE_LINUX_X64_SHA256"
    mkdir -p "$HOME/opt" "$tmpdir/extract"
    tar -xzf "$archive" -C "$tmpdir/extract"
    rm -rf "$dest"
    mv "$tmpdir/extract/node-v$NODE_VERSION-linux-x64" "$dest"
    rm -rf "$tmpdir"
    "$dest/bin/node" --version
}

tools_godot() {
    local name="Godot_v${GODOT_VERSION}-stable_linux.x86_64"
    local dest="$HOME/opt/godot-${GODOT_VERSION}/$name"
    local tmpdir archive
    if [ -x "$dest" ] \
        && "$dest" --version 2>/dev/null | grep -q "^${GODOT_VERSION}\.stable\."; then
        note "unchanged: Godot $GODOT_VERSION ($dest)"
        return 0
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] download, verify (SHA-512) and unpack Godot %s to %s\n' \
            "$GODOT_VERSION" "$dest"
        return 0
    fi
    tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/vlacky-godot-XXXXXXXX")"
    archive="$tmpdir/$name.zip"
    download_verified \
        "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/$name.zip" \
        "$archive" sha512 "$GODOT_LINUX_SHA512"
    mkdir -p "$(dirname "$dest")"
    unzip -q -o "$archive" -d "$(dirname "$dest")"
    chmod +x "$dest"
    rm -rf "$tmpdir"
    "$dest" --version
}

tools_templates() {
    local dest="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/${GODOT_VERSION}.stable"
    local tmpdir archive member
    local needed=(
        linux_release.x86_64 linux_debug.x86_64
        android_debug.apk android_release.apk android_source.zip
    )
    local missing=0
    for member in "${needed[@]}"; do
        [ -f "$dest/$member" ] || missing=1
    done
    if [ "$missing" -eq 0 ]; then
        note "unchanged: export templates ($dest)"
        return 0
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] download, verify (SHA-512) and unpack export templates to %s\n' "$dest"
        return 0
    fi
    tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/vlacky-templates-XXXXXXXX")"
    archive="$tmpdir/Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
    download_verified \
        "https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" \
        "$archive" sha512 "$GODOT_TEMPLATES_SHA512"
    mkdir -p "$dest"
    unzip -jq "$archive" \
        templates/linux_release.x86_64 templates/linux_debug.x86_64 \
        templates/android_debug.apk templates/android_release.apk \
        templates/android_source.zip \
        -d "$dest"
    rm -rf "$tmpdir"
    note "export templates installed: $dest"
}

detect_java_home() {
    local candidate=""
    for candidate in /usr/lib/jvm/java-17-openjdk-amd64 /usr/lib/jvm/*17*; do
        if [ -x "$candidate/bin/java" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

tools_android() {
    local sdk="$HOME/Android/Sdk"
    local manager="$sdk/cmdline-tools/latest/bin/sdkmanager"
    local tmpdir archive java_home=""
    if [ -f "$manager" ]; then
        note "unchanged: Android command-line tools ($sdk)"
    elif [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] download, verify (SHA-256) and unpack command-line tools to %s\n' "$sdk"
    else
        tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/vlacky-cmdline-XXXXXXXX")"
        archive="$tmpdir/$CMDLINE_TOOLS_ZIP"
        download_verified \
            "https://dl.google.com/android/repository/$CMDLINE_TOOLS_ZIP" \
            "$archive" sha256 "$CMDLINE_TOOLS_SHA256"
        mkdir -p "$sdk/cmdline-tools"
        unzip -q -o "$archive" -d "$tmpdir/unpacked"
        mv "$tmpdir/unpacked/cmdline-tools" "$sdk/cmdline-tools/latest"
        rm -rf "$tmpdir"
        note "Android command-line tools installed: $sdk/cmdline-tools/latest"
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] sdkmanager --licenses (accepted via flag), then install platform-tools, platforms;%s, build-tools;%s, ndk;%s\n' \
            "$ANDROID_PLATFORM" "$ANDROID_BUILD_TOOLS" "$ANDROID_NDK"
        return 0
    fi
    java_home="$(detect_java_home || true)"
    if [ -n "$java_home" ]; then
        export JAVA_HOME="$java_home"
    fi
    note "accepting Android SDK licences for this user (sdkmanager --licenses)..."
    # Judge only sdkmanager: with pipefail off, `yes` dying by SIGPIPE
    # (141) once sdkmanager exits without reading all input must not
    # fail the step, and the || context keeps set -e from exiting on
    # the pipeline before the status is recorded.
    local licenses_status=0
    set +o pipefail
    yes | "$manager" --sdk_root="$sdk" --licenses >/dev/null 2>&1 \
        || licenses_status=$?
    set -o pipefail
    if [ "$licenses_status" -ne 0 ]; then
        die "sdkmanager --licenses failed (exit $licenses_status)"
    fi
    "$manager" --sdk_root="$sdk" \
        "platform-tools" \
        "platforms;$ANDROID_PLATFORM" \
        "build-tools;$ANDROID_BUILD_TOOLS" \
        "ndk;$ANDROID_NDK" \
        || die "sdkmanager install failed"
    note "Android SDK installed: $sdk"
}

tools_clone() {
    local repo="$HOME/git/vlacky"
    if [ -d "$repo/.git" ] && [ -f "$repo/tools/vlacky.py" ]; then
        if [ -n "$(git -C "$repo" status --porcelain 2>/dev/null)" ]; then
            note "clone exists with local changes; leaving it untouched: $repo"
        elif [ "$DRY_RUN" -eq 1 ]; then
            printf '[dry-run] git -C %s pull --ff-only\n' "$repo"
        else
            git -C "$repo" pull --ff-only
        fi
        return 0
    fi
    if [ -e "$repo" ]; then
        die "$repo exists but is not a Vlacky clone; move it aside first"
    fi
    run_cmd git clone "$REPO_URL" "$repo"
}

tools_env_files() {
    local godot="$HOME/opt/godot-${GODOT_VERSION}/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
    local node_bin="$HOME/opt/node-v$NODE_VERSION/bin"
    local java_home=""
    java_home="$(detect_java_home || true)"
    local env_dir="$HOME/.config/vlacky"
    local env_sh="$env_dir/env.sh"
    local env_d="$HOME/.config/environment.d/90-vlacky.conf"
    local tmp_sh tmp_d
    tmp_sh="$(mktemp "${TMPDIR:-/tmp}/vlacky-env-sh-XXXXXXXX")"
    tmp_d="$(mktemp "${TMPDIR:-/tmp}/vlacky-env-d-XXXXXXXX")"
    {
        printf '# Generated by tools/server-setup.sh tools. Sourced by login shells.\n'
        printf 'export GODOT_CONSOLE=%s\n' "$godot"
        printf 'export ANDROID_HOME=%s\n' "$HOME/Android/Sdk"
        if [ -n "$java_home" ]; then
            printf 'export JAVA_HOME=%s\n' "$java_home"
        fi
        printf 'export VLACKY_TIMEOUT_SCALE=%s\n' "$TIMEOUT_SCALE"
        printf 'export PATH="%s:%s:$PATH"\n' "$node_bin" "$HOME/.local/bin"
    } > "$tmp_sh"
    {
        printf '# Generated by tools/server-setup.sh tools. Read by the systemd\n'
        printf '# user manager, so user services (Relay/agents) inherit these.\n'
        printf 'GODOT_CONSOLE=%s\n' "$godot"
        printf 'ANDROID_HOME=%s\n' "$HOME/Android/Sdk"
        if [ -n "$java_home" ]; then
            printf 'JAVA_HOME=%s\n' "$java_home"
        fi
        printf 'VLACKY_TIMEOUT_SCALE=%s\n' "$TIMEOUT_SCALE"
        # Fixed suffix (not the invoking shell's PATH) so re-runs are stable.
        printf 'PATH=%s:%s:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin\n' \
            "$node_bin" "$HOME/.local/bin"
    } > "$tmp_d"
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] write %s and %s, source the first from ~/.profile,\n' "$env_sh" "$env_d"
        printf '[dry-run] and apply them to the running user manager with systemctl --user set-environment\n'
        rm -f "$tmp_sh" "$tmp_d"
        return 0
    fi
    mkdir -p "$env_dir" "$HOME/.config/environment.d"
    install_if_changed "$env_sh" "$tmp_sh" 0644
    install_if_changed "$env_d" "$tmp_d" 0644
    rm -f "$tmp_sh" "$tmp_d"
    # Login shells: source the env file from ~/.profile (guarded block).
    if ! grep -q '^# >>> vlacky server env >>>' "$HOME/.profile" 2>/dev/null; then
        {
            printf '\n# >>> vlacky server env >>>\n'
            printf '[ -f "$HOME/.config/vlacky/env.sh" ] && . "$HOME/.config/vlacky/env.sh"\n'
            printf '# <<< vlacky server env <<<\n'
        } >> "$HOME/.profile"
        note "write: login-shell block in $HOME/.profile"
    else
        note "unchanged: login-shell block in $HOME/.profile"
    fi
    # The running user manager (Relay/agents are started by it, not by
    # a login shell): apply immediately; environment.d above makes the
    # same values survive a manager restart (for example at boot with
    # linger enabled).
    local -a env_args=(
        "GODOT_CONSOLE=$godot"
        "ANDROID_HOME=$HOME/Android/Sdk"
        "VLACKY_TIMEOUT_SCALE=$TIMEOUT_SCALE"
        "PATH=$node_bin:$HOME/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
    )
    if [ -n "$java_home" ]; then
        env_args+=("JAVA_HOME=$java_home")
    fi
    if systemctl --user set-environment "${env_args[@]}" 2>/dev/null; then
        note "applied to the running systemd user manager"
    else
        note "warning: could not reach the systemd user manager now;"
        note "  environment.d will apply at its next start. Check with:"
        note "  systemctl --user status"
    fi
}

cmd_tools() {
    if [ "$WITH_ANDROID" -eq 1 ] && [ "$ACCEPT_ANDROID_LICENSES" -ne 1 ]; then
        die_usage "--android requires --accept-android-licenses (Google SDK licences for this user)"
    fi
    if [ "$DRY_RUN" -eq 0 ] && [ "${EUID:-$(id -u)}" -eq 0 ]; then
        die "run tools as the unprivileged user, not as root (for example: sudo -u $USER_NAME bash tools/server-setup.sh tools ...)"
    fi
    tools_node
    tools_godot
    tools_templates
    if [ "$WITH_ANDROID" -eq 1 ]; then
        tools_android
    fi
    tools_clone
    tools_env_files
    note "tools done. Verify in a fresh login shell:"
    note "  python3 ~/git/vlacky/tools/vlacky.py doctor"
    if [ "$WITH_ANDROID" -eq 1 ]; then
        note "  python3 ~/git/vlacky/tools/vlacky.py doctor --android"
    fi
    note "Relay and the agent CLIs are manual steps (see docs/dev/linux-server.md)."
}

# --- lock-ssh (root, Tailscale-only) ------------------------------------

lock_ssh_undo_instructions() {
    cat <<EOF
To undo this lockdown from the provider's rescue console (root shell
on the server console, no SSH needed):
  1. rm -f $SSHD_DROPIN
  2. ufw disable            # the public port returns to the distro
                            # default; tighten it in the provider
                            # panel if you want it closed
  3. systemctl reload ssh   # or: systemctl restart ssh
  4. check that key login works again before closing the console
EOF
}

# 100.64.0.0/10 (Tailscale IPv4) or fd7a:115c:a1e0::/48 (Tailscale IPv6)
client_ip_is_tailscale() {
    local ip="$1" o1 o2
    case "$ip" in
        fd7a:115c:a1e0:*)
            return 0 ;;
        *.*.*.*)
            o1="${ip%%.*}"
            o2="$(printf '%s' "$ip" | cut -d. -f2)"
            case "$o1" in
                ''|*[!0-9]*) return 1 ;;
            esac
            case "$o2" in
                ''|*[!0-9]*) return 1 ;;
            esac
            [ "$o1" -eq 100 ] && [ "$o2" -ge 64 ] && [ "$o2" -le 127 ]
            return ;;
        *)
            return 1 ;;
    esac
}

# Read one field of `tailscale status --json` with jq (real output
# format: e.g. "BackendState": "Running" — note the space, which a
# grep pattern must not assume). Prints empty when tailscale/jq/the
# field is unavailable; never fails the caller (see the audit note
# in cmd_check: under set -e + pipefail an unguarded substitution
# here used to end the script silently).
ts_json_field() {
    local expr="$1"
    if command -v tailscale >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        tailscale status --json 2>/dev/null | jq -r "$expr // empty" 2>/dev/null || true
    fi
}

# The admin account can sudo: sudo-group membership, or a sudoers
# rule `sudo -l -U` can verify (looked at as root on the real path).
# Note: `sudo -l -U` exits 0 even for "is not allowed" when run as
# root, so the verdict must come from its output text.
admin_sudo_ok() {
    local name="$1"
    if id -nG "$name" 2>/dev/null | tr ' ' '\n' | grep -qx sudo; then
        return 0
    fi
    sudo -n -l -U "$name" 2>/dev/null | grep -q "may run the following commands"
}

# Client address of the SSH session this script runs in, derived
# from the process tree — never from SSH_CONNECTION alone: sudo
# strips that variable, and a spoofable variable proves nothing.
# Walk parents to the session sshd, then read its socket peer with
# ss. Fails closed (non-zero, no output) when no sshd ancestor or
# no matching socket exists: local consoles, tmux panes detached
# from their session and `tailscale ssh` sessions all refuse.
# Real formats taken from ps/ss themselves: ps -o ppid=,comm= and
# `ss -tnp` lines ending in users:(("sshd",pid=N,fd=M)).
session_client_ip() {
    local pid="$$" ppid comm sid_pid="" peer addr="" hops=0
    local ps_line=""
    while [ "$pid" -gt 1 ] && [ "$hops" -lt 40 ]; do
        ps_line="$(ps -o ppid= -o comm= -p "$pid" 2>/dev/null || true)"
        [ -n "$ps_line" ] || return 1
        read -r ppid comm <<< "$ps_line"
        if [ "$comm" = "sshd" ]; then
            sid_pid="$pid"
            break
        fi
        case "$ppid" in
            ''|*[!0-9]*) return 1 ;;
        esac
        pid="$ppid"
        hops=$((hops + 1))
    done
    [ -n "$sid_pid" ] || return 1
    # Peer = the second host:port token on the sshd line. Field
    # positions are not stable (the state filter drops the State
    # column in this iproute2), token shape is.
    peer="$(ss -tnp state established 2>/dev/null \
        | awk -v p="pid=$sid_pid," '
            index($0, p) {
                for (i = 1; i <= NF; i++) {
                    if ($i ~ /:[0-9]+$/ && $i !~ /^users:/) {
                        n++
                        if (n == 2) { print $i; exit }
                    }
                }
            }' || true)"
    [ -n "$peer" ] || return 1
    case "$peer" in
        \[*)
            addr="${peer#\[}"
            addr="${addr%%\]*}"
            ;;
        *)
            addr="${peer%:*}"
            ;;
    esac
    [ -n "$addr" ] || return 1
    printf '%s\n' "$addr"
}

cmd_lock_ssh() {
    local home admin_home admin client_ip=""
    # Proofs first (also in dry-run, so refusals are testable):
    # Tailscale must be installed and up...
    command -v tailscale >/dev/null 2>&1 \
        || die "tailscale is not installed; run the system step first"
    if ! tailscale status >/dev/null 2>&1; then
        die "tailscale is not up ('tailscale status' failed); refusing to lock SSH"
    fi
    # ...a node-key expiry would silently cut this path later: warn
    # loudly (disable expiry in the Tailscale admin console first).
    local key_expiry=""
    key_expiry="$(ts_json_field '.Self.KeyExpiry')"
    if [ -n "$key_expiry" ] && [ "$key_expiry" != "0001-01-01T00:00:00Z" ]; then
        note "WARNING: this node's Tailscale key expires at $key_expiry."
        note "WARNING: disable key expiry for this server in the Tailscale"
        note "WARNING: admin console before locking SSH down (see the doc:"
        note "WARNING: after expiry the node leaves the tailnet and only the"
        note "WARNING: provider rescue console can bring it back)."
    fi
    # ...and this session must provably arrive over Tailscale.
    if ! client_ip="$(session_client_ip)"; then
        die "cannot prove this session arrives over SSH (no sshd ancestor/socket found; SSH_CONNECTION is deliberately not trusted and sudo strips it anyway); refusing to lock SSH. Run this from a fresh OpenSSH shell over the Tailscale address, not a console, tmux pane or 'tailscale ssh' session"
    fi
    if ! client_ip_is_tailscale "$client_ip"; then
        die "this SSH session's client address $client_ip is not a Tailscale address; refusing to lock SSH"
    fi
    # ...the separate admin account must exist, keep sudo and a key,
    # so administration survives PermitRootLogin no.
    admin="$(resolve_admin_name)"
    if [ -z "$admin" ]; then
        die "no admin account named: pass --admin NAME (the separate sudo account that keeps SSH after lockdown)"
    fi
    if [ "$admin" = "root" ] || [ "$admin" = "$USER_NAME" ] || [ "$USER_NAME" = "root" ]; then
        die "admin ($admin), agents' user ($USER_NAME) and root must be three different accounts (admin is not root and not the agents' user); refusing to lock SSH"
    fi
    if ! id "$admin" >/dev/null 2>&1; then
        die "admin account $admin does not exist; refusing to lock SSH"
    fi
    if ! admin_sudo_ok "$admin"; then
        die "admin account $admin has no sudo (not in the sudo group and no verifiable sudoers rule); refusing to lock SSH"
    fi
    admin_home="$(user_home "$admin")"
    if [ -z "$admin_home" ] || ! has_usable_key "$admin_home/.ssh/authorized_keys"; then
        die "admin account $admin has no usable plain SSH key in $admin_home/.ssh/authorized_keys; refusing to lock SSH"
    fi
    home="$(user_home "$USER_NAME")"
    if [ -z "$home" ] || ! has_usable_key "$home/.ssh/authorized_keys"; then
        die "user $USER_NAME has no usable plain SSH key in $home/.ssh/authorized_keys; refusing to lock SSH"
    fi
    note "proofs ok: Tailscale up, this session is from $client_ip, admin $admin (sudo, key), $USER_NAME (key)"
    require_root

    local tmp backup=""
    tmp="$(mktemp "${TMPDIR:-/tmp}/vlacky-sshd-dropin-XXXXXXXX")"
    {
        cat <<'EOF'
# Managed by vlacky server-setup.sh lock-ssh. Key-only SSH for the
# admin and agents' accounts only; root and password login off.
# Undo instructions are printed by the script and documented in
# docs/dev/linux-server.md. The 00- prefix wins by first-match order.
PasswordAuthentication no
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
PubkeyAuthentication yes
AuthenticationMethods publickey
PermitRootLogin no
PermitEmptyPasswords no
EOF
        printf 'AllowUsers %s %s\n' "$admin" "$USER_NAME"
    } > "$tmp"
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] install -m 0644 %s %s\n' "$tmp" "$SSHD_DROPIN"
        sed 's/^/[dry-run] sshd: /' "$tmp"
        printf '[dry-run] sshd -t must pass, then reload ssh (socket-activated on Ubuntu 24.04)\n'
        printf '[dry-run] ufw allow in on tailscale0; ufw default deny incoming; ufw default allow outgoing; ufw --force enable\n'
        rm -f "$tmp"
        lock_ssh_undo_instructions
        return 0
    fi
    mkdir -p "$(dirname "$SSHD_DROPIN")"
    if [ -f "$SSHD_DROPIN" ] && ! cmp -s "$tmp" "$SSHD_DROPIN"; then
        backup="${SSHD_DROPIN}.bak"
        cp "$SSHD_DROPIN" "$backup"
        note "previous drop-in backed up: $backup"
    fi
    install_if_changed "$SSHD_DROPIN" "$tmp" 0644
    rm -f "$tmp"
    # sshd -t wants the privilege-separation directory; a freshly
    # installed openssh-server may not have had tmpfiles create it yet.
    if [ ! -d /run/sshd ]; then
        install -d -m 0755 /run/sshd
    fi
    if ! sshd -t; then
        note "sshd -t failed; rolling the drop-in back"
        if [ -n "$backup" ]; then
            cp "$backup" "$SSHD_DROPIN"
        else
            rm -f "$SSHD_DROPIN"
        fi
        die "sshd configuration is invalid; lockdown not applied"
    fi
    if [ "$TEST_SKIP" -eq 1 ]; then
        test_skip_note "sshd reload and all ufw changes (drop-in written and validated only)"
    else
        # Ubuntu 24.04 ssh is socket-activated: reloading the service
        # is enough, the listening socket stays with systemd.
        if systemctl is-active --quiet ssh.socket 2>/dev/null; then
            systemctl reload ssh.service \
                || die "systemctl reload ssh.service failed; drop-in is in place but not loaded"
        else
            systemctl reload ssh.service 2>/dev/null \
                || systemctl restart ssh.service \
                || die "could not reload/restart ssh.service"
        fi
        if [ -f /etc/default/ufw ] && grep -q '^IPV6=' /etc/default/ufw; then
            sed -i 's/^IPV6=.*/IPV6=yes/' /etc/default/ufw
        fi
        # Allow Tailscale first, only then deny and enable: no step in
        # this order can cut off the Tailscale session we came from.
        ufw allow in on tailscale0
        ufw default deny incoming
        ufw default allow outgoing
        ufw --force enable
    fi
    if [ "$TEST_SKIP" -eq 1 ]; then
        note "Drop-in is in place and validated; SSH becomes key-only (no"
        note "password, no root login) only after the skipped reload, and the"
        note "firewall was not touched."
    else
        note "SSH is now key-only (no password, no root login) and the firewall"
        note "allows incoming traffic on tailscale0 only (IPv4 and IPv6)."
    fi
    lock_ssh_undo_instructions
}

# --- check (read-only) ----------------------------------------------------

check_fail=0

check_line() {
    local status="$1" name="$2" detail="$3"
    if [ "$status" = "FAIL" ]; then
        check_fail=1
    fi
    printf '[%s] %s: %s\n' "$status" "$name" "$detail"
}

# Audit note (set -e + pipefail): every command substitution below
# that pipes through grep/head/awk either runs in a condition or is
# guarded with || true, so a failing probe (tailscale down, missing
# binary output, ...) degrades to a WARN/FAIL line instead of ending
# the script silently mid-summary.
cmd_check() {
    local home repo doctor_args="" admin admin_home=""
    home="$(user_home "$USER_NAME")"
    if [ -z "$home" ]; then
        home="$HOME"
    fi
    repo="$home/git/vlacky"

    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        check_line PASS os "$(. /etc/os-release && printf '%s %s (%s)' "$NAME" "$VERSION_ID" "$(uname -m)")"
    else
        check_line FAIL os "no /etc/os-release"
    fi

    if [ -x "$home/opt/node-v$NODE_VERSION/bin/node" ]; then
        local node_version
        node_version="$("$home/opt/node-v$NODE_VERSION/bin/node" --version 2>/dev/null || true)"
        case "$node_version" in
            v22.*|v23.*|v2[4-9].*|v[3-9][0-9].*)
                check_line PASS node "$node_version ($home/opt/node-v$NODE_VERSION/bin/node)" ;;
            "")
                check_line FAIL node "node binary present but --version failed" ;;
            *)
                check_line FAIL node "$node_version is older than the required Node 22+" ;;
        esac
    else
        check_line FAIL node "Node $NODE_VERSION not installed under $home/opt (run the tools step)"
    fi

    local godot="$home/opt/godot-${GODOT_VERSION}/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
    if [ -x "$godot" ]; then
        check_line PASS godot "$("$godot" --version 2>/dev/null | head -1 || true)"
    else
        check_line FAIL godot "Godot $GODOT_VERSION not found at $godot (run the tools step)"
    fi

    if command -v git >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
        check_line PASS tools "$(git --version 2>/dev/null | head -1 || true); $(python3 --version 2>&1 || true)"
    else
        check_line FAIL tools "git and/or python3 missing from PATH"
    fi

    local disk_free mem_total swap_state="none"
    disk_free="$(df -h "$home" 2>/dev/null | awk 'NR==2 {print $4" free of "$2}' || true)"
    check_line PASS disk "${disk_free:-unknown} on $home"
    mem_total="$(awk '/^MemTotal/ {printf "%d MB", $2/1024}' /proc/meminfo 2>/dev/null || true)"
    check_line PASS memory "${mem_total:-unknown}"
    if command -v swapon >/dev/null 2>&1 \
        && [ -n "$(swapon --show=NAME --noheadings 2>/dev/null)" ]; then
        swap_state="$(swapon --show=NAME,SIZE --noheadings 2>/dev/null | tr '\n' ' ' || true)"
        check_line PASS swap "$swap_state"
    else
        check_line WARN swap "no active swap (the system step normally creates one)"
    fi

    if command -v tailscale >/dev/null 2>&1; then
        local ts_state ts_expiry=""
        ts_state="$(ts_json_field '.BackendState')"
        case "$ts_state" in
            Running)
                check_line PASS tailscale "up ($ts_state)" ;;
            "")
                check_line WARN tailscale "installed but 'tailscale status --json' gave no BackendState (not up?)" ;;
            *)
                check_line WARN tailscale "installed, BackendState=$ts_state (run: tailscale up)" ;;
        esac
        ts_expiry="$(ts_json_field '.Self.KeyExpiry')"
        if [ -n "$ts_expiry" ] && [ "$ts_expiry" != "0001-01-01T00:00:00Z" ]; then
            check_line WARN tailscale-key-expiry "node key expires at $ts_expiry (disable expiry in the Tailscale admin console; see the doc)"
        fi
    else
        check_line WARN tailscale "not installed (run the system step)"
    fi

    if [ -e /var/run/reboot-required ]; then
        check_line WARN reboot "a restart is pending (/var/run/reboot-required present, usually a kernel security update); restart at a quiet moment, see docs/dev/linux-server.md"
    else
        check_line PASS reboot "no restart pending"
    fi

    if [ -f "$SSHD_DROPIN" ]; then
        check_line PASS ssh "lockdown drop-in present: $SSHD_DROPIN"
    else
        check_line WARN ssh "no lockdown drop-in (password/root SSH still as the distro left it; see lock-ssh)"
    fi
    if has_usable_key "$home/.ssh/authorized_keys"; then
        check_line PASS ssh-key "$USER_NAME has a usable plain key in $home/.ssh/authorized_keys"
    else
        check_line FAIL ssh-key "$USER_NAME has no usable plain key in $home/.ssh/authorized_keys (forced-command/option-only keys do not count)"
    fi
    admin="$(resolve_admin_name)"
    if [ -z "$admin" ] && id ubuntu >/dev/null 2>&1; then
        admin="ubuntu"
    fi
    if [ -z "$admin" ]; then
        check_line WARN admin "no admin account identified (pass --admin; needed for SSH administration after lock-ssh)"
    elif ! id "$admin" >/dev/null 2>&1; then
        check_line FAIL admin "admin account $admin does not exist"
    else
        admin_home="$(user_home "$admin")"
        if admin_sudo_ok "$admin"; then
            check_line PASS admin "$admin exists and can sudo"
        else
            check_line FAIL admin "$admin exists but has no sudo (not in the sudo group, no verifiable sudoers rule)"
        fi
        if [ -n "$admin_home" ] && [ -r "$admin_home/.ssh/authorized_keys" ]; then
            if has_usable_key "$admin_home/.ssh/authorized_keys"; then
                check_line PASS admin-key "$admin has a usable plain key"
            else
                check_line FAIL admin-key "$admin has no usable plain key in $admin_home/.ssh/authorized_keys"
            fi
        elif [ -n "$admin_home" ] && [ "$(id -un 2>/dev/null || true)" != "$admin" ] \
            && [ "${EUID:-$(id -u 2>/dev/null || echo 0)}" != "0" ]; then
            # Another user's 0700 .ssh cannot even be stat'ed from
            # here; that proves nothing either way (lock-ssh runs
            # as root and verifies for real).
            check_line WARN admin-key "cannot verify $admin's key from this account (run check as admin or root)"
        else
            check_line FAIL admin-key "$admin has no usable plain key in $admin_home/.ssh/authorized_keys"
        fi
    fi

    if command -v gh >/dev/null 2>&1; then
        check_line PASS gh "$(gh --version 2>/dev/null | head -1 || true)"
    else
        check_line WARN gh "gh not found (needed for GitHub work from the server)"
    fi
    if command -v java >/dev/null 2>&1; then
        check_line PASS java "$(java -version 2>&1 | head -1 || true)"
    else
        check_line FAIL java "java not found (JDK 17 needed for Android builds)"
    fi
    if [ -f "$home/Android/Sdk/cmdline-tools/latest/bin/sdkmanager" ]; then
        check_line PASS android-sdk "sdkmanager present under $home/Android/Sdk"
        doctor_args="--android"
    else
        check_line WARN android-sdk "no Android SDK under $home/Android/Sdk (tools --android installs it)"
    fi

    if [ -f "$home/.config/vlacky/env.sh" ] && [ -f "$home/.config/environment.d/90-vlacky.conf" ]; then
        check_line PASS env "shell env and systemd environment.d present"
    else
        check_line FAIL env "environment files missing (run the tools step)"
    fi

    if [ -f "$repo/tools/vlacky.py" ]; then
        local doctor_out doctor_code=0
        # shellcheck disable=SC2086  # doctor_args is "" or --android
        doctor_out="$(python3 "$repo/tools/vlacky.py" doctor $doctor_args 2>&1)" \
            || doctor_code=$?
        if [ "$doctor_code" -eq 0 ]; then
            check_line PASS doctor "doctor $doctor_args exit 0 in $repo"
        else
            check_line FAIL doctor "doctor $doctor_args exit $doctor_code in $repo (details below)"
            printf '%s\n' "$doctor_out" | sed 's/^/    /'
        fi
    else
        check_line FAIL clone "no Vlacky clone at $repo (run the tools step)"
    fi

    if [ "$check_fail" -eq 1 ]; then
        note "check: FAIL (a required part is missing; see FAIL lines above)"
        return 1
    fi
    note "check: PASS (WARN lines are optional extras, not failures)"
    return 0
}

# --- dispatch -----------------------------------------------------------

main() {
    if [ "$#" -lt 1 ]; then
        usage >&2
        exit 2
    fi
    local command_name="$1"
    shift
    case "$command_name" in
        system|tools|lock-ssh|check)
            parse_options "$@"
            case "$command_name" in
                system) cmd_system ;;
                tools) cmd_tools ;;
                lock-ssh) cmd_lock_ssh ;;
                check) cmd_check ;;
            esac
            ;;
        -h|--help|help)
            usage
            ;;
        *)
            echo "error: unknown subcommand '$command_name'" >&2
            usage >&2
            exit 2
            ;;
    esac
}

# Run only when executed, not when sourced (offline tests source the
# helper functions such as merge_plain_keys/session derivation).
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    main "$@"
fi
