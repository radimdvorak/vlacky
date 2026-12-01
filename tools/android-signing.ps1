[CmdletBinding()]
param([Parameter(Mandatory)][string]$Jdk)
. "$PSScriptRoot\android-common.ps1"
$directory = Get-SigningDirectory
$publicPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'updates\release_public.pem'
if (Test-Path -LiteralPath $directory) { throw "Podpisová složka už existuje; klíče se nikdy nepřepisují: $directory" }
$openssl = (Get-Command openssl -ErrorAction Stop).Source
New-Item -ItemType Directory -Path $directory | Out-Null
# Restrict private keys and DPAPI-protected credentials to this Windows user and SYSTEM.
$identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
Invoke-Checked 'icacls.exe' @($directory,'/inheritance:r','/grant:r',"${identity}:(OI)(CI)F",'SYSTEM:(OI)(CI)F')
$bytes = New-Object byte[] 32
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
$rng.GetBytes($bytes)
$rng.Dispose()
$password = [BitConverter]::ToString($bytes).Replace('-','')
$env:VLACKY_KEY_PASSWORD = $password
try {
    Invoke-Checked (Join-Path $Jdk 'bin\keytool.exe') @('-genkeypair','-keystore',(Join-Path $directory 'release.keystore'),'-alias','vlacky','-keyalg','RSA','-keysize','3072','-validity','10000','-storepass:env','VLACKY_KEY_PASSWORD','-keypass:env','VLACKY_KEY_PASSWORD','-dname','CN=Vlacky,O=Vlacky,C=CZ')
    [pscustomobject]@{Password=(ConvertTo-SecureString $password -AsPlainText -Force)} | Export-Clixml -LiteralPath (Join-Path $directory 'credentials.xml')
    Invoke-Checked $openssl @('genpkey','-algorithm','RSA','-pkeyopt','rsa_keygen_bits:3072','-out',(Join-Path $directory 'feed.private.pem'))
    Invoke-Checked $openssl @('pkey','-in',(Join-Path $directory 'feed.private.pem'),'-pubout','-out',$publicPath)
} finally { Remove-Item Env:\VLACKY_KEY_PASSWORD -ErrorAction SilentlyContinue; $password = $null }
Write-Output "Vydávací klíče: $directory. Veřejný klíč: $publicPath. Zálohujte podpisovou složku; credentials.xml je vázán na tento účet Windows."
