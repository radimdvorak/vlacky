[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Destination,
    [string]$Dsn = $env:SENTRY_DSN
)
$ErrorActionPreference = 'Stop'
$version = '2.5.0'
$hash = '32e11abe7adbc180a4dd849ae4345fc15514ca7d5404f6a20433021aecb22beb'
$cache = Join-Path ([IO.Path]::GetTempPath()) "vlacky-sentry-sdk\$version"
New-Item -ItemType Directory -Force -Path $cache | Out-Null
$archive = Join-Path $cache 'sdk.zip'
if (-not (Test-Path -LiteralPath $archive)) {
    $partial = Join-Path $cache ([guid]::NewGuid().ToString('N') + '.zip')
    Invoke-WebRequest -UseBasicParsing "https://github.com/getsentry/sentry-godot/releases/download/$version/sentry-godot-$version%2B96bfb46.zip" -OutFile $partial
    if ((Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash.ToLowerInvariant() -ne $hash) { throw 'Sentry SDK: nesouhlasí SHA-256.' }
    Copy-Item -LiteralPath $partial -Destination $archive
}
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $hash) { throw 'Sentry SDK: poškozená cache; nesouhlasí SHA-256.' }
$unpacked = Join-Path $cache ([guid]::NewGuid().ToString('N'))
Expand-Archive -LiteralPath $archive -DestinationPath $unpacked
$source = Join-Path $unpacked 'addons\sentry'
$target = Join-Path ([IO.Path]::GetFullPath($Destination)) 'addons\sentry'
New-Item -ItemType Directory -Force -Path "$target\bin\windows" | Out-Null
foreach ($file in @('sentry.gdextension', 'LICENSE.md')) { Copy-Item -LiteralPath (Join-Path $source $file) -Destination $target -Force }
Copy-Item -LiteralPath "$source\bin\windows\x86_64" -Destination "$target\bin\windows" -Recurse -Force
Copy-Item -LiteralPath "$source\bin\android" -Destination "$target\bin" -Recurse -Force
$licenseDirectory = Join-Path ([IO.Path]::GetFullPath($Destination)) 'diagnostics'
New-Item -ItemType Directory -Force -Path $licenseDirectory | Out-Null
Copy-Item -LiteralPath "$source\LICENSE.md" -Destination (Join-Path $licenseDirectory 'Sentry-LICENSE.txt') -Force
if ($Dsn) {
    if ($Dsn -notmatch '^https://[A-Za-z0-9]+@[A-Za-z0-9.-]+(?::[0-9]+)?/[0-9]+$') { throw 'Předejte HTTPS DSN projektu Sentry, nikoli přístupový token.' }
    $configuration = Join-Path ([IO.Path]::GetFullPath($Destination)) 'diagnostics\sentry.json'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $configuration) | Out-Null
    [IO.File]::WriteAllText($configuration, (@{dsn=$Dsn} | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
}
Write-Output "Sentry SDK $version připraveno (SHA-256 ověřen)."
