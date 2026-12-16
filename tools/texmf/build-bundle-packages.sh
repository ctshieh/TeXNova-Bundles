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
# OFL.txt, README.md), converted by build-cwtexq-package.sh. noto-cjk-tc is
# downloaded by build-noto-cjk-package.sh (NOTO_CJK_DIR: files already here).
# Runs on macOS and Linux (GitHub Actions); needs python3 and rsync.
#
# Writes to OUTPUT_DIR:
#   <package>-<version>.tar.xz for cjk (+ulem), arphic, accents, bbold(+-type1),
#       esint(+-type1), stmaryrd, titlesec, wrapfig, cwtex-q-base and
#       cwtex-q-{ming,kai,hei,yuan,fangsong}, noto-cjk-tc: one directory <package>/ holding
#       the texmf tree and manifest.json; reproducible (owner 0, fixed times,
#       xz preset 9 in one thread); paths ASCII, '/', no links, unique when
#       case is ignored, so Windows, Linux and macOS install the same tree;
#   index.json
#       {format: 1, packages: [{name, version, title, summary, licenses,
#        depends, provides, category, archive, archiveSize, archiveSha256,
#        manifestSha256, installedSize, files}]}
#   texmf-index.json
#       the same packages as a TeXNova-Bundles index (schemaVersion 1,
#       categories, entries of kind "texmf": id, version, asset, bytes,
#       sha256, category, ...), unsigned and without urls; TeXNova-Bundles'
#       tools/texmf_index.py adds each archive's release url and the serial,
#       and the signed result goes to main as texmf/texmf-index.json (+ .sig).
#       A local folder with this file and the archives works as a mirror.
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
sh "$here/build-noto-cjk-package.sh" "$stage/trees"

TEXNOVA_TEXMF_TOOLS=$here python3 -I - "$stage/trees" "$out" "$texlive" <<'EOF'
import hashlib, io, json, lzma, os, re, shutil, sys, tarfile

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

# Other TeX Live packages, unmodified: run-time and doc files (the docs carry
# each package's README and license statement), LICENSES/LPPL-1.3c.txt for the
# LPPL ones (licenses/ beside this script, from TeX Live's latex base), and a
# NOTICE. name: (title, summary, depends, license id)
HERE = os.environ["TEXNOVA_TEXMF_TOOLS"]
TEXLIVE = {
    "accents": ("accents（多重重音）", "LaTeX 的 \\accentset 與多重重音。", [], "MIT"),
    "bbold": ("bbold（黑板粗體）", "bbold 字型的 TFM、METAFONT 原始檔與 bbold.sty。", ["bbold-type1"], "BSD"),
    "bbold-type1": ("bbold Type 1 字型", "bbold 的 Type 1 字型與 map，供 PDF 內嵌。", [], "LicenseRef-other-free"),
    "esint": ("esint（積分符號）", "esint.sty 與 esint 字型的 TFM、METAFONT 原始檔。", ["esint-type1"], "LPPL-1.3c"),
    "esint-type1": ("esint Type 1 字型", "esint 的 Type 1 字型與 map，供 PDF 內嵌。", [], "LicenseRef-public-domain"),
    "stmaryrd": ("stmaryrd（St Mary Road 符號）", "stmaryrd.sty 與其字型（TFM、Type 1、map）。", [], "LPPL-1.3c"),
    "titlesec": ("titlesec（章節標題）", "titlesec 與 titletoc。", [], "MIT"),
    "wrapfig": ("wrapfig（文繞圖）", "wrapfig.sty。", [], "LPPL-1.3c"),
    "ulem": ("ulem（底線與刪除線）", "ulem.sty，CJKfntef、CJKulem 會用到。", [], "LicenseRef-other-free"),
}

def tlpdb_files(name):
    text = open(os.path.join(texlive, "tlpkg/texlive.tlpdb"), encoding="utf-8").read()
    record = re.search(r"^name " + re.escape(name) + r"\n(.*?)(?:\n\n|\Z)", text, re.M | re.S).group(1)
    files, inside = [], False
    for line in record.split("\n"):
        if line.startswith(("runfiles", "docfiles")):
            inside = True
        elif not line.startswith(" "):
            inside = False
        elif inside:
            files.append(line.split()[0][len("texmf-dist/"):])
    return files

for name, (title, summary, depends, licence) in TEXLIVE.items():
    release, revision, _ = tlpdb_record(name)
    files = tlpdb_files(name)
    root = os.path.join(trees, name)
    shutil.rmtree(root, ignore_errors=True)
    for path in files:
        os.makedirs(os.path.dirname(os.path.join(root, path)), exist_ok=True)
        shutil.copyfile(os.path.join(texlive, "texmf-dist", path), os.path.join(root, path))
    readmes = sorted(path for path in files if path.startswith("doc/") and re.search(r"/README[^/]*$", path))
    licence_files = list(readmes)
    if licence == "LPPL-1.3c":
        os.makedirs(os.path.join(root, "LICENSES"), exist_ok=True)
        shutil.copyfile(os.path.join(HERE, "licenses/LPPL-1.3c.txt"), os.path.join(root, "LICENSES/LPPL-1.3c.txt"))
        licence_files.insert(0, "LICENSES/LPPL-1.3c.txt")
    with open(os.path.join(root, "NOTICE.txt"), "w", encoding="utf-8") as handle:
        handle.write(f"""TeXNova {name}: TeX Live {release} package {name}, revision {revision}, unmodified.
{len(files)} files (run-time and documentation). License: {licence}; the package's
own statement is in its README and source files{", the LPPL text in LICENSES/LPPL-1.3c.txt" if licence == "LPPL-1.3c" else ""}.
Complete package: https://ctan.org/pkg/{name}, TeX Live tlnet archive {name}.tar.xz r{revision}.
""")
    entries = {}
    for directory, _, names in os.walk(root):
        for entry in names:
            full = os.path.join(directory, entry)
            entries[os.path.relpath(full, root).replace(os.sep, "/")] = {
                "size": os.path.getsize(full), "sha256": hashlib.sha256(open(full, "rb").read()).hexdigest()}
    json.dump({"format": 1, "package": name, "version": f"texlive-{release}-r{revision}", "files": entries},
              open(os.path.join(root, "manifest.json"), "w", encoding="utf-8"))
    TEXLIVE[name] = (title, summary, depends, licence, licence_files)

def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()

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

}

for name, (title, summary, depends, licence, licence_files) in TEXLIVE.items():
    META[name] = {
        "category": "latex",
        "title": title,
        "summary": summary + "原封不動取自 TeX Live。",
        "depends": depends,
        "provides": {"styles": sorted({os.path.basename(path)[:-4] for path in tlpdb_files(name) if path.endswith(".sty")})},
        "licenses": [{"id": licence, "files": licence_files, "note": "未修改的 TeX Live 檔案；授權聲明見 README 與原始檔。"}],
        "notice": "NOTICE.txt",
        "source": {"url": f"https://ctan.org/pkg/{name}", "included": [], "note": "TeX Live tlnet 封存檔，版本見 NOTICE.txt。"},
    }
# CJKfntef and CJKulem need ulem.
META["cjk"]["depends"] = ["ulem"]

META["noto-cjk-tc"] = {
    "category": "cwtex",
    "title": "Noto Serif／Sans CJK TC（XeLaTeX）",
    "summary": "思源宋體與思源黑體繁中版的 Regular 與 Bold，靜態 OpenType，供 XeLaTeX（fontspec、xeCJK）使用；未修改。",
    "depends": [],
    "provides": {"families": ["Noto Serif CJK TC", "Noto Sans CJK TC"]},
    "licenses": [{"id": "OFL-1.1", "files": ["doc/fonts/noto-cjk-tc/LICENSE"], "note": "未修改的 Noto CJK 字型。"}],
    "notice": "doc/fonts/noto-cjk-tc/NOTICE.txt",
    "source": {"url": "https://github.com/notofonts/noto-cjk", "included": [],
               "note": "標籤 Serif2.003、Sans2.004 的 OTF，SHA-256 見 NOTICE.txt。"},
}

# cwTeX Q: a shared base and one package per family (build-cwtexq-package.sh).
CWTEX = {"ming": "明體", "kai": "楷書", "hei": "黑體", "yuan": "圓體", "fangsong": "仿宋"}
SHEN = {"ming": ["shenming"], "hei": ["shenhei"], "fangsong": ["shenfs"]}
CWTEX_SOURCE = "https://github.com/l10n-tw/cwtex-q-fonts-TTFs/releases/tag/v0.42"
META["cwtex-q-base"] = {
    "category": "cwtex",
    "title": "cwTeX Q 共用檔",
    "summary": "cwTeX Q 各字族套件共用的說明與轉換工具；字型在 cwtex-q-ming 等字族套件。",
    "depends": ["cjk"],
    "provides": {},
    "licenses": [{"id": "GPL-2.0-or-later", "files": ["doc/fonts/cwtex-q-fonts/license.txt", "doc/fonts/cwtex-q-fonts/copying.txt"],
                  "note": "轉換工具是 GPL 字族對應原始碼的一部分。"}],
    "notice": "doc/fonts/cwtex-q-fonts/NOTICE.txt",
    "source": {"url": CWTEX_SOURCE, "included": ["doc/fonts/cwtex-q-fonts/tool"],
               "note": "轉換工具與說明。"},
}
for family, title in CWTEX.items():
    doc = f"doc/fonts/cwtex-q-{family}"
    META[f"cwtex-q-{family}"] = {
        "category": "cwtex",
        "title": f"cwTeX Q {title}（cw{family}、cw{family}zh）",
        "summary": f"CJKutf8 的 cw{family}（別名 tn{family}）與 ZH 版 cw{family}zh" +
                   (f"（別名 {'、'.join(SHEN[family])}）" if family in SHEN else "") + "：Type 1 字型、TFM、.fd 與 map。",
        "depends": ["cwtex-q-base"],
        "provides": {"families": [f"cw{family}", f"tn{family}", f"cw{family}zh"] + SHEN.get(family, [])},
        "licenses": [
            {"id": "GPL-2.0-or-later WITH font-embedding-exception", "files": [doc + "/license.txt", doc + "/copying.txt"],
             "note": f"cw{family}。嵌入這些字型的文件不因此受 GPL 約束（copying.txt 的字型例外）。"},
            {"id": "OFL-1.1", "files": [doc + "/OFL.txt"], "note": f"cw{family}zh。"},
        ],
        "notice": doc + "/NOTICE.txt",
        "source": {"url": CWTEX_SOURCE, "included": [doc + "/source"],
                   "note": "GPL 字族的來源 TTF 隨套件附上（GPL-2 第 3(a) 條），轉換工具在 cwtex-q-base。"},
    }

def portable(paths):
    """Paths every platform can hold: ASCII, '/', no '..', unique ignoring case."""
    seen = {}
    for path in paths:
        assert path.isascii() and "\\" not in path and ".." not in path.split("/") and not path.startswith("/"), path
        assert path.lower() not in seen, (path, seen.get(path.lower()))
        seen[path.lower()] = path

index = []
for name in ["cjk", "arphic", "cwtex-q-base"] + [f"cwtex-q-{family}" for family in CWTEX] + ["noto-cjk-tc"] + list(TEXLIVE):
    root = os.path.join(trees, name)
    manifest = json.load(open(os.path.join(root, "manifest.json"), encoding="utf-8"))
    assert manifest["package"] == name and manifest["format"] == 1
    # Every file on disk is listed, with its size and digest.
    on_disk = set()
    for directory, _, names in os.walk(root):
        for entry in names:
            full = os.path.join(directory, entry)
            assert not os.path.islink(full), full
            path = os.path.relpath(full, root).replace(os.sep, "/")
            if path != "manifest.json":
                on_disk.add(path)
    portable(on_disk)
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
    archive = f"{name}-{manifest['version']}.tar.xz"
    target = os.path.join(out, archive)
    partial = target + ".partial"
    # Reproducible: sorted members, owner 0, one fixed time, xz preset 9 in
    # one thread (Python's lzma), CRC64 as xz(1) writes it.
    with open(partial, "wb") as raw, lzma.LZMAFile(raw, mode="wb", format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC64, preset=9) as packed, \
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

# The same packages as a TeXNova-Bundles index (catalog.json's schema), for
# texmf-index.json and its signature.
entries = [{
    "id": entry["name"], "version": entry["version"], "asset": entry["archive"], "bytes": entry["archiveSize"],
    "sha256": entry["archiveSha256"], "category": entry["category"], "kind": "texmf", "resourceAbi": 1,
    "title": entry["title"], "summary": entry["summary"], "licenses": entry["licenses"], "depends": entry["depends"],
    "provides": entry["provides"], "manifestSha256": entry["manifestSha256"],
    "installedSize": entry["installedSize"], "files": entry["files"],
} for entry in index]
categories = [
    {"id": "latex", "name": "LaTeX 套件與符號字型"},
    {"id": "cjk", "name": "文字與語言"},
    {"id": "cwtex", "name": "CJK／cwTeX 字型支援", "parentId": "cjk"},
]
with open(os.path.join(out, "texmf-index.json"), "w", encoding="utf-8") as handle:
    json.dump({"schemaVersion": 1, "categories": categories, "entries": entries}, handle, indent=1, ensure_ascii=False)
    handle.write("\n")
EOF
echo "$out/index.json"
