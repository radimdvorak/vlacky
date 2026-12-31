#!/bin/bash
# Vlacky.sh: clean-environment launcher for the Linux package.
# (#!/bin/bash, not /usr/bin/env, so the script still starts when the
# caller's PATH is empty; the PATH fallback below then applies.)
#
# A native crash sends a minidump that contains the process environment.
# This launcher therefore starts Vlacky.x86_64 through `env -i` with a
# strict allowlist of the desktop/runtime variables the game needs, and
# forwards the caller's command line arguments unchanged. Everything
# else -- USER, LOGNAME, SHELL, PWD, SSH_*, *_TOKEN, *_KEY, *_SECRET,
# *_PASSWORD, SENTRY_DSN and any other shell variable -- is dropped, so
# passwords and access tokens from the player's shell cannot leak into
# a crash dump. Variables that are unset (or empty) in the caller's
# environment are not created; PATH falls back to a safe default.
# No eval is used anywhere.
#
# Installed by tools/linux.sh as Vlacky.sh next to Vlacky.x86_64.
set -euo pipefail

# The launcher's own helper commands (readlink, dirname) need a search
# path even when the caller's PATH is missing or empty; this default is
# then also the PATH the game receives. A caller's non-empty PATH is
# kept and forwarded verbatim below.
: "${PATH:=/usr/local/bin:/usr/bin:/bin}"
export PATH

# Resolve this script's own directory, following symlinks, so the game
# binary is found next to the real script even when Vlacky.sh is invoked
# through a symlink or from another directory. Paths with spaces are
# handled by quoting throughout.
script_path=${BASH_SOURCE[0]:-$0}
if resolved=$(readlink -f -- "$script_path" 2>/dev/null); then
    :
else
    # Fallback for a readlink without -f: resolve the link chain by hand.
    path=$script_path
    while [[ -L $path ]]; do
        link=$(readlink -- "$path")
        case $link in
            /*) path=$link ;;
            *) path=$(dirname -- "$path")/$link ;;
        esac
    done
    resolved=$(cd -- "$(dirname -- "$path")" >/dev/null 2>&1 && pwd)/$(basename -- "$path")
fi
dir=$(dirname -- "$resolved")
game=$dir/Vlacky.x86_64
if [[ ! -x $game ]]; then
    echo "Vlacky.sh: spustitelný soubor hry ($game) chybí." >&2
    exit 1
fi

# The exact allowlist. Keep it tight: every entry must be needed for the
# display, sound, language or user-folder handling of a desktop game.
allowlist=(
    # Core and paths
    HOME PATH TMPDIR
    # Display and desktop session
    DISPLAY XAUTHORITY WAYLAND_DISPLAY
    XDG_RUNTIME_DIR XDG_DATA_HOME XDG_CONFIG_HOME XDG_CACHE_HOME
    XDG_STATE_HOME XDG_SESSION_TYPE XDG_CURRENT_DESKTOP XDG_DATA_DIRS
    # Session bus
    DBUS_SESSION_BUS_ADDRESS
    # Audio
    PULSE_SERVER PULSE_RUNTIME_PATH
    PIPEWIRE_RUNTIME_DIR PIPEWIRE_REMOTE ALSA_CONFIG_PATH
    # Locale and time
    LANG LANGUAGE LC_ALL LC_CTYPE LC_MESSAGES LC_NUMERIC LC_TIME TZ
    # Graphics and the runtime loader
    LIBGL_ALWAYS_SOFTWARE DRI_PRIME
    __GLX_VENDOR_LIBRARY_NAME __NV_PRIME_RENDER_OFFLOAD
    MESA_LOADER_DRIVER_OVERRIDE MESA_GL_VERSION_OVERRIDE GALLIUM_DRIVER
    LD_LIBRARY_PATH
)

env_args=()
for name in "${allowlist[@]}"; do
    if [[ -v $name ]]; then
        value=${!name}
        if [[ -n $value ]]; then
            env_args+=("$name=$value")
        fi
    fi
done

exec env -i "${env_args[@]}" "$game" "$@"
