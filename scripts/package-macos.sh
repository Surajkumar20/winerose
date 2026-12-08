#!/usr/bin/env bash
# Packs a macOS Release build into one installer package (.pkg) that puts every format where hosts look:
#
#   VST3        /Library/Audio/Plug-Ins/VST3/Winerose.vst3
#   AU          /Library/Audio/Plug-Ins/Components/Winerose.component   (AU cache refreshed after install)
#   CLAP        /Library/Audio/Plug-Ins/CLAP/Winerose.clap
#   Standalone  /Applications/Winerose.app
#
# Each format is its own choice in the installer's "Customize" pane (all on by default).
#
# Usage: scripts/package-macos.sh <artefacts-dir> <version> <out-dir>
#   <artefacts-dir>  e.g. build/ninja/src/plugin/Winerose_artefacts/Release
#
# Bundles are ad-hoc code-signed (required for arm64 to load them); the package itself is unsigned, so
# Gatekeeper asks the user to allow it once (README: "Download"). Developer ID signing + notarization can be
# added here later without changing the layout.
set -euo pipefail
# On CI, trace every command: the end of the log then names whatever failed.
if [[ -n "${CI:-}" ]]; then PS4="+ [${BASH_SOURCE##*/}:\${LINENO}] "; set -x; fi

if [[ $# -ne 3 ]]; then
    echo "usage: $0 <artefacts-dir> <version> <out-dir>" >&2
    exit 2
fi
artefacts=$(cd "$1" && pwd)
version=$2
outdir=$3
here=$(cd "$(dirname "$0")" && pwd)
installer_dir="$here/../installer/macos"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# id | bundle (relative to artefacts) | install location
components=(
    "vst3|VST3/Winerose.vst3|/Library/Audio/Plug-Ins/VST3"
    "au|AU/Winerose.component|/Library/Audio/Plug-Ins/Components"
    "clap|CLAP/Winerose.clap|/Library/Audio/Plug-Ins/CLAP"
    "app|Standalone/Winerose.app|/Applications"
)

for entry in "${components[@]}"; do
    IFS='|' read -r id rel location <<< "$entry"
    bundle="$artefacts/$rel"
    [[ -d "$bundle" ]] || { echo "Missing build output: $bundle" >&2; exit 1; }

    stage="$work/stage-$id"
    mkdir -p "$stage"
    cp -R "$bundle" "$stage/"
    staged="$stage/$(basename "$bundle")"
    codesign --force --deep --sign - --timestamp=none "$staged"
    codesign --verify --deep --strict --verbose=2 "$staged" \
        || echo "::warning title=codesign --verify failed::$(basename "$staged") (ad-hoc signature applied anyway)"
    lipo -info "$staged"/Contents/MacOS/* || true

    # Never let Installer "relocate" a bundle to wherever an older copy with the same bundle ID lives:
    # the plug-in must land in the folder the hosts scan.
    plist="$work/$id-components.plist"
    pkgbuild --analyze --root "$stage" "$plist"
    cat "$plist"
    i=0
    while /usr/libexec/PlistBuddy -c "Print :$i" "$plist" > /dev/null 2>&1; do
        /usr/libexec/PlistBuddy -c "Set :$i:BundleIsRelocatable false" "$plist" 2> /dev/null \
            ||/usr/libexec/PlistBuddy -c "Add :$i:BundleIsRelocatable bool false" "$plist"
        i=$((i + 1))
    done

    scripts_args=()
    if [[ -d "$installer_dir/scripts-$id" ]]; then
        chmod +x "$installer_dir/scripts-$id/"*
        scripts_args=(--scripts "$installer_dir/scripts-$id")
    fi

    pkgbuild --root "$stage" \
             --component-plist "$plist" \
             --identifier "com.winerose.winerose.$id" \
             --version "$version" \
             --install-location "$location" \
             ${scripts_args[@]+"${scripts_args[@]}"} \
             "$work/winerose-$id.pkg"
done

sed "s/@VERSION@/$version/g" "$installer_dir/distribution.xml" > "$work/distribution.xml"
mkdir -p "$outdir"
pkg="$outdir/Winerose-$version-macOS-universal.pkg"
productbuild --distribution "$work/distribution.xml" \
             --package-path "$work" \
             --version "$version" \
             "$pkg"
echo "Packed: $pkg"
pkgutil --payload-files "$pkg" | grep -E '\.(vst3|component|clap|app)$' || true
