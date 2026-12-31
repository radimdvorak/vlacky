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

# Every parsed command (sudo -l, passwd -S, ufw, systemctl, ss,
# swapon, sshd -T, ...) must answer in C locale, or the fixed-string
# matches below break on a localized system. Nothing here needs the
# caller's locale (doctor included: it works the same in C).
export LC_ALL=C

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
# Tailscale: official signed apt repository for Ubuntu noble. The
# one-line source below is written by this script (its content was
# taken from https://pkgs.tailscale.com/stable/ubuntu/noble.tailscale-keyring.list
# on 2026-12-31); the keyring is pinned by SHA-256 over the
# downloaded noble.noarmor.gpg from the same host/day. If Tailscale
# rotates the key, the check fails loudly: re-fetch, verify the new
# fingerprint out-of-band, and update the pin deliberately.
TAILSCALE_KEY_URL="https://pkgs.tailscale.com/stable/ubuntu/noble.noarmor.gpg"
TAILSCALE_KEYRING_SHA256="3e03dacf222698c60b8e2f990b809ca1b3e104de127767864284e6c228f1fb39"
TAILSCALE_SOURCE_LINE="deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu noble main"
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
SSHD_DROPIN="${VLACKY_SSHD_DROPIN:-/etc/ssh/sshd_config.d/00-vlacky-lockdown.conf}"
ALLOW_KEY_EXPIRY=0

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
  --allow-key-expiry     lock-ssh only: proceed (with a loud warning)
                         even though the Tailscale node key expires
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

warn() { printf 'WARNING: %s\n' "$*" >&2; }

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
            --allow-key-expiry)
                ALLOW_KEY_EXPIRY=1 ;;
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
    # shellcheck disable=SC1091
    os_id="$(. /etc/os-release && echo "${ID:-}")"
    # shellcheck disable=SC1091
    os_version="$(. /etc/os-release && echo "${VERSION_ID:-}")"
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
    # $2 is standard-alphabet base64 key material (no '-'/'_': those
    # are the URL-safe alphabet and never appear in authorized_keys).
    # shellcheck disable=SC2016  # awk program, printed not executed here
    printf '%s\n' '$1 ~ /^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp256|ecdsa-sha2-nistp384|ecdsa-sha2-nistp521|sk-ssh-ed25519@openssh.com|sk-ecdsa-sha2-nistp256@openssh.com)$/ && NF >= 2 && $2 ~ /^[A-Za-z0-9+\/=]+$/'
}

# Usable = plain-filtered AND accepted by ssh-keygen -l (real format
# check on the wire encoding, not just the alphabet).
has_usable_key() {
    local file="$1" lines="" tmp rc=1 line t m rest
    [ -f "$file" ] || return 1
    command -v ssh-keygen >/dev/null 2>&1 || return 1
    lines="$(awk "$(plain_key_filter)" "$file" 2>/dev/null || true)"
    [ -n "$lines" ] || return 1
    tmp="$(mktemp "${TMPDIR:-/tmp}/vlacky-keycheck-XXXXXXXX")"
    while IFS= read -r line; do
        read -r t m rest <<< "$line"
        printf '%s %s\n' "$t" "$m" > "$tmp"
        if ssh-keygen -l -f "$tmp" >/dev/null 2>&1; then
            rc=0
            break
        fi
    done <<< "$lines"
    rm -f "$tmp"
    return $rc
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
        # Field-based ids: tolerates tabs and repeated spaces.
        awk "$(plain_key_filter)" "$dest" 2>/dev/null \
            | awk '{ print $1 " " $2 }' > "$ids" || true
    fi
    # A sentinel keeps NR==FNR simple when there are no existing ids.
    if [ ! -s "$ids" ]; then
        printf '__none__ __none__\n' > "$ids"
    fi
    {
        if [ -f "$dest" ]; then
            cat "$dest"
            # A destination without a trailing newline would glue
            # its last key to the first appended one.
            if [ -s "$dest" ] && [ -n "$(tail -c 1 "$dest" 2>/dev/null)" ]; then
                printf '\n'
            fi
        fi
        awk '
            function plain() {
                return ($1 ~ /^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp256|ecdsa-sha2-nistp384|ecdsa-sha2-nistp521|sk-ssh-ed25519@openssh.com|sk-ecdsa-sha2-nistp256@openssh.com)$/) && NF >= 2 && $2 ~ /^[A-Za-z0-9+\/=]+$/
            }
            NR == FNR { seen[$1 " " $2] = 1; next }
            plain() { k = $1 " " $2; if (!(k in seen)) { seen[k] = 1; print } }
        ' "$ids" "$src"
    } > "$tmp" || true
    rm -f "$ids"
    if has_usable_key "$tmp"; then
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
        [ ! -L "$home/.ssh" ] \
            || die "refusing symlinked ${name}'s ~/.ssh ($home/.ssh)"
        runuser -u "$name" -- install -d -m 700 "$home/.ssh" \
            || die "could not create $home/.ssh as $name"
    fi
}

system_keys_for() {
    local name="$1" home sshdir dest src="" sudo_home="" \
        existing_tmp="" merged_tmp=""
    home="$(user_home "$name")"
    if [ -z "$home" ]; then
        home="/home/$name"
    fi
    sshdir="$home/.ssh"
    dest="$sshdir/authorized_keys"
    if [ -n "${SUDO_USER:-}" ]; then
        sudo_home="$(user_home "$SUDO_USER")"
    fi
    if [ -n "$sudo_home" ] && [ -s "$sudo_home/.ssh/authorized_keys" ]; then
        src="$sudo_home/.ssh/authorized_keys"
    elif [ -s /root/.ssh/authorized_keys ]; then
        src="/root/.ssh/authorized_keys"
    fi
    if [ -z "$src" ]; then
        if [ "$DRY_RUN" -eq 1 ]; then
            printf '[dry-run] merge plain SSH keys from /root/.ssh or the invoking sudo user into %s (none found right now)\n' "$dest"
            return 0
        fi
        die "no authorized_keys found in /root/.ssh or the invoking sudo user's ~/.ssh to copy; add your public key there first (never a private key)"
    fi
    note "SSH key source for $name: $src (contents are not printed)"
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] as %s: merge plain keys from %s into %s via a same-directory temp file + rename (existing keys kept, option-prefixed lines dropped, symlinks refused)\n' \
            "$name" "$src" "$dest"
        return 0
    fi
    # Root must not write through user-controlled symlinks, and a
    # check-then-act as root is still a race: all file work on the
    # account's own files happens AS that account (runuser), with
    # the merged keys passed on stdin to a same-directory temp file
    # that is then renamed into place. Symlinks are refused on both
    # sides of the handover.
    [ ! -L "$home" ] \
        || die "refusing symlinked home directory $home for $name"
    [ ! -L "$sshdir" ] \
        || die "refusing symlinked ~/.ssh for $name ($sshdir)"
    [ ! -L "$dest" ] \
        || die "refusing symlinked authorized_keys for $name ($dest)"
    existing_tmp="$(mktemp "${TMPDIR:-/tmp}/vlacky-existing-keys-XXXXXXXX")"
    merged_tmp="$(mktemp "${TMPDIR:-/tmp}/vlacky-merged-keys-XXXXXXXX")"
    if [ -e "$dest" ]; then
        runuser -u "$name" -- cat "$dest" > "$existing_tmp" \
            || die "cannot read existing $dest as $name"
    fi
    cp "$existing_tmp" "$merged_tmp"
    merge_plain_keys "$src" "$merged_tmp" \
        || die "no usable plain SSH key for $name in $src or $dest; refusing to leave the account without a login key (keys with forced commands/options do not count)"
    # shellcheck disable=SC2016  # script for the account's own bash -c
    local inner='sshdir=$1; dest=$2; [ ! -L "$sshdir" ] || exit 3; [ ! -L "$dest" ] || exit 3; install -d -m 700 "$sshdir" || exit 4; tmp=$(mktemp "$sshdir/.authorized_keys.XXXXXXXX") || exit 4; cat > "$tmp" || exit 5; chmod 600 "$tmp" || exit 5; mv "$tmp" "$dest" || exit 5; chmod 700 "$sshdir"'
    runuser -u "$name" -- bash -c "$inner" _ "$sshdir" "$dest" \
        < "$merged_tmp" \
        || die "installing $dest as $name failed (symlink refused or write error)"
    rm -f "$existing_tmp" "$merged_tmp"
}

system_swap() {
    local tmp="/swapfile.vlacky-tmp"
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
        printf '[dry-run] build a %s GiB swap file at %s, rename to /swapfile, swapon, then add the fstab line\n' "$SWAP_GB" "$tmp"
        return 0
    fi
    # Build under a temporary name and rename, so a partial failure
    # never leaves a half-written /swapfile behind; a rerun after
    # any partial failure simply rebuilds and renames again.
    if ! fallocate -l "${SWAP_GB}G" "$tmp" 2>/dev/null; then
        dd if=/dev/zero of="$tmp" bs=1M count="$((SWAP_GB * 1024))" status=none \
            || die "could not create swap temp file $tmp"
    fi
    chmod 600 "$tmp"
    if ! blkid -o value -s TYPE "$tmp" 2>/dev/null | grep -qx swap; then
        mkswap "$tmp" >/dev/null \
            || die "mkswap failed on $tmp (rerun is safe)"
    fi
    mv "$tmp" /swapfile \
        || die "could not rename $tmp to /swapfile (rerun is safe)"
    swapon /swapfile \
        || die "swapon /swapfile failed; the file is ready, fix the cause and rerun (no fstab line was added)"
    if ! grep -qxF '/swapfile none swap sw 0 0' /etc/fstab; then
        echo '/swapfile none swap sw 0 0' >> /etc/fstab
    fi
    note "swap active: /swapfile (${SWAP_GB} GiB)"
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
    if [ "$TEST_SKIP" -eq 1 ]; then
        test_skip_note "all Tailscale setup (apt repo, keyring, package, service)"
        return 0
    fi
    tmp_key="$(mktemp "${TMPDIR:-/tmp}/vlacky-ts-key-XXXXXXXX")"
    tmp_list="$(mktemp "${TMPDIR:-/tmp}/vlacky-ts-list-XXXXXXXX")"
    if [ "$DRY_RUN" -eq 0 ]; then
        download_verified "$TAILSCALE_KEY_URL" "$tmp_key" sha256 \
            "$TAILSCALE_KEYRING_SHA256"
    else
        printf '[dry-run] download %s and verify SHA-256 %s\n' \
            "$TAILSCALE_KEY_URL" "$TAILSCALE_KEYRING_SHA256"
        : > "$tmp_key"
    fi
    printf '%s\n' "$TAILSCALE_SOURCE_LINE" > "$tmp_list"
    install_if_changed /usr/share/keyrings/tailscale-archive-keyring.gpg "$tmp_key" 0644
    install_if_changed /etc/apt/sources.list.d/tailscale.list "$tmp_list" 0644
    rm -f "$tmp_key" "$tmp_list"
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
    if [ "$DRY_RUN" -eq 0 ] && ! admin_can_sudo_fully "$admin"; then
        note "WARNING: admin account $admin cannot authenticate sudo yet"
        note "WARNING: (no passwordless full rule and no usable password)."
        note "WARNING: set one interactively from this root shell:"
        note "WARNING:   passwd $admin"
        note "WARNING: until then sudo for $admin will fail and lock-ssh will refuse."
    fi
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
        # An incomplete earlier install (latest/ exists but has no
        # working sdkmanager) must be replaced, not nested into:
        # `mv src existing-dir` would create latest/cmdline-tools.
        rm -rf "$sdk/cmdline-tools/latest"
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
            # A failed fast-forward (no upstream, detached HEAD,
            # diverged) warns but must not stop the step: the env
            # files below still have to be written for the existing
            # checkout.
            git -C "$repo" pull --ff-only \
                || warn "git pull --ff-only failed in $repo; continuing with the existing checkout (check upstream/divergence yourself)"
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
        # shellcheck disable=SC2016  # $PATH expands in the sourcing shell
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
            # shellcheck disable=SC2016  # written into .profile verbatim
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
To undo this lockdown (full detail in docs/dev/linux-server.md).
Least invasive first: disabling ufw alone already restores key-only
SSH for both accounts over the public IP (open the provider
firewall if you had closed it). Remove the sshd drop-in only if
key login itself is broken.

If you still have a root shell on the RUNNING server (provider web
console with a login, or the admin account with working sudo):
  1. ufw disable
  2. test key login over the public IP for both accounts
  3. only if key login itself is broken:
       rm -f $SSHD_DROPIN
       systemctl reload-or-restart ssh.service
       test key login again before closing the console

If no login on the running server works (locked passwords on root
and the admin), use the provider's RESCUE mode: it boots a
different system with this server's disk attached. Mount the
server's root partition, then with MOUNT as that mount point:
  1. set ENABLED=no in MOUNT/etc/ufw/ufw.conf   # only this first
  2. unmount, reboot normally
  3. test key login over the public IP for both accounts
  4. only if key login itself is broken: boot rescue mode again,
     rm -f MOUNT$SSHD_DROPIN, unmount, reboot normally

If the Tailscale node key expired: SSH over Tailscale is gone too
(ufw admits only tailscale0), and 'tailscale up' inside a rescue
system or chroot is not a way back. Use a console login on the
running server if there is one; otherwise rescue mode with
ENABLED=no as above, log in as the admin over the public IP, then:
  sudo tailscale up            # sign in to the same tailnet account
  # disable key expiry for this node in the Tailscale admin console
  sudo ufw enable
The sshd drop-in needs no change for key expiry.
EOF
}

# Strip an IPv4-mapped IPv6 prefix (::ffff:a.b.c.d -> a.b.c.d).
# Ubuntu 24.04's ssh.socket uses BindIPv6Only=ipv6-only, so peers
# normally arrive unmapped; normalise anyway so a mapped Tailscale
# peer is judged the same either way.
normalize_ip() {
    local ip="$1"
    case "$ip" in
        ::ffff:*.*.*.*) printf '%s\n' "${ip#::ffff:}" ;;
        *) printf '%s\n' "$ip" ;;
    esac
}

# 100.64.0.0/10 (Tailscale IPv4) or fd7a:115c:a1e0::/48 (Tailscale
# IPv6). All four IPv4 octets are validated (0-255, digits only).
client_ip_is_tailscale() {
    local ip octet1 octet2 octet3 octet4 rest o
    ip="$(normalize_ip "$1")"
    case "$ip" in
        fd7a:115c:a1e0:*)
            return 0 ;;
        *.*.*.*)
            rest="$ip"
            octet1="${rest%%.*}"; rest="${rest#*.}"
            octet2="${rest%%.*}"; rest="${rest#*.}"
            octet3="${rest%%.*}"; octet4="${rest#*.}"
            case "$octet4" in
                *.*|'') return 1 ;;
            esac
            for o in "$octet1" "$octet2" "$octet3" "$octet4"; do
                case "$o" in
                    ''|*[!0-9]*)
                        return 1 ;;
                esac
                if [ "${#o}" -gt 3 ] || [ "$o" -gt 255 ]; then
                    return 1
                fi
            done
            [ "$octet1" -eq 100 ] && [ "$octet2" -ge 64 ] && [ "$octet2" -le 127 ]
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

# Full sudo rights from `sudo -l -U NAME` output (looked at as root
# on the real paths). Prints FULL_NOPASSWD and/or FULL_PASSWD tokens.
# A rule counts as full only when it runs any command as root/ALL:
# (ALL : ALL) ALL, (root) NOPASSWD: ALL and friends. A restricted
# NOPASSWD rule next to a full password rule is NOT passwordless
# full sudo. Note: `sudo -l -U` exits 0 even for "is not allowed"
# when run as root, so the verdict comes from the output text.
sudo_full_rules() {
    local name="$1"
    sudo -n -l -U "$name" 2>/dev/null | awk '
        /may run the following commands/ { insec = 1; next }
        insec && /^[[:space:]]+/ {
            line = $0
            sub(/^[[:space:]]+/, "", line)
            if (match(line, /^\([^)]*\)/)) {
                runas = substr(line, 2, RLENGTH - 2)
                rest = substr(line, RLENGTH + 1)
                sub(/^[[:space:]]+/, "", rest)
                split(runas, rp, ":")
                user = rp[1]
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", user)
                # Peel every leading tag (SETENV:, NOPASSWD:,
                # PASSWD:, NOEXEC:, ...); the LAST of NOPASSWD: /
                # PASSWD: decides, so SETENV: NOPASSWD: counts as
                # passwordless and NOPASSWD: PASSWD: does not.
                nopass = 0
                while (match(rest, /^[A-Z_]+:/)) {
                    tag = substr(rest, 1, RLENGTH - 1)
                    if (tag == "NOPASSWD") nopass = 1
                    else if (tag == "PASSWD") nopass = 0
                    rest = substr(rest, RLENGTH + 1)
                    sub(/^[[:space:]]+/, "", rest)
                }
                if ((user == "ALL" || user == "root") && rest == "ALL") {
                    print nopass ? "FULL_NOPASSWD" : "FULL_PASSWD"
                }
            }
        }' || true
}

admin_passwd_usable() {
    local name="$1" status=""
    status="$(passwd -S "$name" 2>/dev/null | awk '{ print $2; exit }' || true)"
    [ "$status" = "P" ]
}

# Full sudo the account can actually authenticate: the LAST full
# rule in sudo's output decides (sudo matches last-match-wins for
# repeated runas/tags): a last FULL_NOPASSWD needs no password, a
# last FULL_PASSWD needs a usable password (passwd -S = P). An
# earlier passwordless rule overridden by a later password rule is
# NOT passwordless. Sudo-group membership alone is not enough.
admin_can_sudo_fully() {
    local name="$1" rules="" last=""
    rules="$(sudo_full_rules "$name")"
    last="$(printf '%s\n' "$rules" \
        | grep -E '^FULL_(NOPASSWD|PASSWD)$' | tail -n 1 || true)"
    case "$last" in
        FULL_NOPASSWD) return 0 ;;
        FULL_PASSWD) admin_passwd_usable "$name" ;;
        *) return 1 ;;
    esac
}

# sshd -t/-T want the privilege-separation directory; a freshly
# installed openssh-server may not have had tmpfiles create it yet.
ensure_privsep_dir() {
    if [ ! -d /run/sshd ]; then
        install -d -m 0755 /run/sshd 2>/dev/null || mkdir -p /run/sshd 2>/dev/null || true
    fi
}

# Ports sshd actually listens on: `port` lines from sshd -T plus the
# ssh.socket Listen property (one "ADDR:PORT (Stream)" line per
# socket on Ubuntu 24.04; there is no ListenStream property). The
# socket may listen on a different port than sshd_config. One port
# per line, deduplicated. sshd -T needs
# root (it reads the host keys), so an unprivileged dry-run gets
# nothing from it; the config-file Port scan is the fallback then
# (and only then -- as root the effective dump above wins).
listen_ports() {
    ensure_privsep_dir
    local ports="" from_config=""
    ports="$({
        sshd -T -C user=root,host=localhost,addr=127.0.0.1,laddr=127.0.0.1,lport=22 2>/dev/null \
            | awk '$1 == "port" { print $2 }' || true
        systemctl show ssh.socket -p Listen --value 2>/dev/null \
            | tr ' ' '\n' \
            | awk '
                /^[0-9]+$/ { print }
                /:[0-9]+$/ { sub(/.*:/, ""); print }
              ' || true
    } | sort -un)"
    if [ -n "$ports" ]; then
        printf '%s\n' "$ports"
        return 0
    fi
    from_config="$(grep -hE '^[[:space:]]*Port[[:space:]]+' \
        /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null \
        | awk '$1 == "Port" && $2 ~ /^[0-9]+$/ { print $2 }' || true)"
    printf '%s\n' "$from_config" | grep -E '^[0-9]+$' | sort -un || true
}

# host:port token from ss -> bare address (v6 brackets stripped).
strip_hostport() {
    local tok="$1" addr=""
    case "$tok" in
        \[*)
            addr="${tok#\[}"
            addr="${addr%%\]*}"
            ;;
        *)
            addr="${tok%:*}"
            ;;
    esac
    printf '%s\n' "$addr"
}

# Client address of the SSH session this script runs in, derived
# from the process tree — never from SSH_CONNECTION alone: sudo
# strips that variable, and a spoofable variable proves nothing.
# Collect every sshd/sshd-session ancestor, then accept only an
# established socket owned by one of them whose LOCAL port is a
# port sshd listens on and whose local address is a Tailscale
# address. Forwarded sockets (other local ports, or the client's
# own ssh process) are ignored: they can neither pass nor block.
# All matched sockets must agree on the peer, else refuse. Fails
# closed when nothing matches: consoles, detached tmux panes and
# `tailscale ssh` sessions all refuse. Real formats from ps/ss:
# ps -o ppid=,comm= and `ss -tnp` users:(("sshd",pid=N,fd=M)).
session_client_ip() {
    local pid="$$" ppid comm hops=0 ps_line=""
    local -a sids=()
    while [ "$pid" -gt 1 ] && [ "$hops" -lt 40 ]; do
        ps_line="$(ps -o ppid= -o comm= -p "$pid" 2>/dev/null || true)"
        [ -n "$ps_line" ] || return 1
        read -r ppid comm <<< "$ps_line"
        case "$comm" in
            sshd|sshd-session)
                sids+=("$pid")
                ;;
        esac
        case "$ppid" in
            ''|*[!0-9]*) return 1 ;;
        esac
        pid="$ppid"
        hops=$((hops + 1))
    done
    [ "${#sids[@]}" -gt 0 ] || return 1
    local ports="" pid_args="" i
    ports="$(listen_ports | tr '\n' ' ')"
    [ -n "${ports// /}" ] || return 1
    for i in "${sids[@]}"; do
        pid_args="${pid_args}pid=${i},"
    done
    local pairs="" local_tok peer_tok local_addr peer_addr found_peer=""
    pairs="$(ss -tnp state established 2>/dev/null \
        | awk -v pids="$pid_args" -v ports=" $ports" '
            function port_ok(p,   n, a, j) {
                n = split(ports, a, " ")
                for (j = 1; j <= n; j++) if (a[j] == p) return 1
                return 0
            }
            function has_sid(line,   n, a, j) {
                # The comma terminator matters: pid=424 must not
                # match pid=4241 (split dropped the comma).
                n = split(pids, a, ",")
                for (j = 1; j <= n; j++) if (a[j] != "" && index(line, a[j] ",")) return 1
                return 0
            }
            {
                if (!has_sid($0)) next
                c = 0; l = ""; p = ""
                for (i = 1; i <= NF; i++) {
                    if ($i ~ /:[0-9]+$/ && $i !~ /^users:/) {
                        c++
                        if (c == 1) l = $i
                        if (c == 2) p = $i
                    }
                }
                if (c >= 2) {
                    lp = l; sub(/.*:/, "", lp)
                    if (port_ok(lp)) print l " " p
                }
            }' || true)"
    [ -n "$pairs" ] || return 1
    while read -r local_tok peer_tok; do
        [ -n "$peer_tok" ] || continue
        local_addr="$(normalize_ip "$(strip_hostport "$local_tok")")"
        peer_addr="$(normalize_ip "$(strip_hostport "$peer_tok")")"
        client_ip_is_tailscale "$local_addr" || return 1
        if [ -z "$found_peer" ]; then
            found_peer="$peer_addr"
        elif [ "$found_peer" != "$peer_addr" ]; then
            return 1
        fi
    done <<< "$pairs"
    [ -n "$found_peer" ] || return 1
    printf '%s\n' "$found_peer"
}

# Restore the previous drop-in (or remove ours) after a failed step.
rollback_dropin() {
    local backup="$1"
    note "rolling the sshd drop-in back"
    if [ -n "$backup" ] && [ -f "$backup" ]; then
        cp "$backup" "$SSHD_DROPIN"
    else
        rm -f "$SSHD_DROPIN"
    fi
}

# One sshd -T dump must show the lockdown values and AllowUsers with
# exactly the admin and agents' accounts (AllowUsers accumulates
# across include files, so the full set is compared, not a subset).
# DenyUsers/DenyGroups/AllowGroups refuse outright (named in the
# message): their pattern semantics are not evaluated here.
sshd_dump_ok() {
    local dump="$1" admin="$2" user="$3" allowed="" directive=""
    directive="$(printf '%s\n' "$dump" \
        | grep -oiE '^(denyusers|denygroups|allowgroups)' | head -n 1 || true)"
    if [ -n "$directive" ]; then
        warn "effective sshd config sets $directive; refusing (remove it; patterns are not evaluated)"
        return 1
    fi
    printf '%s\n' "$dump" | grep -qi '^passwordauthentication no$' || return 1
    printf '%s\n' "$dump" | grep -qi '^kbdinteractiveauthentication no$' || return 1
    printf '%s\n' "$dump" | grep -qi '^permitrootlogin no$' || return 1
    printf '%s\n' "$dump" | grep -qi '^pubkeyauthentication yes$' || return 1
    printf '%s\n' "$dump" | grep -qi '^authenticationmethods publickey$' || return 1
    allowed="$(printf '%s\n' "$dump" | awk '$1 == "allowusers" { print $2 }' | sort -u | tr '\n' ' ')"
    [ " $allowed" = " $admin $user " ] || [ " $allowed" = " $user $admin " ]
}

# Effective-configuration proof after sshd -t: per-connection dumps
# for root, admin and agents' user -- from the Tailscale client
# address AND from a public documentation address, so a Match block
# cannot reopen password or root login for outside addresses --
# must all show the lockdown. Every dump uses a complete -C spec
# (user, host, addr, laddr, lport): a bare sshd -T fails outright
# when a Match block needs connection data (verified against real
# sshd with a Match Address config). Any mismatch refuses (caller
# rolls back) before any reload or firewall change.
sshd_effective_ok() {
    local admin="$1" user="$2" client_ip="$3" dump="" acct="" addr=""
    ensure_privsep_dir
    for acct in root "$admin" "$user"; do
        for addr in "$client_ip" "203.0.113.1"; do
            dump="$(sshd -T -C "user=$acct,host=localhost,addr=$addr,laddr=$addr,lport=22" 2>/dev/null)" \
                || return 1
            sshd_dump_ok "$dump" "$admin" "$user" || return 1
        done
    done
    return 0
}

# Refuse (die) when stored ufw rules already allow incoming traffic
# from anywhere but tailscale0. Reads stored rules (ufw show added),
# which exist even while ufw is inactive. Prints the offending
# rules and the exact delete commands; never deletes silently and
# never uses `ufw reset`.
ufw_precheck() {
    command -v ufw >/dev/null 2>&1 \
        || die "ufw is not installed; refusing to lock SSH (run the system step first)"
    local added="" bad=""
    if ! added="$(ufw show added 2>/dev/null)"; then
        die "cannot read stored ufw rules ('ufw show added' failed); refusing to lock SSH"
    fi
    # allow AND limit let traffic in (limit only throttles new
    # connections); route rules are the forwarding variant. Only
    # two shapes are accepted as harmless: inbound on tailscale0
    # exactly, and pure outbound allow/limit. Everything else
    # refuses -- a substring test for "on tailscale0" would let
    # through route rules mentioning it, comments containing it,
    # and interfaces like tailscale01.
    bad="$(printf '%s\n' "$added" \
        | grep -E '^ufw ((route )?(allow|limit) |(insert|prepend) )' \
        | grep -vE '^ufw (allow|limit) in on tailscale0( |$)' \
        | grep -vE '^ufw (allow|limit) out( |$)' || true)"
    if [ -n "$bad" ]; then
        note "refusing: stored ufw rules already allow incoming traffic beyond tailscale0:"
        printf '%s\n' "$bad" | sed 's/^/  stored: /'
        note "remove them yourself (review each line first):"
        printf '%s\n' "$bad" \
            | sed -e 's/^ufw route /  ufw route delete /' \
                  -e 's/^ufw /  ufw delete /'
        die "stored ufw rules beyond tailscale0 exist; refusing to change anything"
    fi
}

cmd_lock_ssh() {
    local home admin_home admin client_ip=""
    # A real run needs root before any proof is trusted (id -u is
    # unspoofable); dry-run/test mode must stay runnable unprivileged.
    if [ "$DRY_RUN" -ne 1 ] && [ "$TEST_SKIP" -ne 1 ]; then
        require_root
    fi
    # Proofs first (also in dry-run, so refusals are testable):
    # Tailscale must be installed and up...
    command -v tailscale >/dev/null 2>&1 \
        || die "tailscale is not installed; run the system step first"
    if ! tailscale status >/dev/null 2>&1; then
        die "tailscale is not up ('tailscale status' failed); refusing to lock SSH"
    fi
    # ...a node-key expiry would silently cut this path later, so
    # fail CLOSED: an unreadable status or a set expiry refuses,
    # unless the operator passes --allow-key-expiry (still warns).
    # Absent/null/zero time means expiry is disabled.
    local key_expiry=""
    # ts_json_field itself always exits 0 (it is also used by check,
    # where a missing probe must degrade to WARN), so the fail-closed
    # unreadable-status case is detected here: no jq, or a status
    # that is not a JSON object with a .Self object (invalid JSON
    # counts as unreadable, never as "no expiry").
    if ! command -v jq >/dev/null 2>&1 \
        || ! tailscale status --json 2>/dev/null \
            | jq -e 'type == "object" and (.Self | type == "object")' \
                >/dev/null 2>&1; then
        if [ "$ALLOW_KEY_EXPIRY" -eq 1 ]; then
            warn "cannot read the Tailscale status JSON; proceeding because --allow-key-expiry was given"
        else
            die "cannot read the Tailscale status JSON (is jq installed and tailscale up?); refusing to lock SSH (or pass --allow-key-expiry)"
        fi
    fi
    key_expiry="$(ts_json_field '.Self.KeyExpiry')"
    if [ -n "$key_expiry" ] && [ "$key_expiry" != "null" ] \
        && [ "$key_expiry" != "0001-01-01T00:00:00Z" ]; then
        note "WARNING: this node's Tailscale key expires at $key_expiry."
        note "WARNING: disable key expiry for this server in the Tailscale"
        note "WARNING: admin console before locking SSH down (see the doc:"
        note "WARNING: after expiry the node leaves the tailnet and only the"
        note "WARNING: provider rescue console can bring it back)."
        if [ "$ALLOW_KEY_EXPIRY" -ne 1 ]; then
            die "node key expiry is set; refusing to lock SSH (disable it in the Tailscale admin console, or pass --allow-key-expiry)"
        fi
        note "WARNING: proceeding anyway because --allow-key-expiry was given."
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
    if ! admin_can_sudo_fully "$admin"; then
        die "admin account $admin cannot gain FULL sudo (needs a full rule -- ALL commands as root/ALL -- plus a NOPASSWD full rule or a usable password: run 'passwd $admin'); refusing to lock SSH"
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
    # Stored ufw rules beyond tailscale0 refuse BEFORE anything is
    # changed (dry-run only prints the plan below).
    if [ "$DRY_RUN" -ne 1 ]; then
        ufw_precheck
    fi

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
PubkeyAuthentication yes
AuthenticationMethods publickey
PermitRootLogin no
PermitEmptyPasswords no
EOF
        printf 'AllowUsers %s %s\n' "$admin" "$USER_NAME"
    } > "$tmp"
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] ufw precheck: refuse if stored rules (ufw show added) allow incoming beyond tailscale0\n'
        printf '[dry-run] install -m 0644 %s %s\n' "$tmp" "$SSHD_DROPIN"
        sed 's/^/[dry-run] sshd: /' "$tmp"
        printf '[dry-run] sshd -t must pass; sshd -T and sshd -T -C user=...,host=...,addr=%s must show the lockdown (else roll back)\n' "$client_ip"
        printf '[dry-run] reload ssh (socket-activated on Ubuntu 24.04)\n'
        printf '[dry-run] ufw allow in on tailscale0; ufw default deny incoming; ufw default allow outgoing; ufw --force enable; verify via LC_ALL=C ufw status verbose (the Default line exists only there)\n'
        rm -f "$tmp"
        lock_ssh_undo_instructions
        return 0
    fi
    mkdir -p "$(dirname "$SSHD_DROPIN")"
    # Always back up an existing drop-in, even when its content is
    # identical to what we are about to install: a rollback must
    # restore the exact prior state, and deleting the file would
    # silently weaken an already-locked server on a rerun.
    if [ -f "$SSHD_DROPIN" ]; then
        backup="${SSHD_DROPIN}.bak"
        cp "$SSHD_DROPIN" "$backup"
        note "previous drop-in backed up: $backup"
    fi
    install_if_changed "$SSHD_DROPIN" "$tmp" 0644
    rm -f "$tmp"
    ensure_privsep_dir
    if ! sshd -t; then
        rollback_dropin "$backup"
        die "sshd configuration is invalid; lockdown not applied (rolled back)"
    fi
    # Effective-configuration proof BEFORE any reload or firewall
    # change: base dump and per-connection dumps for root, admin
    # and the agents' user must all show the lockdown. A mismatch
    # (e.g. another drop-in contributing extra AllowUsers entries,
    # which accumulate) rolls the drop-in back and refuses.
    if ! sshd_effective_ok "$admin" "$USER_NAME" "$client_ip"; then
        rollback_dropin "$backup"
        die "sshd -T does not show the expected lockdown (password/kbd-interactive off, root login off, publickey only, AllowUsers exactly $admin + $USER_NAME); rolled back, nothing reloaded"
    fi
    note "effective sshd configuration verified (sshd -T and per-connection sshd -T -C)"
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
        note "sshd reloaded with the lockdown drop-in"
        if [ -f /etc/default/ufw ]; then
            if grep -q '^IPV6=' /etc/default/ufw; then
                sed -i 's/^IPV6=.*/IPV6=yes/' /etc/default/ufw
            else
                printf 'IPV6=yes\n' >> /etc/default/ufw
            fi
        fi
        # From here on the sshd reload HAS been applied. Any failure
        # must report exactly that state plus the undo steps, never
        # claim success. Order: allow Tailscale first, only then
        # deny and enable, so no step can cut off this session.
        local ufw_status=""
        if ! {
            ufw allow in on tailscale0 \
                && ufw default deny incoming \
                && ufw default allow outgoing \
                && ufw --force enable
        }; then
            note "FAILED while applying ufw rules AFTER the sshd reload."
            note "Applied so far: the sshd lockdown drop-in is installed and"
            note "reloaded (key-only, admin $admin + $USER_NAME only), and ufw"
            note "may be partially configured. Undo instructions:"
            lock_ssh_undo_instructions
            die "ufw step failed after the sshd reload; see the applied state above"
        fi
        # The Default line exists only in `ufw status verbose`
        # (ufw/backend_iptables.py get_status); plain `ufw status`
        # prints just "Status: active" plus the rule list.
        ufw_status="$(LC_ALL=C ufw status verbose 2>/dev/null || true)"
        if ! printf '%s\n' "$ufw_status" | grep -q '^Status: active' \
            || ! printf '%s\n' "$ufw_status" | grep -q 'Default: deny (incoming), allow (outgoing)'; then
            note "FAILED to verify ufw after enabling. Current ufw status:"
            printf '%s\n' "$ufw_status"
            note "Applied so far: the sshd lockdown drop-in is installed and"
            note "reloaded (key-only, admin $admin + $USER_NAME only). Undo:"
            lock_ssh_undo_instructions
            die "ufw verification failed after the sshd reload; see the status above"
        fi
        note "ufw verified active with deny-incoming / allow-outgoing defaults"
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

# Print the version of a binary in the agents' user's home. That user
# can replace the file, so it must never run with another account's
# rights: root drops to the user, any other account does not run it.
agent_binary_version() {
    if [ "$(id -un 2>/dev/null || true)" = "$USER_NAME" ]; then
        "$1" --version 2>/dev/null
    elif [ "$(id -u)" -eq 0 ]; then
        # runuser keeps the caller's directory, which the agents'
        # user often cannot read (/root, /home/ubuntu): start from
        # their home (or /) instead.
        local thome=""
        thome="$(user_home "$USER_NAME")"
        # shellcheck disable=SC2016  # script for the user's bash -c
        runuser -u "$USER_NAME" -- bash -c \
            'cd "$1" 2>/dev/null || cd /; shift; exec "$@"' \
            _ "$thome" "$1" --version 2>/dev/null
    else
        return 126
    fi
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
    # Another account's home may not even be traversable from here
    # (0700/0750): the home-dependent lines below then say WARN
    # "cannot inspect" instead of FAIL "missing" for files that
    # probably exist but cannot be seen from this account.
    local home_ok=1
    # Other accounts also never run binaries from that home (see
    # agent_binary_version), so they get the same WARN either way.
    if [ "${EUID:-$(id -u 2>/dev/null || echo 0)}" != "0" ] \
        && [ "$(id -un 2>/dev/null || true)" != "$USER_NAME" ]; then
        home_ok=0
    fi

    if [ -r /etc/os-release ]; then
        # Subshell so os-release variables do not leak into the script;
        # guarded expansions so a partial file cannot trip set -u.
        # shellcheck disable=SC1091
        check_line PASS os "$(. /etc/os-release 2>/dev/null; printf '%s %s (%s)' "${NAME:-unknown}" "${VERSION_ID:-unknown}" "$(uname -m 2>/dev/null || true)")"
    else
        check_line FAIL os "no /etc/os-release"
    fi

    if [ "$home_ok" -eq 0 ]; then
        check_line WARN node "cannot inspect $home from this account (run check as $USER_NAME or root)"
    elif [ -x "$home/opt/node-v$NODE_VERSION/bin/node" ]; then
        local node_version
        node_version="$(agent_binary_version "$home/opt/node-v$NODE_VERSION/bin/node" || true)"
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
    if [ "$home_ok" -eq 0 ]; then
        check_line WARN godot "cannot inspect $home from this account (run check as $USER_NAME or root)"
    elif [ -x "$godot" ]; then
        check_line PASS godot "$(agent_binary_version "$godot" | head -1 || true)"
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
        if [ -n "$ts_expiry" ] && [ "$ts_expiry" != "null" ] \
            && [ "$ts_expiry" != "0001-01-01T00:00:00Z" ]; then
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
    if [ ! -r "$home/.ssh/authorized_keys" ] \
        && [ "${EUID:-$(id -u 2>/dev/null || echo 0)}" != "0" ]; then
        # Another account's 0700 ~/.ssh cannot be read from here;
        # unreadable proves nothing either way (lock-ssh runs as
        # root and verifies for real).
        check_line WARN ssh-key "cannot read $USER_NAME's authorized_keys from this account (run check as $USER_NAME or root)"
    elif has_usable_key "$home/.ssh/authorized_keys"; then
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
        if [ "${EUID:-$(id -u 2>/dev/null || echo 0)}" != "0" ]; then
            # Verifying another account's full sudo rights needs
            # root (sudo -l -U); without it, say so instead of
            # guessing PASS or FAIL.
            check_line WARN admin "cannot verify $admin's full sudo without root (run check as root; lock-ssh verifies for real)"
        elif admin_can_sudo_fully "$admin"; then
            check_line PASS admin "$admin exists and can authenticate full sudo (NOPASSWD full rule or usable password)"
        else
            check_line FAIL admin "$admin cannot authenticate full sudo (needs a full rule plus NOPASSWD or a usable password: passwd $admin)"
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

    if [ "$home_ok" -eq 0 ]; then
        check_line WARN env "cannot inspect $home/.config from this account (run check as $USER_NAME or root)"
    elif [ -f "$home/.config/vlacky/env.sh" ] && [ -f "$home/.config/environment.d/90-vlacky.conf" ]; then
        check_line PASS env "shell env and systemd environment.d present"
    else
        check_line FAIL env "environment files missing (run the tools step)"
    fi

    if [ "$home_ok" -eq 0 ]; then
        check_line WARN doctor "doctor not run from this account (it executes code from $repo); run check as $USER_NAME or as root"
    elif [ -f "$repo/tools/vlacky.py" ]; then
        local doctor_out doctor_code=0
        # Doctor runs as the agents' user with that user's
        # environment (env.sh: GODOT_CONSOLE, ANDROID_HOME, PATH,
        # scale), so check works from any shell. As root it must
        # never execute code from the agents' user's clone as root.
        if [ "${EUID:-$(id -u 2>/dev/null || echo 0)}" = "0" ] \
            && [ "$USER_NAME" != "root" ] \
            && id "$USER_NAME" >/dev/null 2>&1; then
            if [ -n "$doctor_args" ]; then
                # shellcheck disable=SC2016  # script for the user's bash -c
                doctor_out="$(runuser -u "$USER_NAME" -- bash -c \
                    'cd "$1" 2>/dev/null || cd /; . "$1/.config/vlacky/env.sh" >/dev/null 2>&1; exec python3 "$2" doctor "$3"' \
                    _ "$home" "$repo/tools/vlacky.py" "$doctor_args" 2>&1)" \
                    || doctor_code=$?
            else
                # shellcheck disable=SC2016  # script for the user's bash -c
                doctor_out="$(runuser -u "$USER_NAME" -- bash -c \
                    'cd "$1" 2>/dev/null || cd /; . "$1/.config/vlacky/env.sh" >/dev/null 2>&1; exec python3 "$2" doctor' \
                    _ "$home" "$repo/tools/vlacky.py" 2>&1)" \
                    || doctor_code=$?
            fi
        else
            # The target user themself (home_ok excludes every other
            # account): source their own env file.
            if [ -n "$doctor_args" ]; then
                # shellcheck disable=SC2016  # script for bash -c
                doctor_out="$(bash -c \
                    '. "$1/.config/vlacky/env.sh" >/dev/null 2>&1; exec python3 "$2" doctor "$3"' \
                    _ "$home" "$repo/tools/vlacky.py" "$doctor_args" 2>&1)" \
                    || doctor_code=$?
            else
                # shellcheck disable=SC2016  # script for bash -c
                doctor_out="$(bash -c \
                    '. "$1/.config/vlacky/env.sh" >/dev/null 2>&1; exec python3 "$2" doctor' \
                    _ "$home" "$repo/tools/vlacky.py" 2>&1)" \
                    || doctor_code=$?
            fi
        fi
        if [ "$doctor_code" -eq 0 ]; then
            check_line PASS doctor "doctor $doctor_args exit 0 in $repo (as $USER_NAME)"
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
