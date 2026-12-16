#!/bin/sh
# Builds texmf-gpl: TeX Live packages under the GPL that TeXNova ships as
# separate, unmodified files next to the LPPL/OFL/PD bundle (build-texmf.sh).
#
#   sh build-texmf-gpl.sh TEXLIVE_ROOT OUTPUT_DIR [LIST NAME]
#
# With LIST and NAME it builds a Bundle Manager package instead: the packages
# of LIST (same format; packages-cmsuper.txt) into OUTPUT_DIR/NAME, plus
# manifest.json ({format: 1, package, version, files: {path: {size, sha256}}})
# and OUTPUT_DIR/NAME.manifest.sha256. It installs as
# ~/Library/Application Support/TeXNova/texmf/NAME/.
#
# packages-gpl.txt names the packages, one per line:
#   NAME<TAB>AUTHORS<TAB>LICENSE_TEXT<TAB>VERSION
# LICENSE_TEXT is the GPL text under texmf-dist/doc that the package ships;
# VERSION is `version=X` or a run-time file whose \fileversion gives it.
# Lines `only NAME PATH...` keep just those run-time files (relative to
# texmf-dist, shell patterns); `notice NAME FILE` also ships a doc file that
# states license terms (cm-super's font exception), in LICENSES/. Each file is copied as is, byte for byte;
# nothing here is compiled or linked into TeXNova's own programs, which only
# read these files as TeX input, as they read a user's TeX Live.
#
# Writes OUTPUT_DIR/texmf-gpl with the files laid out as under texmf-dist,
# MANIFEST.tsv (file, package, revision, license, SHA-256), LICENSES/ with
# the GPL texts, and NOTICE.txt naming each package, its version, authors and
# where its complete source is.
set -eu

[ "$#" -eq 2 ] || [ "$#" -eq 4 ] || { echo 'Usage: sh build-texmf-gpl.sh TEXLIVE_ROOT OUTPUT_DIR [LIST NAME]' >&2; exit 2; }
texlive=$1
out=$2
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
list=${3:-$here/packages-gpl.txt}
name=${4:-texmf-gpl}
tlpdb=$texlive/tlpkg/texlive.tlpdb
dist=$texlive/texmf-dist
[ -r "$tlpdb" ] && [ -d "$dist" ] || { echo "No TeX Live at $texlive" >&2; exit 1; }

stage=$(mktemp -d "${TMPDIR:-/tmp}/texnova-texmf-gpl.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
tree=$stage/$name
mkdir -p "$tree/LICENSES"
manifest=$tree/MANIFEST.tsv
printf 'file\tpackage\trevision\tlicense\tsha256\n' > "$manifest"
notice=$tree/NOTICE.txt
release=$(sed -n 's/^depend release\///p' "$tlpdb" | head -1)
cat > "$notice" <<EOF
TeXNova $name: TeX Live $release packages under the GNU General Public
License, shipped unmodified as separate files. TeXNova's programs read them as
TeX input only; they are not part of TeXNova's own code. Each package's
complete source, as distributed by CTAN and TeX Live, is at the address given
below. The license texts are in LICENSES/. MANIFEST.tsv lists every file with
its TeX Live revision and SHA-256.

EOF

grep '^only ' "$list" > "$stage/only" || true
grep '^notice ' "$list" > "$stage/notice" || true
grep -v '^#' "$list" | grep -v '^only ' | grep -v '^notice ' | grep -v '^[[:space:]]*$' | while IFS="$(printf '\t')" read -r name authors license_text version_file; do
    # The package's tlpdb record: revision, license, CTAN path, run-time files.
    awk -v name="$name" '
        $0 == "name " name { found = 1; next }
        found && /^$/ { exit }
        found && /^revision / { print "revision\t" $2 }
        found && /^catalogue-license / { print "license\t" $2 }
        found && /^catalogue-ctan / { print "ctan\t" $2 }
        found && /^runfiles/ { files = 1; next }
        found && /^[^ ]/ { files = 0 }
        found && files { sub(/^ /, ""); sub(/ .*/, ""); sub(/^texmf-dist\//, ""); print "file\t" $0 }
    ' "$tlpdb" > "$stage/$name.record"
    revision=$(awk -F'\t' '$1 == "revision" { print $2 }' "$stage/$name.record")
    license=$(awk -F'\t' '$1 == "license" { print $2 }' "$stage/$name.record")
    ctan=$(awk -F'\t' '$1 == "ctan" { print $2 }' "$stage/$name.record")
    [ -n "$revision" ] || { echo "No TeX Live package $name" >&2; exit 1; }
    case $license in
        gpl*) ;;
        *) echo "$name is $license, not GPL: it belongs in packages.txt" >&2; exit 1 ;;
    esac
    awk -F'\t' '$1 == "file" { print $2 }' "$stage/$name.record" > "$stage/$name.paths"
    patterns=$(awk -v name="$name" '$1 == "only" && $2 == name { for (i = 3; i <= NF; i++) print $i }' "$stage/only")
    if [ -n "$patterns" ]; then
        : > "$stage/$name.kept"
        for pattern in $patterns; do
            kept=$(while IFS= read -r file; do case $file in ($pattern) printf '%s\n' "$file" ;; esac; done < "$stage/$name.paths")
            [ -n "$kept" ] || { echo "only $name $pattern: no such run-time file" >&2; exit 1; }
            printf '%s\n' "$kept" >> "$stage/$name.kept"
        done
        sort -u "$stage/$name.kept" > "$stage/$name.paths"
    fi
    while IFS= read -r file; do
        [ -f "$dist/$file" ] || { echo "Missing $dist/$file" >&2; exit 1; }
    done < "$stage/$name.paths"
    rsync -a --files-from="$stage/$name.paths" "$dist/" "$tree/"
    (cd "$tree" && tr '\n' '\0' < "$stage/$name.paths" | xargs -0 shasum -a 256) |
        awk -v name="$name" -v revision="$revision" -v license="$license" \
            '{ printf "%s\t%s\t%s\t%s\t%s\n", substr($0, 67), name, revision, license, substr($0, 1, 64) }' >> "$manifest"
    # The GPL text the package itself ships.
    grep -q 'Version 2, June 1991' "$dist/$license_text" ||
        { echo "$dist/$license_text is not the GPL version 2 text" >&2; exit 1; }
    text=LICENSES/GPL-2.0-$name.txt
    cp "$dist/$license_text" "$tree/$text"
    printf '%s\t%s\t%s\t%s (license text)\t%s\n' "$text" "$name" "$revision" "$license" \
        "$(shasum -a 256 "$tree/$text" | cut -d' ' -f1)" >> "$manifest"
    case $version_file in
        (version=*) version=${version_file#version=} ;;
        (*) version=$(sed -n 's/^\\def\\fileversion{\([^}]*\)}.*/\1/p' "$tree/$version_file" | head -1) ;;
    esac
    extra=
    for file in $(awk -v name="$name" '$1 == "notice" && $2 == name { print $3 }' "$stage/notice"); do
        copy=LICENSES/$name-$(basename "$file").txt
        cp "$dist/$file" "$tree/$copy"
        printf '%s\t%s\t%s\t%s (license terms)\t%s\n' "$copy" "$name" "$revision" "$license" \
            "$(shasum -a 256 "$tree/$copy" | cut -d' ' -f1)" >> "$manifest"
        extra="$extra, $copy"
    done
    count=$(wc -l < "$stage/$name.paths" | tr -d ' ')
    cat >> "$notice" <<EOF
$name $version (TeX Live revision $revision), $license
  Authors: $authors
  Source: https://ctan.org/tex-archive$ctan (CTAN), and TeX Live's
          texmf-dist/source and tlnet archives for revision $revision
  Files: $count run-time files, unmodified$( [ -n "$patterns" ] && printf ' (a subset of the package)'); license text LICENSES/GPL-2.0-$name.txt$extra

EOF
done

sum=$(shasum -a 256 "$notice" | cut -d' ' -f1)
printf 'NOTICE.txt\ttexnova\t-\tpd (TeXNova)\t%s\n' "$sum" >> "$manifest"
if [ "$#" -eq 4 ]; then
    version=texlive-$release-$(shasum -a 256 "$manifest" | cut -c1-16)
    python3 -I -c '
import json, os, sys
root = sys.argv[1]
files = {}
for line in open(os.path.join(root, "MANIFEST.tsv"), encoding="utf-8").read().splitlines()[1:]:
    path, digest = line.split("\t")[0], line.split("\t")[4]
    files[path] = {"size": os.path.getsize(os.path.join(root, path)), "sha256": digest}
json.dump({"format": 1, "package": sys.argv[2], "version": sys.argv[3], "files": files},
          open(os.path.join(root, "manifest.json"), "w", encoding="utf-8"), indent=1, sort_keys=True)
' "$tree" "$name" "$version"
fi
rm -rf "${out:?}/$name"
mkdir -p "$out"
mv "$tree" "$out/$name"
if [ "$#" -eq 4 ]; then
    shasum -a 256 "$out/$name/manifest.json" | cut -d' ' -f1 > "$out/$name.manifest.sha256"
fi
printf '%s: %s files, %s\n' "$name" "$(($(wc -l < "$out/$name/MANIFEST.tsv") - 1))" "$(du -sh "$out/$name" | cut -f1)"
