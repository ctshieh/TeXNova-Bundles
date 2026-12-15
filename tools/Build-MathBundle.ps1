param(
    [Parameter(Mandatory)][string]$OutputDirectory,
    [string]$SigningKeyPath,
    [string]$SigningKeyName,
    [string]$BundleRoot,
    [switch]$TestSigning,
    [switch]$CatalogV1
)
$ErrorActionPreference = 'Stop'
if (@($TestSigning, [bool]$SigningKeyPath, [bool]$SigningKeyName).Where({$_}).Count -ne 1) {
    throw 'Specify one signing method: -SigningKeyPath, -SigningKeyName, or -TestSigning.'
}
if ($SigningKeyName -and (!$CatalogV1 -or !$IsWindows)) { throw 'A Windows signing key requires Windows and -CatalogV1.' }
$root = if ($BundleRoot) { (Resolve-Path -LiteralPath $BundleRoot).Path } else { Join-Path $PSScriptRoot '../apps/TeXNova.WinUI/Bundles' }
$output = New-Item -ItemType Directory -Path $OutputDirectory
function New-BundleAsset([string]$Id, [string[]]$Files) {
    $directory = Join-Path $root $Id
    $manifest = Get-Content -LiteralPath (Join-Path $directory 'manifest.json') -Raw | ConvertFrom-Json
    if ($manifest.id -cne $Id -or $manifest.version -cnotmatch '^\d+\.\d+\.\d+$') {
        throw "Invalid manifest for $Id."
    }
    $asset = "texnova-$Id-$($manifest.version).zip"
    $zipPath = Join-Path $output.FullName $asset
    $stream = [IO.File]::Open($zipPath, [IO.FileMode]::CreateNew)
    try {
        $zip = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create, $true)
        try {
            foreach ($name in $Files) {
                $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $directory $name), $name)
            }
        } finally { $zip.Dispose() }
    } finally { $stream.Dispose() }
    $entry = [ordered]@{
        id = $manifest.id
        version = $manifest.version
        asset = $asset
        bytes = (Get-Item -LiteralPath $zipPath).Length
        sha256 = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    if ($CatalogV1) {
        $entry.category = 'math'
        $entry.resourceAbi = 1
        $entry.packages = $manifest.packages
    }
    $entry
}
$catalog = New-BundleAsset 'zh-hant-math' @('manifest.json', 'main.tex', 'parts/方法.tex')
$encoding = [Text.UTF8Encoding]::new($false)
if ($CatalogV1) {
    $ams = New-BundleAsset 'ams-core' @('manifest.json', 'main.tex', 'parts/theorems.tex', 'parts/operators.tex')
    $catalog = [ordered]@{
        schemaVersion = 1
        categories = @([ordered]@{ id = 'math'; name = '數學與定理' })
        entries = @($catalog, $ams)
    }
}
$catalogBytes = $encoding.GetBytes(($catalog | ConvertTo-Json -Compress -Depth 8))
$persistedKey = $null
$key = if ($SigningKeyName) {
    $persistedKey = [Security.Cryptography.CngKey]::Open($SigningKeyName)
    [Security.Cryptography.RSACng]::new($persistedKey)
} elseif ($CatalogV1) { [Security.Cryptography.RSA]::Create(3072) } else {
    [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
}
try {
    if ($SigningKeyPath) { $key.ImportFromPem([IO.File]::ReadAllText((Resolve-Path -LiteralPath $SigningKeyPath))) }
    $sha = [Security.Cryptography.HashAlgorithmName]::SHA256
    if ($CatalogV1) {
        if ($key.KeySize -lt 3072 -or $key.KeySize -gt 8192) { throw 'Expected a 3072–8192 bit RSA signing key.' }
        $raw = $key.SignData($catalogBytes, $sha, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
        $signature = $encoding.GetBytes([Convert]::ToBase64String($raw))
    } else {
        if ($key.ExportParameters($false).Curve.Oid.Value -ne [Security.Cryptography.ECCurve+NamedCurves]::nistP256.Oid.Value) {
            throw 'Expected a P-256 signing key.'
        }
        $signature = $key.SignData($catalogBytes, $sha,
            [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    }
    [IO.File]::WriteAllBytes((Join-Path $output.FullName 'catalog.json'), $catalogBytes)
    [IO.File]::WriteAllBytes((Join-Path $output.FullName 'catalog.json.sig'), $signature)
    [IO.File]::WriteAllText((Join-Path $output.FullName 'bundle-trusted-public.pem'), $key.ExportSubjectPublicKeyInfoPem(), $encoding)
} finally { $key.Dispose(); if ($persistedKey) { $persistedKey.Dispose() } }
$catalog
