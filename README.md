# TeXNova Bundles

This repository distributes BridgeAIWorks resources for TeXNova. Use the signed catalog and versioned ZIP files attached to Releases. The first release contains `zh-hant-math` and `ams-core`.

The monthly workflow verifies the package inputs and prepares candidate artifacts when content changes. Candidates use a disposable test key. Production releases are signed separately after NovaTeX offline compilation and Windows acceptance. Keep older versions available for reproducible typesetting.

To reproduce a candidate locally with PowerShell 7:

```powershell
./tools/Build-MathBundle.ps1 -CatalogV1 -TestSigning -BundleRoot ./Bundles -OutputDirectory ./candidate
python ./tools/check_candidate.py ./candidate
```

## TeX packages for TeXNova (`texmf-v1`)

`cjk`, `arphic`, `cwtex-q-base`, one cwTeX Q package per family (`cwtex-q-ming`, `-kai`, `-hei`, `-yuan`, `-fangsong`) and `noto-cjk-tc` (Noto Serif/Sans CJK TC Regular and Bold for XeLaTeX) are TeX trees that the TeXNova Bundle Manager (macOS, Windows, Linux) installs into the app's own folder. They live on the release `texmf-v1`, beside the bundles' `catalog.json` and independent of it: `texmf-index.json` (the catalog's schema, entries of kind `texmf`), signed by `texmf-index.json.sig`, lists them. Archives are `tar.xz` with one `<package>/` directory, TDS paths in ASCII, no links, and a `manifest.json` of every file's size and SHA-256. [`PACKAGES.md`](PACKAGES.md) is the public list of every package, with versions, licenses, sizes and SHA-256.

The workflow `.github/workflows/texmf-packages.yml` rebuilds them every quarter (and on demand): it fetches the TeX Live packages from tlnet and checks their SHA-512, converts cwTeX Q from the upstream TTF tag, signs the index with the repository secret `TEXNOVA_BUNDLE_SIGNING_KEY`, checks the signature against `bundle-trusted-public.pem`, uploads new archives and then the index to `texmf-v1`, and commits `PACKAGES.md`. Builds are reproducible, so an unchanged package keeps its archive and hash. Without the secret it only uploads an unsigned build artifact. To build locally on macOS or Linux:

```sh
sh tools/texmf/build-bundle-packages.sh TEXLIVE_ROOT CWTEX_Q_TTFS_0.42_DIR out
```
