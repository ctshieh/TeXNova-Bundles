# TeXNova Bundles

This repository distributes BridgeAIWorks resources for TeXNova. Use the signed catalog and versioned ZIP files attached to Releases. The first release contains `zh-hant-math` and `ams-core`.

The monthly workflow verifies the package inputs and prepares candidate artifacts when content changes. Candidates use a disposable test key. Production releases are signed separately after NovaTeX offline compilation and Windows acceptance. Keep older versions available for reproducible typesetting.

To reproduce a candidate locally with PowerShell 7:

```powershell
./tools/Build-MathBundle.ps1 -CatalogV1 -TestSigning -BundleRoot ./Bundles -OutputDirectory ./candidate
python ./tools/check_candidate.py ./candidate
```

## TeX packages for TeXNova on macOS (`kind: "texmf"`)

`cjk`, `arphic` and `cwtex-q-fonts` are TeX trees that the TeXNova Bundle Manager installs into the app's own folder. [`PACKAGES.md`](PACKAGES.md) is the public list of every package the latest release carries, with versions, licenses and SHA-256.

The workflow `.github/workflows/texmf-packages.yml` rebuilds them every quarter (and on demand): it fetches the TeX Live packages from tlnet and checks their SHA-512, converts cwTeX Q from the upstream TTF tag, merges the result into the published `catalog.json`, signs the catalog with the repository secret `TEXNOVA_BUNDLE_SIGNING_KEY`, checks the signature against `bundle-trusted-public.pem`, and publishes a `texmf-YYYYMMDD` release that carries every catalog asset, `SHA256SUMS` and `PACKAGES.md`. Without the secret it only uploads an unsigned build artifact. To build locally on macOS or Linux:

```sh
sh tools/texmf/build-bundle-packages.sh /usr/local/texlive/2026 CWTEX_TTF_DIR out
```
