#!/usr/bin/env python3
"""Compare a fresh texmf-index.json with the published one; write PACKAGES.md.

    texmf_index.py PUBLISHED_INDEX BUILT_INDEX OUTPUT_DIR TAG

BUILT_INDEX is the texmf-index.json written by
tools/texmf/build-bundle-packages.sh (schemaVersion 1, categories, entries of
kind "texmf"); PUBLISHED_INDEX the one on main, texmf/texmf-index.json (a
missing file means none). TAG is the new immutable release, texmf-YYYY.MM.DD,
that carries every archive.

Writes OUTPUT_DIR/texmf-index.json (compact) with
  - each entry's "url": https://github.com/ctshieh/TeXNova-Bundles/releases/download/TAG/<asset>
  - "serial": YYYYMMDD00 from TAG, or one more than the published serial if
    that is not smaller (the app refuses an index older than one it has seen),
and OUTPUT_DIR/PACKAGES.md, the public list of every package. Prints
"changed=true|false" for $GITHUB_OUTPUT: true when any package's id, version
or SHA-256 differs.
"""

import json
import re
import sys

RELEASES = "https://github.com/ctshieh/TeXNova-Bundles/releases/download/"


def size(count):
    for unit in ("B", "KB", "MB", "GB"):
        if count < 1000 or unit == "GB":
            return f"{count:.0f} {unit}" if unit == "B" else f"{count:.1f} {unit}"
        count /= 1000


def main():
    published_path, built_path, out, tag = sys.argv[1:5]
    date = re.fullmatch(r"texmf-(\d{4})\.(\d{2})\.(\d{2})", tag)
    assert date, f"tag {tag}: want texmf-YYYY.MM.DD"
    try:
        published = json.load(open(published_path, encoding="utf-8"))
    except FileNotFoundError:
        published = {"entries": []}
    built = json.load(open(built_path, encoding="utf-8"))
    assert built["schemaVersion"] == 1 and all(e.get("kind") == "texmf" for e in built["entries"])
    old = {(e["id"], e["version"], e["sha256"]) for e in published["entries"]}
    new = {(e["id"], e["version"], e["sha256"]) for e in built["entries"]}
    serial = max(int("".join(date.groups())) * 100, published.get("serial", 0) + 1)
    for entry in built["entries"]:
        assert "/" not in entry["asset"]
        entry["url"] = RELEASES + tag + "/" + entry["asset"]
    built = {"schemaVersion": 1, "serial": serial, "release": tag, **{k: v for k, v in built.items() if k != "schemaVersion"}}
    with open(f"{out}/texmf-index.json", "w", encoding="utf-8") as handle:
        json.dump(built, handle, ensure_ascii=False, separators=(",", ":"))

    categories = built["categories"]
    def label(category_id):
        category = next((c for c in categories if c["id"] == category_id), None)
        if not category:
            return category_id or "其他"
        own = category.get("name") or category["id"]
        return f"{label(category['parentId'])} › {own}" if category.get("parentId") else own

    entries = built["entries"]
    total = sum(e["bytes"] for e in entries)
    lines = [
        "# TeXNova TeX 套件總表",
        "",
        f"這份總表列出 release `{tag}`（序號 {serial}）收錄的每一個 TeX 套件。main 分支的 `texmf/texmf-index.json` 列出同樣的內容，"
        "並由 `texmf/texmf-index.json.sig` 簽章"
        "（RSA PKCS#1 v1.5 SHA-256，公開金鑰為 `bundle-trusted-public.pem`）。TeXNova（macOS、Windows、Linux）只安裝簽章有效、"
        "封存檔與其中每個檔案的 SHA-256 都相符的套件。封存檔為 `tar.xz`，內含一個 `<套件>/` 目錄（TDS 結構、ASCII 路徑、無連結）與 `manifest.json`。",
        "",
        "| 分類 | 套件 | 版本 | 內容 | 授權 | 下載 | 安裝後 | 檔案數 | 封存檔 SHA-256 |",
        "|---|---|---|---|---|---|---|---|---|",
    ]
    for entry in sorted(entries, key=lambda e: (label(e.get("category")), e["id"])):
        licenses = "；".join(l["id"] for l in entry.get("licenses", []))
        lines.append(
            f"| {label(entry.get('category'))} | `{entry['id']}` | {entry['version']} | {entry.get('title', '')} | {licenses} | "
            f"{size(entry['bytes'])} | {size(entry.get('installedSize', 0))} | {entry.get('files', '')} | `{entry['sha256']}` |"
        )
    lines += [
        "",
        f"合計下載 {size(total)}。相依：" + "；".join(f"`{e['id']}` 需要 " + "、".join(f"`{d}`" for d in e["depends"])
                                         for e in entries if e.get("depends")) + "。",
        "",
        "## 來源與授權",
        "",
        "- `cjk`、`arphic`、`ulem`、`accents`、`bbold`、`bbold-type1`、`esint`、`esint-type1`、`stmaryrd`、`titlesec`、`wrapfig`："
        "TeX Live tlnet 的原始檔案（含文件），未經修改（容器以 tlpdb 的 SHA-512 核對）。授權聲明在各套件的 README 與原始檔，"
        "LPPL 全文在 `LICENSES/`。",
        "- `cwtex-q-*`：由 cwTeX Q v0.42 TTF（https://github.com/l10n-tw/cwtex-q-fonts-TTFs）轉成 Type 1，每個字族一個套件，"
        "共用檔在 `cwtex-q-base`。一般版字族（cwming 等）採 GPL-2.0 以上授權並附字型嵌入例外，套件內附來源 TTF；"
        "ZH 版字族（cwmingzh 等）採 OFL 1.1。轉換工具在 `cwtex-q-base`。",
        "- `noto-cjk-tc`：notofonts/noto-cjk 標籤 Serif2.003、Sans2.004 的靜態 OTF（Regular、Bold），未修改，OFL 1.1。",
        "- 每個封存檔都附 `manifest.json`（每個檔案的大小與 SHA-256）和 `NOTICE.txt`。",
        "",
    ]
    with open(f"{out}/PACKAGES.md", "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines))
    print(f"changed={'true' if new != old else 'false'}")


if __name__ == "__main__":
    main()
