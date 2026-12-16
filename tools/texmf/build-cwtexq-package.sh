#!/bin/sh
# Builds the cwtex-q-fonts Bundle Manager package: a texmf tree that the user
# installs as ~/Library/Application Support/TeXNova/texmf/cwtex-q-fonts/.
# It is not part of TeXNova.app.
#
#   sh build-cwtexq-package.sh TTF_DIR OUTPUT_DIR
#
# TTF_DIR is the ttf/ folder of cwtex-q-fonts-TTFs v0.42 (all ten TTFs; its
# parent holds copying.txt, license.txt, OFL.txt and README.md). The CJK
# macros are the separate cjk package (packages-cjk.txt), which this one
# depends on (manifest.json "depends").
# Writes OUTPUT_DIR/cwtex-q-fonts and OUTPUT_DIR/cwtex-q-fonts.manifest.sha256.
#
# Contents:
# - Type 1 subfonts, TFMs, map and .fd files from
#   novatex-core/tools/cwtexq-type1.py for the plain families (cwming cwkai
#   cwhei cwyuan cwfangsong, aliases tn*; GPL-2.0-or-later with a font
#   embedding exception) and the ZH families (cw*zh, aliases shenming shenhei
#   shenfs; OFL 1.1). The tool's .afm files are left out: TeX never reads them.
# - doc/fonts/cwtex-q-fonts: NOTICE.txt, the upstream license texts, the
#   conversion tool and its notes, and the five GPL source TTFs, so the GPL
#   fonts travel with their complete source (GPL-2 section 3(a)).
# - MANIFEST.tsv and manifest.json: every file's size and SHA-256.
#
# Python runs only here, offline; TeXNova itself never runs it.
set -eu

[ $# -eq 2 ] || { echo "usage: sh build-cwtexq-package.sh TTF_DIR OUTPUT_DIR" >&2; exit 2; }
ttf=$(cd "$1" && pwd)
mkdir -p "$2"
out=$(cd "$2" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
tool=${CWTEXQ_TOOL:-$here/../../novatex-core/tools/cwtexq-type1.py}
notes=${CWTEXQ_NOTES:-$here/../../novatex-core/tools/cwtexq-fonts.md}
upstream=$(dirname "$ttf")
version=0.42-1
plain="cwTeXQMing-Medium cwTeXQKai-Medium cwTeXQHei-Bold cwTeXQYuan-Medium cwTeXQFangsong-Medium"

for file in copying.txt license.txt OFL.txt README.md; do
    [ -f "$upstream/$file" ] || { echo "missing $upstream/$file" >&2; exit 1; }
done

stage=$(mktemp -d "${TMPDIR:-/tmp}/cwtexq-package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
# The tool checks every TTF against v0.42's SHA-256 and stops on any other.
python3 -I "$tool" "$stage/plain" --ttf-dir "$ttf"
python3 -I "$tool" "$stage/zh" --ttf-dir "$ttf" --zh

package=$out/cwtex-q-fonts
rm -rf "$package"
mkdir -p "$package/tex/latex/cwtex-q-fonts" "$package/fonts/tfm/cwtex-q-fonts" \
    "$package/fonts/type1/cwtex-q-fonts" "$package/fonts/map/pdftex/cwtex-q-fonts" \
    "$package/doc/fonts/cwtex-q-fonts/source" "$package/doc/fonts/cwtex-q-fonts/tool"
for build in plain zh; do
    cp "$stage/$build"/*.fd "$package/tex/latex/cwtex-q-fonts/"
    cp "$stage/$build"/*.tfm "$package/fonts/tfm/cwtex-q-fonts/"
    cp "$stage/$build"/*.pfb "$package/fonts/type1/cwtex-q-fonts/"
    cp "$stage/$build"/*.map "$package/fonts/map/pdftex/cwtex-q-fonts/"
    # The tool's manifest, less its timings: the same fonts give the same archive.
    python3 -I - "$stage/$build/cwtexq-manifest.json" "$package/doc/fonts/cwtex-q-fonts/tool/cwtexq-manifest-$build.json" <<'PY'
import json, sys
def drop(value):
    if isinstance(value, dict):
        return {key: drop(item) for key, item in value.items() if key != "seconds"}
    return [drop(item) for item in value] if isinstance(value, list) else value
with open(sys.argv[1], encoding="utf-8") as source:
    manifest = drop(json.load(source))
with open(sys.argv[2], "w", encoding="utf-8") as target:
    json.dump(manifest, target, indent=1, sort_keys=True, ensure_ascii=False)
    target.write("\n")
PY
done


doc=$package/doc/fonts/cwtex-q-fonts
cp "$upstream/copying.txt" "$upstream/license.txt" "$upstream/OFL.txt" "$doc/"
cp "$upstream/README.md" "$doc/README-upstream.md"
cp "$tool" "$notes" "$doc/tool/"
for stem in $plain; do cp "$ttf/$stem.ttf" "$doc/source/"; done

{
    cat <<EOF
cwtex-q-fonts $version: cwTeX Q fonts for CJKutf8 under pdfLaTeX and NovaTeX Gen-2
====================================================================================

TeXNova Bundle Manager package. Install root:
  ~/Library/Application Support/TeXNova/texmf/cwtex-q-fonts/

Fonts
  cwTeX Q v0.42, https://github.com/l10n-tw/cwtex-q-fonts-TTFs/releases/tag/v0.42
  Copyright: Tsong-Min Wu, Tsong-Huey Wu, Edward G.J. Lee and Chen-Pan Liao;
  the full notices are in copying.txt (plain families) and OFL.txt (ZH
  families), and each converted font program's /Notice names its source TTF.

  Plain families cwming cwkai cwhei cwyuan cwfangsong (aliases tnming tnkai
  tnhei tnyuan tnfangsong): GPL version 2 or later, with the font embedding
  exception in copying.txt (license.txt is the GPL text). Documents that
  embed these fonts are not thereby covered by the GPL. copying.txt reserves
  the names "cwTeX Q Ming Medium" and the other plain family names.

  ZH families cwmingzh cwkaizh cwheizh cwyuanzh cwfangsongzh (aliases shenming
  shenhei shenfs): SIL Open Font License 1.1 (OFL.txt). Reserved Font Names:
  "cwTeX Q MingZH Medium" and the other ZH names in OFL.txt; the converted
  fonts here are named cw<family>u<plane> and cw<family>zhu<plane> and use
  none of the reserved names.

Modification
  Every font is converted, not redrawn: each TTF is split into one Type 1
  font per Unicode plane (U+hh00-hhFF) with a TFM, by tool/cwtexq-type1.py
  (TeXNova, run with Python 3 and its standard library only). Quadratic
  outlines are raised to cubic ones, coordinates scaled from 1024 to 1000
  units per em and rounded; no glyph is added or changed. The .fd and .map
  files are generated by the same tool.

Source (GPL-2 section 3(a))
  source/ holds the five GPL TTFs the plain families were converted from:
EOF
    for stem in $plain; do
        printf '    %s.ttf  SHA-256 %s\n' "$stem" "$(shasum -a 256 "$ttf/$stem.ttf" | cut -d' ' -f1)"
    done
    cat <<EOF
  Rebuild: python3 -I tool/cwtexq-type1.py OUT --ttf-dir source
  (the ZH families: --zh, with the ZH TTFs from the release above).

Requires
  The cjk package (CJK.sty, CJKutf8.sty), a separate Bundle Manager download.
EOF
} > "$doc/NOTICE.txt"

# Manifests: MANIFEST.tsv (file, size, sha256) and manifest.json.
(cd "$package" && find . -type f ! -name MANIFEST.tsv ! -name manifest.json | sed 's|^\./||' | LC_ALL=C sort) > "$stage/files"
{
    printf 'file\tsize\tsha256\n'
    while IFS= read -r file; do
        printf '%s\t%s\t%s\n' "$file" "$(wc -c < "$package/$file" | tr -d ' ')" \
            "$(shasum -a 256 "$package/$file" | cut -d' ' -f1)"
    done < "$stage/files"
} > "$package/MANIFEST.tsv"
python3 -I -c '
import json, sys
rows = [line.rstrip("\n").split("\t") for line in open(sys.argv[1], encoding="utf-8")][1:]
files = {name: {"size": int(size), "sha256": digest} for name, size, digest in rows}
json.dump({"format": 1, "package": "cwtex-q-fonts", "version": sys.argv[2], "depends": ["cjk"], "files": files},
          open(sys.argv[3], "w", encoding="utf-8"), indent=1, sort_keys=True)
' "$package/MANIFEST.tsv" "$version" "$package/manifest.json"
shasum -a 256 "$package/manifest.json" | cut -d' ' -f1 > "$out/cwtex-q-fonts.manifest.sha256"
echo "cwtex-q-fonts $version: $(wc -l < "$stage/files" | tr -d ' ') files, $(du -sh "$package" | cut -f1)"
