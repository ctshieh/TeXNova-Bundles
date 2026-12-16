# TeXNova Bundles

This repository distributes BridgeAIWorks resources for TeXNova. Use the signed catalog and versioned ZIP files attached to Releases. The first release contains `zh-hant-math` and `ams-core`.

The monthly workflow verifies the package inputs and prepares candidate artifacts when content changes. Candidates use a disposable test key. Production releases are signed separately after NovaTeX offline compilation and Windows acceptance. Keep older versions available for reproducible typesetting.

To reproduce a candidate locally with PowerShell 7:

```powershell
./tools/Build-MathBundle.ps1 -CatalogV1 -TestSigning -BundleRoot ./Bundles -OutputDirectory ./candidate
python ./tools/check_candidate.py ./candidate
```

## TeX packages for TeXNova (`texmf-YYYY.MM.DD`)

`cjk` (with `ulem`), `arphic`, `cwtex-q-base`, one cwTeX Q package per family (`cwtex-q-ming`, `-kai`, `-hei`, `-yuan`, `-fangsong`), `noto-cjk-tc` (Noto Serif/Sans CJK TC Regular and Bold for XeLaTeX) and the unmodified TeX Live packages `accents`, `bbold` (+`bbold-type1`), `esint` (+`esint-type1`), `stmaryrd`, `titlesec` and `wrapfig` are TeX trees that the TeXNova Bundle Manager (macOS, Windows, Linux) installs into the app's own folder. Archives are `tar.xz` with one `<package>/` directory, TDS paths in ASCII, no links, and a `manifest.json` of every file's size and SHA-256. [`PACKAGES.md`](PACKAGES.md) is the public list of every package, with versions, licenses, sizes and SHA-256.

Where they are:

- **Archives**: in a versioned, immutable release per build, `texmf-YYYY.MM.DD`. A release is never changed after it is published; a new build makes a new release.
- **Index**: `texmf/texmf-index.json` on `main` (the catalog's schema, entries of kind `texmf`), signed by `texmf/texmf-index.json.sig` (RSA PKCS#1 v1.5 SHA-256, base64; public key `bundle-trusted-public.pem`). TeXNova reads it from `https://raw.githubusercontent.com/ctshieh/TeXNova-Bundles/main/texmf/`. Each entry's `url` names its archive in the release; TeXNova downloads only from `https://github.com/ctshieh/TeXNova-Bundles/releases/download/` and checks the archive's size and SHA-256, then every file against the manifest. A local folder holding the archives beside the index works as a mirror.
- **Anti-rollback**: the index has a `serial` (YYYYMMDDNN, it only grows). TeXNova refuses a signed index whose serial is lower than the newest it has verified.

The workflow `.github/workflows/texmf-packages.yml` rebuilds them every quarter (and on demand). It fetches the TeX Live packages from tlnet and checks their SHA-512, converts cwTeX Q from the upstream TTF tag, and downloads Noto CJK at pinned tags and SHA-256. Builds are reproducible, so nothing changed means no release. Otherwise it runs two jobs:

1. `build` (no secrets): creates the **draft** release `texmf-YYYY.MM.DD`, uploads every archive, `SHA256SUMS` and `PACKAGES.md`, and keeps the unsigned index as a workflow artifact.
2. `publish` (environment `bundle-signing`, waits for approval): signs the index with the environment secret `TEXNOVA_BUNDLE_SIGNING_KEY`, verifies the signature against `bundle-trusted-public.pem`, checks that every archive in the draft has the index's SHA-256, adds the index and signature to the draft, publishes the release, and only then commits `texmf/texmf-index.json`, its `.sig` and `PACKAGES.md` to `main`. Rejecting the approval leaves the draft unpublished and `main` unchanged; the next run replaces the draft.

### Setting up signing (once, by the repository owner)

1. Settings → Environments → **New environment** `bundle-signing`.
2. **Required reviewers**: add `ctshieh`. Turn on *Prevent self-review* only if someone else should approve.
3. **Deployment branches and tags**: *Selected branches and tags* → add `main`.
4. **Environment secrets** → **Add secret** `TEXNOVA_BUNDLE_SIGNING_KEY`: the whole private key PEM, unencrypted (`-----BEGIN PRIVATE KEY-----` … `-----END PRIVATE KEY-----`), the key whose public half is `bundle-trusted-public.pem`. Do not add it as a repository secret.
5. Settings → General → Releases: keep **immutable releases** on.

Each run then stops at `publish` until the reviewer opens the run and chooses *Review deployments* → *Approve and deploy*. To sign by hand instead, run `openssl dgst -sha256 -sign KEY.pem texmf/texmf-index.json | base64 > texmf/texmf-index.json.sig` and check it with `openssl dgst -sha256 -verify bundle-trusted-public.pem`.

To build locally on macOS or Linux:

```sh
sh tools/texmf/build-bundle-packages.sh TEXLIVE_ROOT CWTEX_Q_TTFS_0.42_DIR out
```
