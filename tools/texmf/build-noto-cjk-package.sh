#!/bin/sh
# Builds the noto-cjk-tc Bundle Manager package: Noto Serif CJK TC and Noto
# Sans CJK TC, Regular and Bold, as static OpenType (CFF) fonts that XeTeX
# can embed (not the variable fonts). The app installs it as
# <TeXNova texmf>/noto-cjk-tc/, where the Gen-2 worker's XeTeX font index
# finds every .otf.
#
#   sh build-noto-cjk-package.sh OUTPUT_DIR
#
# The fonts and the license come from notofonts/noto-cjk at the release tags
# below, checked against their SHA-256; NOTO_CJK_DIR may name a folder that
# already holds them (same names, same hashes). Writes OUTPUT_DIR/noto-cjk-tc/
# with manifest.json (format 1):
#   fonts/opentype/public/noto-cjk-tc/Noto{Serif,Sans}CJKtc-{Regular,Bold}.otf
#   doc/fonts/noto-cjk-tc/LICENSE   SIL Open Font License 1.1
#   doc/fonts/noto-cjk-tc/NOTICE.txt
set -eu

[ $# -eq 1 ] || { echo "usage: sh build-noto-cjk-package.sh OUTPUT_DIR" >&2; exit 2; }
mkdir -p "$1"
out=$(cd "$1" && pwd)
raw=https://raw.githubusercontent.com/notofonts/noto-cjk
version=sans2.004-serif2.003

# name  sha256  tag/path
fonts="NotoSerifCJKtc-Regular.otf 234301038e76e7c35c43113785024700c4e4fe7bdce1d1fbbc42fca7e6683798 Serif2.003/Serif/OTF/TraditionalChinese/NotoSerifCJKtc-Regular.otf
NotoSerifCJKtc-Bold.otf a4441a76dbf56719600c5dcbd5b5e5a068a20944cc41c959487a657133576ee6 Serif2.003/Serif/OTF/TraditionalChinese/NotoSerifCJKtc-Bold.otf
NotoSansCJKtc-Regular.otf dce08bd4fd91aa8aa76ed8fea4b694c2dfb8550f67871e326843212ddbeb88b4 Sans2.004/Sans/OTF/TraditionalChinese/NotoSansCJKtc-Regular.otf
NotoSansCJKtc-Bold.otf 3ee160e5015106e3ec1a394301df54fa9bbbf8a251519984aec5c0abc50840c0 Sans2.004/Sans/OTF/TraditionalChinese/NotoSansCJKtc-Bold.otf
LICENSE 6a73f9541c2de74158c0e7cf6b0a58ef774f5a780bf191f2d7ec9cc53efe2bf2 Serif2.003/Serif/LICENSE"

stage=$(mktemp -d "${TMPDIR:-/tmp}/noto-cjk-package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
echo "$fonts" | while read -r name sha source; do
    if [ -n "${NOTO_CJK_DIR:-}" ] && [ -f "$NOTO_CJK_DIR/$name" ]; then
        cp "$NOTO_CJK_DIR/$name" "$stage/$name"
    else
        curl -fsSL --retry 3 "$raw/$source" -o "$stage/$name"
    fi
    printf '%s  %s\n' "$sha" "$stage/$name" | shasum -a 256 -c --status || { echo "SHA-256 mismatch: $name" >&2; exit 1; }
done

package=$out/noto-cjk-tc
rm -rf "$package"
mkdir -p "$package/fonts/opentype/public/noto-cjk-tc" "$package/doc/fonts/noto-cjk-tc"
cp "$stage"/*.otf "$package/fonts/opentype/public/noto-cjk-tc/"
cp "$stage/LICENSE" "$package/doc/fonts/noto-cjk-tc/LICENSE"
{
    cat <<EOF
noto-cjk-tc $version: Noto Serif CJK TC and Noto Sans CJK TC
==============================================================

TeXNova Bundle Manager package: static OpenType (CFF) fonts for XeLaTeX
(fontspec, xeCJK), unmodified, from https://github.com/notofonts/noto-cjk
(Noto Serif CJK 2.003, tag Serif2.003; Noto Sans CJK 2.004, tag Sans2.004).
Regular and Bold of each; the other weights are not included.

  Each font's copyright notice is in its name table (copyright, trademark).
  License: SIL Open Font License 1.1, LICENSE.

Files (SHA-256):
EOF
    echo "$fonts" | while read -r name sha source; do printf '  %s  %s  (%s)\n' "$name" "$sha" "${source%%/*}"; done
} > "$package/doc/fonts/noto-cjk-tc/NOTICE.txt"

python3 -I - "$package" "$version" <<'PY'
import hashlib, json, os, sys
root, version = sys.argv[1:3]
files = {}
for directory, _, names in os.walk(root):
    for name in names:
        full = os.path.join(directory, name)
        rel = os.path.relpath(full, root).replace(os.sep, "/")
        if rel != "manifest.json":
            files[rel] = {"size": os.path.getsize(full), "sha256": hashlib.sha256(open(full, "rb").read()).hexdigest()}
json.dump({"format": 1, "package": "noto-cjk-tc", "version": version, "depends": [], "files": files},
          open(os.path.join(root, "manifest.json"), "w", encoding="utf-8"), indent=1, sort_keys=True)
print(f"noto-cjk-tc {version}: {len(files)} files, {sum(f['size'] for f in files.values())} bytes")
PY
