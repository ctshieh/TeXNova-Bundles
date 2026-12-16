#!/bin/sh
# Builds the TeXNova Bundle Manager archives and their index:
#
#   sh build-bundle-packages.sh TEXLIVE_ROOT CWTEX_DIR OUTPUT_DIR
#
# TEXLIVE_ROOT is a TeX Live tree with tlpkg/texlive.tlpdb and texmf-dist
# holding at least the cjk and arphic packages and arphic-ttf's
# ARPHICPL.txt (an installed TeX Live, or one made by
# fetch-texlive-packages.sh from tlnet). CWTEX_DIR is the unpacked
# cwtex-q-fonts-TTFs v0.42 release (ttf/, copying.txt, license.txt,
# OFL.txt, README.md), converted by build-cwtexq-package.sh.
# Runs on macOS and Linux (GitHub Actions); needs python3 and rsync.
#
# Writes to OUTPUT_DIR:
#   cjk-<version>.tar.gz, arphic-<version>.tar.gz, cwtex-q-fonts-<version>.tar.gz
#       one directory <package>/ holding the texmf tree and manifest.json,
#       reproducible (owner 0, fixed times);
#   index.json
#       {format: 1, packages: [{name, version, title, summary, licenses,
#        depends, provides, category, archive, archiveSize, archiveSha256,
#        manifestSha256, installedSize, files}]}
#   catalog-entries.json
#       the same packages as TeXNova-Bundles catalog entries (kind "texmf",
#       id, version, asset, bytes, sha256, category, ...), for its signed
#       catalog.json.
#
# manifest.json (format 1), inside each archive, as the app reads it
# (macos/BundleManager.swift):
#   package, version, title, summary, category, depends: [name],
#   provides: {styles: [..]} | {families: [..]},
#   licenses: [{id, files: [path], note}], notice: path,
#   source: {url, included: [path], note},
#   files: {path: {size, sha256}}  (every file but manifest.json)
# The app installs a package only if every file matches, and nothing else is
# in the archive; from a server it also checks the archive's SHA-256 in the
# signed catalog.
set -eu

[ "$#" -eq 3 ] || { echo 'Usage: sh build-bundle-packages.sh TEXLIVE_ROOT CWTEX_DIR OUTPUT_DIR' >&2; exit 2; }
texlive=$(cd "$1" && pwd)
cwtex=$(cd "$2" && pwd)
mkdir -p "$3"
out=$(cd "$3" && pwd)
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)

stage=$(mktemp -d "${TMPDIR:-/tmp}/texnova-bundle-packages.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT

sh "$here/build-texmf-gpl.sh" "$texlive" "$stage/trees" "$here/packages-cjk.txt" cjk
sh "$here/build-cwtexq-package.sh" "$cwtex/ttf" "$stage/trees"

python3 -I - "$stage/trees" "$out" "$texlive" <<'EOF'
import gzip, hashlib, io, json, os, re, shutil, sys, tarfile

trees, out, texlive = sys.argv[1], sys.argv[2], sys.argv[3]

def tlpdb_record(name):
    text = open(os.path.join(texlive, "tlpkg/texlive.tlpdb"), encoding="utf-8").read()
    release = re.search(r"^depend release/(\S+)", text, re.M).group(1)
    record = re.search(r"^name " + re.escape(name) + r"\n(.*?)(?:\n\n|\Z)", text, re.M | re.S).group(1)
    revision = re.search(r"^revision (\d+)", record, re.M).group(1)
    runfiles, inside = [], False
    for line in record.split("\n"):
        if line.startswith("runfiles"):
            inside = True
        elif not line.startswith(" "):
            inside = False
        elif inside:
            runfiles.append(line.split()[0][len("texmf-dist/"):])
    return release, revision, runfiles

# arphic: TeX Live's package, unmodified, with the Arphic Public License
# from arphic-ttf (the arphic package itself carries no license text).
release, revision, runfiles = tlpdb_record("arphic")
arphic = os.path.join(trees, "arphic")
for path in runfiles:
    os.makedirs(os.path.dirname(os.path.join(arphic, path)), exist_ok=True)
    shutil.copyfile(os.path.join(texlive, "texmf-dist", path), os.path.join(arphic, path))
os.makedirs(os.path.join(arphic, "LICENSES"))
shutil.copyfile(os.path.join(texlive, "texmf-dist/doc/fonts/arphic-ttf/ARPHICPL.txt"), os.path.join(arphic, "LICENSES/ARPHICPL.txt"))
with open(os.path.join(arphic, "NOTICE.txt"), "w", encoding="utf-8") as handle:
    handle.write(f"""TeXNova arphic: TeX Live {release} package arphic, revision {revision}, unmodified.
{len(runfiles)} run-time files: the Type 1 fonts, TFMs, VFs and maps of the Arphic
families bsmi (AR PL Mingti2L Big5), bkai (AR PL KaitiM Big5), gbsn (AR PL
SungtiL GB) and gkai (AR PL KaitiM GB), by Werner Lemberg and others from the
Arphic Technology TrueType fonts. License: Arphic Public License,
LICENSES/ARPHICPL.txt (from TeX Live's arphic-ttf). Complete package:
https://ctan.org/pkg/arphic, TeX Live tlnet archive arphic.tar.xz r{revision}.
""")
files = {}
for directory, _, names in os.walk(arphic):
    for entry in names:
        full = os.path.join(directory, entry)
        files[os.path.relpath(full, arphic)] = None
json.dump({"format": 1, "package": "arphic", "version": f"texlive-{release}-r{revision}",
           "files": {path: {"size": os.path.getsize(os.path.join(arphic, path)),
                             "sha256": hashlib.sha256(open(os.path.join(arphic, path), "rb").read()).hexdigest()} for path in files}},
          open(os.path.join(arphic, "manifest.json"), "w", encoding="utf-8"))

def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()

CWTEX_DOC = "doc/fonts/cwtex-q-fonts"
META = {
    "cjk": {
        "category": "cjk",
        "title": "CJK 巨集套件（CJK.sty、CJKutf8.sty）",
        "summary": "pdfLaTeX 的 CJK／CJKutf8 環境。GPL，原封不動取自 TeX Live。",
        "depends": [],
        "provides": {"styles": ["CJK", "CJKfntef", "CJKnumb", "CJKspace", "CJKulem", "CJKutf8",
                                "CJKvert", "pshan", "MULEenc", "pinyin", "ruby"]},
        "licenses": [{"id": "GPL-2.0-or-later", "files": ["LICENSES/GPL-2.0-cjk.txt"],
                      "note": "未修改的 TeX Live 檔案，獨立存放；TeXNova 只把它們當作 TeX 輸入讀取。"}],
        "notice": "NOTICE.txt",
        "source": {"url": "https://ctan.org/pkg/cjk", "included": [],
                   "note": "完整原始碼在 CTAN 與 TeX Live（texmf-dist/source、tlnet 封存檔），版本見 NOTICE.txt。"},
    },
    "arphic": {
        "category": "cwtex",
        "title": "文鼎 Arphic 字型（bsmi、bkai、gbsn、gkai）",
        "summary": "CJKutf8 的 bsmi（明）、bkai（楷）、gbsn（宋）、gkai（楷）Type 1 字型、TFM 與 VF，原封不動取自 TeX Live。",
        "depends": ["cjk"],
        "provides": {"families": ["bsmi", "bkai", "gbsn", "gkai"]},
        "licenses": [{"id": "Arphic-1999", "files": ["LICENSES/ARPHICPL.txt"],
                      "note": "Arphic Public License；未修改的 TeX Live 檔案。"}],
        "notice": "NOTICE.txt",
        "source": {"url": "https://ctan.org/pkg/arphic", "included": [],
                   "note": "TeX Live tlnet 的 arphic 封存檔，版本見 NOTICE.txt。"},
    },
    "cwtex-q-fonts": {
        "category": "cwtex",
        "title": "cwTeX Q 字型（cwming 等 CJKutf8 Type 1 字族）",
        "summary": "明、楷、黑、圓、仿宋五款 cwTeX Q，供 CJKutf8 的 cwming／cwkai／cwhei／cwyuan／cwfangsong 與 ZH 版使用。",
        "depends": ["cjk"],
        "provides": {"families": ["cwming", "cwkai", "cwhei", "cwyuan", "cwfangsong",
                                  "tnming", "tnkai", "tnhei", "tnyuan", "tnfangsong",
                                  "cwmingzh", "cwkaizh", "cwheizh", "cwyuanzh", "cwfangsongzh",
                                  "shenming", "shenhei", "shenfs"]},
        "licenses": [
            {"id": "GPL-2.0-or-later WITH font-embedding-exception",
             "files": [CWTEX_DOC + "/license.txt", CWTEX_DOC + "/copying.txt"],
             "note": "一般版五字族（cwming 等）。嵌入這些字型的文件不因此受 GPL 約束（copying.txt 的字型例外）。"},
            {"id": "OFL-1.1", "files": [CWTEX_DOC + "/OFL.txt"],
             "note": "ZH 版五字族（cwmingzh 等）。"},
        ],
        "notice": CWTEX_DOC + "/NOTICE.txt",
        "source": {"url": "https://github.com/l10n-tw/cwtex-q-fonts-TTFs/releases/tag/v0.42",
                   "included": [CWTEX_DOC + "/source", CWTEX_DOC + "/tool"],
                   "note": "GPL 字型的來源 TTF 與轉換工具隨套件附上（GPL-2 第 3(a) 條）。"},
    },
}

index = []
for name in ("cjk", "arphic", "cwtex-q-fonts"):
    root = os.path.join(trees, name)
    manifest = json.load(open(os.path.join(root, "manifest.json"), encoding="utf-8"))
    assert manifest["package"] == name and manifest["format"] == 1
    # Every file on disk is listed, with its size and digest.
    on_disk = set()
    for directory, _, names in os.walk(root):
        for entry in names:
            path = os.path.relpath(os.path.join(directory, entry), root)
            if path != "manifest.json":
                on_disk.add(path)
    # The builders' MANIFEST.tsv is not in their manifest.json: list it too.
    if "MANIFEST.tsv" in on_disk and "MANIFEST.tsv" not in manifest["files"]:
        full = os.path.join(root, "MANIFEST.tsv")
        manifest["files"]["MANIFEST.tsv"] = {"size": os.path.getsize(full), "sha256": sha256(full)}
    assert on_disk == set(manifest["files"]), sorted(on_disk ^ set(manifest["files"]))
    for path, record in manifest["files"].items():
        full = os.path.join(root, path)
        assert os.path.getsize(full) == record["size"] and sha256(full) == record["sha256"], path
    meta = META[name]
    for licence in meta["licenses"]:
        for path in licence["files"]:
            assert path in manifest["files"], path
    assert meta["notice"] in manifest["files"]
    manifest.update(meta)
    manifest["package"] = name
    with open(os.path.join(root, "manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest, handle, indent=1, sort_keys=True, ensure_ascii=False)
        handle.write("\n")
    archive = f"{name}-{manifest['version']}.tar.gz"
    target = os.path.join(out, archive)
    partial = target + ".partial"
    # Reproducible: sorted members, owner 0, one fixed time, gzip without a timestamp.
    with open(partial, "wb") as raw, gzip.GzipFile(fileobj=raw, mode="wb", mtime=0, compresslevel=9) as packed, \
            tarfile.open(fileobj=packed, mode="w", format=tarfile.PAX_FORMAT) as tar:
        for path in ["manifest.json"] + sorted(manifest["files"]):
            info = tar.gettarinfo(os.path.join(root, path), arcname=f"{name}/{path}")
            info.uid = info.gid = 0
            info.uname = info.gname = ""
            info.mtime = 1767225600  # 2026-01-01
            info.mode = 0o644
            with open(os.path.join(root, path), "rb") as handle:
                tar.addfile(info, handle)
    os.replace(partial, target)
    entry = {key: manifest[key] for key in ("title", "summary", "licenses", "depends", "provides", "version", "category")}
    entry.update({
        "name": name,
        "archive": archive,
        "archiveSize": os.path.getsize(target),
        "archiveSha256": sha256(target),
        "manifestSha256": sha256(os.path.join(root, "manifest.json")),
        "installedSize": sum(record["size"] for record in manifest["files"].values()),
        "files": len(manifest["files"]),
    })
    index.append(entry)
    print(f"{archive}: {entry['files']} files, {entry['installedSize']} bytes installed, {entry['archiveSize']} bytes archived")

with open(os.path.join(out, "index.json"), "w", encoding="utf-8") as handle:
    json.dump({"format": 1, "packages": index}, handle, indent=1, sort_keys=True, ensure_ascii=False)
    handle.write("\n")

# The same packages as TeXNova-Bundles catalog entries (catalog.json schemaVersion 1).
catalog = [{
    "id": entry["name"], "version": entry["version"], "asset": entry["archive"], "bytes": entry["archiveSize"],
    "sha256": entry["archiveSha256"], "category": entry["category"], "kind": "texmf", "resourceAbi": 1,
    "title": entry["title"], "summary": entry["summary"], "licenses": entry["licenses"], "depends": entry["depends"],
    "provides": entry["provides"], "manifestSha256": entry["manifestSha256"],
    "installedSize": entry["installedSize"], "files": entry["files"],
} for entry in index]
with open(os.path.join(out, "catalog-entries.json"), "w", encoding="utf-8") as handle:
    json.dump(catalog, handle, indent=1, ensure_ascii=False)
    handle.write("\n")
EOF
echo "$out/index.json"
