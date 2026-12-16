#!/usr/bin/env python3
"""Merge freshly built texmf packages into the published catalog.

    merge_catalog.py PUBLISHED_CATALOG ENTRIES OUTPUT_DIR RELEASE

PUBLISHED_CATALOG is the catalog.json of the latest release (its sample
bundles and categories are kept), ENTRIES the catalog-entries.json written by
tools/texmf/build-bundle-packages.sh (kind "texmf"). Writes OUTPUT_DIR/
catalog.json (unsigned) and OUTPUT_DIR/PACKAGES.md, the public list of every
package the release carries, and prints "changed=true|false" for
$GITHUB_OUTPUT: true when a texmf package's id, version or SHA-256 differs
from the published catalog's.
"""

import json
import sys

CATEGORIES = [
    {"id": "cjk", "name": "文字與語言"},
    {"id": "cwtex", "name": "CJK／cwTeX 字型支援", "parentId": "cjk"},
]


def size(count):
    for unit in ("B", "KB", "MB", "GB"):
        if count < 1000 or unit == "GB":
            return f"{count:.0f} {unit}" if unit == "B" else f"{count:.1f} {unit}"
        count /= 1000


def main():
    published_path, entries_path, out, release = sys.argv[1:5]
    try:
        published = json.load(open(published_path, encoding="utf-8"))
    except FileNotFoundError:
        published = {"schemaVersion": 1, "categories": [], "entries": []}
    built = json.load(open(entries_path, encoding="utf-8"))
    categories = list(published.get("categories", []))
    for category in CATEGORIES:
        if not any(existing["id"] == category["id"] for existing in categories):
            categories.append(category)
    kept = [entry for entry in published["entries"] if entry.get("kind") != "texmf"]
    old = {(e["id"], e["version"], e["sha256"]) for e in published["entries"] if e.get("kind") == "texmf"}
    new = {(e["id"], e["version"], e["sha256"]) for e in built}
    catalog = {"schemaVersion": 1, "categories": categories, "entries": kept + built}
    with open(f"{out}/catalog.json", "w", encoding="utf-8") as handle:
        json.dump(catalog, handle, ensure_ascii=False, separators=(",", ":"))

    names = {c["id"]: c.get("name") or c.get("label") or c["id"] for c in categories}
    def label(category_id):
        category = next((c for c in categories if c["id"] == category_id), None)
        if not category:
            return category_id or "其他"
        own = names[category_id]
        return f"{label(category['parentId'])} › {own}" if category.get("parentId") else own

    lines = [
        "# TeXNova Bundles 套件總表",
        "",
        f"發布：{release}。這份總表列出這次發布收錄的每一個套件；`catalog.json` 列出同樣的內容，並由 `catalog.json.sig` 簽章"
        "（RSA PKCS#1 v1.5 SHA-256，公開金鑰為 `bundle-trusted-public.pem`）。TeXNova 只安裝簽章有效、且每個檔案 SHA-256 都相符的套件。",
        "",
        "## TeX 套件（安裝到 TeXNova 的 texmf）",
        "",
        "| 分類 | 套件 | 版本 | 內容 | 授權 | 下載 | 安裝後 | 檔案數 | 封存檔 SHA-256 |",
        "|---|---|---|---|---|---|---|---|---|",
    ]
    for entry in sorted(built, key=lambda e: (label(e.get("category")), e["id"])):
        licenses = "；".join(l["id"] for l in entry.get("licenses", []))
        lines.append(
            f"| {label(entry.get('category'))} | `{entry['id']}` | {entry['version']} | {entry.get('title', '')} | {licenses} | "
            f"{size(entry['bytes'])} | {size(entry.get('installedSize', 0))} | {entry.get('files', '')} | `{entry['sha256']}` |"
        )
    lines += ["", "相依：" + "；".join(f"`{e['id']}` 需要 " + "、".join(f"`{d}`" for d in e["depends"]) for e in built if e.get("depends")) + "。", ""]
    if kept:
        lines += ["## 範例與驗證套件", "", "| 分類 | 套件 | 版本 | 涵蓋的 LaTeX 套件 | 下載 | SHA-256 |", "|---|---|---|---|---|---|"]
        for entry in sorted(kept, key=lambda e: (label(e.get("category")), e["id"])):
            lines.append(f"| {label(entry.get('category'))} | `{entry['id']}` | {entry['version']} | "
                         f"{'、'.join(entry.get('packages', []))} | {size(entry['bytes'])} | `{entry['sha256']}` |")
        lines.append("")
    lines += [
        "## 來源與授權",
        "",
        "- `cjk`、`arphic`：TeX Live tlnet 的原始檔案，未經修改（容器以 tlpdb 的 SHA-512 核對）。授權全文在各封存檔的 `LICENSES/`。",
        "- `cwtex-q-fonts`：由 cwTeX Q v0.42 TTF（https://github.com/l10n-tw/cwtex-q-fonts-TTFs）轉成 Type 1。一般版字族採 GPL-2.0 以上授權並附字型嵌入例外，"
        "封存檔內附來源 TTF 與轉換工具；ZH 版字族採 OFL 1.1。",
        "- 每個封存檔都附 `manifest.json`（每個檔案的大小與 SHA-256）和 `NOTICE.txt`。",
        "",
    ]
    with open(f"{out}/PACKAGES.md", "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines))
    print(f"changed={'true' if new != old else 'false'}")


if __name__ == "__main__":
    main()
