<#
Vytvoří dvojici RSA klíčů pro šifrování odesílaných světů. Soukromý klíč zůstane jen
ve složce tohoto účtu Windows (%LOCALAPPDATA%\Vlacky\world-key, přístup má jen tento
uživatel a SYSTEM) a neposílá se nikam. Veřejný klíč se uloží do repozitáře
(diagnostics\worlds-public.pem) a jde do hry; samotný nestačí k přečtení světů.
Soukromý klíč si zálohuj (např. do Bitwardenu jako zabezpečenou poznámku nebo
přílohu): kdo ho nemá, odeslané světy nepřečte. Klíče se nikdy nepřepisují.
#>
[CmdletBinding()]
param([string]$Directory = (Join-Path $env:LOCALAPPDATA 'Vlacky\world-key'))
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$publicPath = Join-Path $projectRoot 'diagnostics\worlds-public.pem'
if (Test-Path -LiteralPath $Directory) { throw "Složka s klíčem už existuje; klíče se nikdy nepřepisují: $Directory" }
if (Test-Path -LiteralPath $publicPath) { throw "Veřejný klíč už existuje: $publicPath" }
$openssl = (Get-Command openssl -ErrorAction Stop).Source
New-Item -ItemType Directory -Path $Directory | Out-Null
$identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
& icacls.exe $Directory /inheritance:r /grant:r "${identity}:(OI)(CI)F" 'SYSTEM:(OI)(CI)F' | Out-Null
if ($LASTEXITCODE) { throw 'Nelze omezit přístup ke složce s klíčem.' }
$private = Join-Path $Directory 'worlds-private.pem'
& $openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:4096 -out $private
if ($LASTEXITCODE) { throw 'Vytvoření soukromého klíče selhalo.' }
& $openssl pkey -in $private -pubout -out $publicPath
if ($LASTEXITCODE) { throw 'Vytvoření veřejného klíče selhalo.' }
Write-Output "Soukromý klíč: $private (zálohuj do Bitwardenu, nikam ho neposílej)."
Write-Output "Veřejný klíč: $publicPath (patří do repozitáře a do hry)."
