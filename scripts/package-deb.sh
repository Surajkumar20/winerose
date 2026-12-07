#!/usr/bin/env bash
# Packs a Linux Release build into a .deb that installs Winerose system-wide:
#
#   VST3        /usr/lib/vst3/Winerose.vst3/        (the standard system VST3 folder on Linux)
#   CLAP        /usr/lib/clap/Winerose.clap         (the standard system CLAP folder)
#   Standalone  /usr/bin/winerose + a desktop entry (/usr/share/applications/winerose.desktop)
#
# Usage: scripts/package-deb.sh <artefacts-dir> <deb-version> <out-dir>
#   <artefacts-dir>  e.g. build/ninja/src/plugin/Winerose_artefacts/Release
#   <deb-version>    e.g. 0.1.0, or 0.1.0~nightly202612081530 for a snapshot (sorts below 0.1.0)
#
# Needs dpkg-deb and dpkg-shlibdeps (package dpkg-dev). Runtime dependencies are taken from the binaries
# themselves with dpkg-shlibdeps; the X11 libraries JUCE opens at run time (dlopen) are added by hand.
set -euo pipefail
# On CI, trace every command: the end of the log then names whatever failed.
if [[ -n "${CI:-}" ]]; then PS4="+ [${BASH_SOURCE##*/}:\${LINENO}] "; set -x; fi

if [[ $# -ne 3 ]]; then
    echo "usage: $0 <artefacts-dir> <deb-version> <out-dir>" >&2
    exit 2
fi
artefacts=$(realpath "$1")
version=$2
outdir=$3

vst3="$artefacts/VST3/Winerose.vst3"
clap="$artefacts/CLAP/Winerose.clap"
standalone="$artefacts/Standalone/Winerose"
for required in "$vst3" "$clap" "$standalone"; do
    [[ -e "$required" ]] || { echo "Missing build output: $required" >&2; exit 1; }
done

arch=$(dpkg --print-architecture)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
root="$work/root"

install -d "$root/usr/lib/vst3" "$root/usr/lib/clap" "$root/usr/bin" "$root/usr/share/applications" \
           "$root/usr/share/doc/winerose" "$root/DEBIAN"
cp -R "$vst3" "$root/usr/lib/vst3/"
install -m 0755 "$clap" "$root/usr/lib/clap/Winerose.clap"
install -m 0755 "$standalone" "$root/usr/bin/winerose"
install -m 0644 "$(dirname "$0")/../installer/linux/winerose.desktop" "$root/usr/share/applications/"
strip --strip-unneeded "$root/usr/bin/winerose" "$root/usr/lib/clap/Winerose.clap" \
      "$root/usr/lib/vst3/Winerose.vst3/Contents/"*-linux/Winerose.so

cat > "$root/usr/share/doc/winerose/copyright" <<'EOF'
Winerose wavetable synthesizer.
Third-party code: JUCE (AGPLv3 / commercial), hiir (WTFPL v2), pffft (BSD-like), zstd (BSD), zlib (zlib),
nlohmann/json (MIT), clap-juce-extensions (MIT).
EOF

# Shared-library dependencies of everything we ship.
mkdir -p "$work/shlibs/debian"
printf 'Source: winerose\n\nPackage: winerose\nArchitecture: any\n' > "$work/shlibs/debian/control"
so_file=$(ls "$root/usr/lib/vst3/Winerose.vst3/Contents/"*-linux/Winerose.so)
shlibs=""
if out=$(cd "$work/shlibs" && dpkg-shlibdeps -O --ignore-missing-info \
             -e"$root/usr/bin/winerose" -e"$root/usr/lib/clap/Winerose.clap" -e"$so_file" 2> "$work/shlibdeps.err"); then
    shlibs=$(sed -n 's/^shlibs:Depends=//p' <<< "$out")
else
    # Not fatal: the hand-written list below covers what JUCE links on Linux.
    msg=$(cat "$work/shlibdeps.err"); msg=${msg//$'\n'/'%0A'}
    echo "::warning title=dpkg-shlibdeps failed; using the fallback dependency list::$msg"
    shlibs="libc6, libasound2"
fi
# Libraries JUCE links or opens at run time (dlopen, so dpkg-shlibdeps cannot see the X11 ones).
runtime="libfreetype6, libfontconfig1, libx11-6, libxext6, libxrandr2, libxinerama1, libxcursor1, libxrender1"
depends="${shlibs:+$shlibs, }$runtime"
echo "Depends: $depends"

installed_size=$(du -sk "$root/usr" | cut -f1)
cat > "$root/DEBIAN/control" <<EOF
Package: winerose
Version: $version
Section: sound
Priority: optional
Architecture: $arch
Installed-Size: $installed_size
Depends: $depends
Maintainer: Winerose <noreply@users.noreply.github.com>
Homepage: https://github.com/Surajkumar20/winerose
Description: Winerose wavetable synthesizer (VST3, CLAP, Standalone)
 A wavetable / hybrid synthesizer that loads Serum 2 and Serum 1 presets.
 Installs the VST3 plug-in into /usr/lib/vst3, the CLAP plug-in into
 /usr/lib/clap and the standalone application as /usr/bin/winerose.
EOF

mkdir -p "$outdir"
deb="$outdir/winerose_${version}_${arch}.deb"
dpkg-deb --root-owner-group --build "$root" "$deb"
echo "Packed: $deb"
dpkg-deb --info "$deb"
dpkg-deb --contents "$deb"
