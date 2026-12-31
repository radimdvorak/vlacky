#!/bin/bash -p
# Vlacky.sh: clean-environment launcher for the Linux package.
# (-p privileged mode: BASH_ENV, ENV, SHELLOPTS/BASHOPTS overrides and
# imported BASH_FUNC_* shell functions from the caller's environment
# are ignored. A /bin/bash shebang, unlike /usr/bin/env, also starts
# when the caller's PATH is empty.)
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

# Save the caller's PATH verbatim (the game receives it below via
# env -i), but never resolve the launcher's own helpers through it: a
# poisoned PATH could shadow readlink/dirname/basename/env. The
# launcher's own search path is the fixed system path, and env is
# resolved at a trusted absolute location.
# A PATH Bash invented itself (when the caller exported none) is a
# plain shell variable, not an exported one; only an exported PATH
# counts as the caller's, everything else gets the safe default.
caller_path=
if [[ $(declare -p PATH 2>/dev/null || true) == "declare -x "* ]]; then
    caller_path=$PATH
fi
if [[ -z $caller_path ]]; then
    caller_path=/usr/local/bin:/usr/bin:/bin
fi
PATH=/usr/bin:/bin
export PATH
env_bin=/usr/bin/env
if [[ ! -x $env_bin ]]; then
    env_bin=/bin/env
fi
if [[ ! -x $env_bin ]]; then
    echo "Vlacky.sh: chybí systémový program env (/usr/bin/env)." >&2
    exit 1
fi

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
    if [[ $name == PATH ]]; then
        # The saved caller PATH, not the launcher's trusted internal one.
        env_args+=("PATH=$caller_path")
    elif [[ -v $name ]]; then
        value=${!name}
        if [[ -n $value ]]; then
            env_args+=("$name=$value")
        fi
    fi
done
# Marker for the game's clean-environment gate (crash_reports.gd):
# set by the launcher itself here, never copied from the caller (it is
# not in the allowlist above).
env_args+=("VLACKY_CLEAN_ENV=1")

# GNU env accepts "--" as the end of its options only before the
# NAME=VALUE operands (after them it takes "--" as the command), and it
# still mistakes a program path containing "=" for another assignment.
# The latter case is rare (an "=" in the install directory name): hand
# the game to /bin/sh under env -i, which execs it directly (no "="
# parsing of the program path), after unsetting the variables a shell
# would otherwise add (PWD, OLDPWD, SHLVL, _). The caller's working
# directory is left untouched either way, so relative command line
# arguments keep their meaning.
if [[ $game == *=* ]]; then
    exec "$env_bin" -i -- "${env_args[@]}" /bin/sh -c 'unset PWD OLDPWD SHLVL _; exec "$@"' _ "$game" "$@"
fi
exec "$env_bin" -i -- "${env_args[@]}" "$game" "$@"
