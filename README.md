# TeXNova Bundles

This repository distributes BridgeAIWorks resources for TeXNova. Use the signed catalog and versioned ZIP files attached to Releases. The first release contains `zh-hant-math` and `ams-core`.

The monthly workflow verifies the package inputs and prepares candidate artifacts when content changes. Candidates use a disposable test key. Production releases are signed separately after NovaTeX offline compilation and Windows acceptance. Keep older versions available for reproducible typesetting.

To reproduce a candidate locally with PowerShell 7:

```powershell
./tools/Build-MathBundle.ps1 -CatalogV1 -TestSigning -BundleRoot ./Bundles -OutputDirectory ./candidate
python ./tools/check_candidate.py ./candidate
```
