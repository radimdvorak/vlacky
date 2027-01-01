#!/usr/bin/env bash
# Linux counterpart of tools/sentry-sdk.ps1: stages the pinned Sentry SDK
# (SHA-256 verified) into a Godot project. Only Linux x86_64 files are
# written. A non-empty SENTRY_DSN replaces diagnostics/sentry.json;
# otherwise the project's file is left as it is.
# Keep the pin in sync with tools/sentry-sdk.ps1 and tools/vlacky_android.py.
set -euo pipefail

if [[ $# != 1 || ! -d ${1:-} ]]; then
    echo 'Použití: bash tools/sentry-sdk.sh <adresář projektu Godot>' >&2
    exit 2
fi
destination=$(cd -- "$1" && pwd)

version=2.5.0
sha256=32e11abe7adbc180a4dd849ae4345fc15514ca7d5404f6a20433021aecb22beb
url="https://github.com/getsentry/sentry-godot/releases/download/$version/sentry-godot-$version%2B96bfb46.zip"

fail() {
    echo "Sentry SDK: $1" >&2
    exit 1
}

# Refuse a bad DSN before any download or write; never print its value.
dsn=${SENTRY_DSN:-}
dsn_pattern='^https://[A-Za-z0-9]+@[A-Za-z0-9.-]+(:[0-9]+)?/[0-9]+$'
if [[ -n $dsn ]]; then
    (LC_ALL=C; [[ $dsn =~ $dsn_pattern ]]) ||
        fail 'SENTRY_DSN není HTTPS DSN projektu Sentry (přístupový token sem nepatří).'
fi

# One cache per user: the directory is private and the temp one may be shared.
cache_root=${TMPDIR:-/tmp}/vlacky-sentry-sdk-$(id -u)
cache=$cache_root/$version
# The temp directory may be shared: use only our own real directories.
for directory in "$cache_root" "$cache"; do
    mkdir -p -- "$directory"
    [[ ! -L $directory && -O $directory ]] || fail "nedůvěryhodný adresář cache: $directory"
    chmod 700 -- "$directory"
done
archive=$cache/sdk.zip
work=$(mktemp -d "$cache/work-XXXXXXXX")
config_partial=
cleanup() {
    rm -rf -- "$work"
    if [[ -n $config_partial ]]; then rm -f -- "$config_partial"; fi
}
trap cleanup EXIT

matches_pin() {
    printf '%s  %s\n' "$sha256" "$1" | sha256sum --check --status
}

if [[ ! -e $archive ]]; then
    curl --fail --silent --show-error --location --retry 3 --proto '=https' \
        --output "$work/download.zip" "$url" || fail 'stažení selhalo.'
    matches_pin "$work/download.zip" || fail 'nesouhlasí SHA-256 staženého archivu.'
    mv -- "$work/download.zip" "$archive"
fi
# Verify a private copy and extract that same copy, never the shared path.
cp -- "$archive" "$work/verified.zip"
matches_pin "$work/verified.zip" ||
    fail "poškozená cache, nesouhlasí SHA-256; smažte $archive a spusťte znovu."

python3 -I - "$work/verified.zip" "$destination" <<'PYTHON'
import os
import shutil
import stat
import sys
import tempfile
import zipfile

archive, destination = sys.argv[1:]
library = "addons/sentry/bin/linux/x86_64/"
# Archive member -> (path in the project, mode). Nothing else is extracted,
# so the archive cannot choose where a file lands.
files = [(name, name, 0o644) for name in (
    "addons/sentry/sentry.gdextension",
    "addons/sentry/LICENSE.md",
    library + "libsentry.linux.debug.x86_64.so",  # loaded by the editor import
    library + "libsentry.linux.release.x86_64.so",
)]
files.append((library + "crashpad_handler", library + "crashpad_handler", 0o755))
files.append(("addons/sentry/LICENSE.md", "diagnostics/Sentry-LICENSE.txt", 0o644))


def refuse(reason):
    sys.exit("Sentry SDK: " + reason)


with zipfile.ZipFile(archive) as bundle:
    for info in bundle.infolist():
        name = info.filename
        if name.startswith("/") or "\\" in name or ".." in name.split("/"):
            refuse("nebezpečná cesta v archivu: %r" % name)
        if stat.S_ISLNK(info.external_attr >> 16):
            refuse("symbolický odkaz v archivu: %r" % name)
    missing = sorted({member for member, _, _ in files} - set(bundle.namelist()))
    if missing:
        refuse("v archivu chybí " + ", ".join(missing))
    for member, relative, mode in files:
        target = os.path.join(destination, relative)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        # A name of our own: several runs may stage into one project.
        partial = tempfile.NamedTemporaryFile(
            dir=os.path.dirname(target), prefix=".sentry-", delete=False)
        try:
            with partial, bundle.open(member) as source:
                shutil.copyfileobj(source, partial)
            os.chmod(partial.name, mode)
            os.replace(partial.name, target)
        finally:
            if os.path.lexists(partial.name):
                os.unlink(partial.name)
PYTHON

if [[ -n $dsn ]]; then
    mkdir -p -- "$destination/diagnostics"
    # Written beside the target, so the rename replaces it in one step.
    config_partial=$(mktemp "$destination/diagnostics/.sentry-json-XXXXXXXX")
    jq -n --arg dsn "$dsn" '{dsn: $dsn}' > "$config_partial"
    chmod 644 -- "$config_partial"
    # -T keeps mv from moving the file *inside* a directory that sits at
    # the target path; refuse a directory (or any symlink) there outright
    # instead of silently replacing a link (-d follows symlinks).
    if [[ -d $destination/diagnostics/sentry.json || -L $destination/diagnostics/sentry.json ]]; then
        fail 'diagnostics/sentry.json je adresář nebo symbolický odkaz.'
    fi
    mv -fT -- "$config_partial" "$destination/diagnostics/sentry.json"
fi
echo "Sentry SDK $version připraveno (SHA-256 ověřen)."
