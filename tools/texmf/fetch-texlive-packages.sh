#!/bin/sh
# Makes a minimal TeX Live tree from tlnet for build-bundle-packages.sh:
#
#   sh fetch-texlive-packages.sh OUTPUT_DIR [PACKAGE ...]
#
# Downloads tlpkg/texlive.tlpdb (checked against texlive.tlpdb.sha512) and
# each package's run-time and doc containers (archive/NAME.tar.xz and
# NAME.doc.tar.xz, checked against the tlpdb's SHA-512), unpacked under
# OUTPUT_DIR/texmf-dist. Default packages: cjk arphic arphic-ttf. TLNET
# overrides the repository (default: one CTAN mirror, resolved once so every
# file comes from the same place).
set -eu

[ "$#" -ge 1 ] || { echo 'Usage: sh fetch-texlive-packages.sh OUTPUT_DIR [PACKAGE ...]' >&2; exit 2; }
out=$1
shift
[ "$#" -gt 0 ] || set -- cjk arphic arphic-ttf
mkdir -p "$out/tlpkg" "$out/texmf-dist"
base=${TLNET:-$(curl -fsSL -o /dev/null -w '%{url_effective}' https://mirror.ctan.org/systems/texlive/tlnet/tlpkg/texlive.tlpdb.sha512)}
base=${base%/tlpkg/texlive.tlpdb.sha512}
echo "tlnet: $base" >&2

sha512() { if command -v sha512sum >/dev/null; then sha512sum "$1"; else shasum -a 512 "$1"; fi | cut -d' ' -f1; }

curl -fsSL "$base/tlpkg/texlive.tlpdb" -o "$out/tlpkg/texlive.tlpdb"
curl -fsSL "$base/tlpkg/texlive.tlpdb.sha512" -o "$out/tlpkg/texlive.tlpdb.sha512"
[ "$(sha512 "$out/tlpkg/texlive.tlpdb")" = "$(cut -d' ' -f1 "$out/tlpkg/texlive.tlpdb.sha512")" ] ||
    { echo "texlive.tlpdb does not match its SHA-512" >&2; exit 1; }
# tlnet's tlpdb names relocatable files RELOC/...; an installed one, texmf-dist/....
sed 's|^ RELOC/| texmf-dist/|' "$out/tlpkg/texlive.tlpdb" > "$out/tlpkg/texlive.tlpdb.installed"
mv "$out/tlpkg/texlive.tlpdb.installed" "$out/tlpkg/texlive.tlpdb"

for name in "$@"; do
    for kind in containerchecksum doccontainerchecksum; do
        expected=$(awk -v name="$name" -v kind="$kind" '
            $0 == "name " name { found = 1; next }
            found && /^$/ { exit }
            found && $1 == kind { print $2 }' "$out/tlpkg/texlive.tlpdb")
        [ -n "$expected" ] || continue
        file=$name.tar.xz
        [ "$kind" = doccontainerchecksum ] && file=$name.doc.tar.xz
        curl -fsSL "$base/archive/$file" -o "$out/$file"
        [ "$(sha512 "$out/$file")" = "$expected" ] || { echo "$file does not match the tlpdb's SHA-512" >&2; exit 1; }
        # Containers hold paths relative to texmf-dist (RELOC).
        tar -xJf "$out/$file" -C "$out/texmf-dist"
        rm -f "$out/$file"
        echo "$file: ok" >&2
    done
done
