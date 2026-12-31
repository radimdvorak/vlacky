#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 2 ]]; then
    echo "Použití: bash tools/linux.sh <verze x.y.z> <výstup.tar.gz>" >&2
    exit 2
fi

version=$1
output=$(realpath -m -- "$2")
godot=${GODOT_CONSOLE:-godot}
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

if [[ ! $version =~ ^(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})$ ]]; then
    echo 'Verze musí být x.y.z; každá část 0–999 bez úvodních nul.' >&2
    exit 2
fi
code=$((BASH_REMATCH[1] * 1000000 + BASH_REMATCH[2] * 1000 + BASH_REMATCH[3]))
if ((code <= 1)); then
    echo 'Použijte verzi nejméně 0.0.2.' >&2
    exit 2
fi
if [[ $output != *.tar.gz || -e $output ]]; then
    echo 'Výstup musí být nová cesta končící na .tar.gz.' >&2
    exit 2
fi

stage=$(mktemp -d "${TMPDIR:-/tmp}/vlacky-linux-XXXXXXXX")
project=$stage/project
package=$stage/Vlacky
mkdir -p "$project" "$package/licenses"
echo "Linux staging a logy: $stage"

git -C "$root" ls-files -z --cached --others --exclude-standard -- \
    . ':!addons' ':!android' ':!tests' ':!tools' ':!work' ':!.github' |
    tar -C "$root" --null -T - -cf - |
    tar -C "$project" -xf -
sed -i -e "s/^config\/version=\"[^\"]*\"$/config\/version=\"$version\"/" \
    -e 's|^enabled=PackedStringArray("res://addons/android_updates/plugin.cfg")$|enabled=PackedStringArray()|' \
    "$project/project.godot"
jq --arg version "$version" --argjson code "$code" \
    '.version = $version | .version_code = $code' "$project/updates/release.json" > "$stage/release.json"
mv -- "$stage/release.json" "$project/updates/release.json"
# Pinned Sentry SDK; keeps the project's DSN unless SENTRY_DSN overrides it.
# Consent stays off in the game until an adult turns it on.
bash "$root/tools/sentry-sdk.sh" "$project"

check_log() {
    local log=$1
    sed -E $'s/\033\\[[0-9;]*m//g' "$log" |
        awk '/^[[:space:]]*(SCRIPT ERROR:|ERROR: )/ && !/^[[:space:]]*ERROR: Failed to read the root certificate store\./ {
            print > "/dev/stderr"; failed = 1
        } END { exit failed }'
}

"$godot" --headless --path "$project" --editor --import 2>&1 | tee "$stage/import.log"
check_log "$stage/import.log"
"$godot" --headless --path "$project" --export-release Linux "$package/Vlacky.x86_64" 2>&1 | tee "$stage/export.log"
check_log "$stage/export.log"
test -x "$package/Vlacky.x86_64" && test -s "$package/Vlacky.pck" || {
    echo 'Export Linuxu není úplný.' >&2
    exit 1
}
test -s "$package/libsentry.linux.release.x86_64.so" && test -x "$package/crashpad_handler" || {
    echo 'V exportu Linuxu chybí knihovna Sentry nebo spustitelný crashpad_handler.' >&2
    exit 1
}

# Clean-environment launcher: the game must be started through Vlacky.sh,
# so a native minidump cannot contain the player's shell environment.
install -m 0755 -- "$root/tools/linux-launcher.sh" "$package/Vlacky.sh"
test -x "$package/Vlacky.sh"

# Run the packaged game with separate storage, config and cache, through
# the launcher: this also proves XDG_*, LIBGL_ALWAYS_SOFTWARE and the
# forwarded command line arguments survive the clean environment.
mkdir -p "$stage/user/data" "$stage/user/config" "$stage/user/cache"
XDG_DATA_HOME="$stage/user/data" XDG_CONFIG_HOME="$stage/user/config" XDG_CACHE_HOME="$stage/user/cache" \
    LIBGL_ALWAYS_SOFTWARE=1 timeout 60s xvfb-run -a \
    "$package/Vlacky.sh" --display-driver x11 --rendering-method gl_compatibility \
    --audio-driver Dummy --quit-after 120 2>&1 | tee "$stage/game.log"
check_log "$stage/game.log"
grep -q 'OpenGL API .*Compatibility' "$stage/game.log"

cat > "$stage/licenses.gd" <<'GDSCRIPT'
extends SceneTree

func _initialize() -> void:
	var directory := OS.get_cmdline_user_args()[0]
	var license := FileAccess.open(directory.path_join("Godot.txt"), FileAccess.WRITE)
	license.store_string(Engine.get_license_text())
	license.close()
	license = FileAccess.open(directory.path_join("Godot-third-party.txt"), FileAccess.WRITE)
	var third_party := Engine.get_license_info()
	for library in third_party:
		license.store_string(library + "\n" + third_party[library] + "\n\n")
	license.close()
	quit()
GDSCRIPT
"$godot" --headless --path "$project" --script "$stage/licenses.gd" -- "$package/licenses"
test -s "$package/licenses/Godot.txt"
test -s "$package/licenses/Godot-third-party.txt"
cp -- "$root/LICENSE" "$package/licenses/Vlacky.txt"
cp -- "$root/assets/icons/tabler/LICENSE" "$package/licenses/Tabler.txt"
cp -- "$project/diagnostics/Sentry-LICENSE.txt" "$package/licenses/Sentry-LICENSE.txt"
printf 'Vláčky %s pro Linux x86_64 (OpenGL) – experimentální verze.\nRozbalte archiv a spusťte ./Vlacky.sh.\nVlacky.sh spouští hru jen s nezbytnými systémovými proměnnými (obraz, zvuk, jazyk, uživatelská složka) a zahodí ostatní proměnné vašeho prostředí,\ntakže typická hesla a přístupové klíče neodejdou ve výpisu po pádu; hodnoty předaných proměnných (například HOME a PATH) se ale mohou ve výpisu objevit.\nHlášení chyb se v Linuxu zapne jen přes ./Vlacky.sh; přímé spuštění ./Vlacky.x86_64 hlášení nezapne.\nAktualizace se stahuje ručně; hlášení chyb (Sentry) je dobrovolné a ve výchozím stavu vypnuté;\ndospělý ho může zapnout v nabídce ☰ → Pro rodiče → Hlášení chyb.\n' "$version" > "$package/CTI-ME.txt"

mkdir -p "$(dirname -- "$output")"
tar -C "$stage" -czf "$output" Vlacky
echo "Linux tar.gz: $output"
