[CmdletBinding()]
param([Parameter(Mandatory)][string]$Output, [Security.SecureString]$Password, [string]$Jdk)
. "$PSScriptRoot\android-common.ps1"
if (-not $Password) { $Password = Read-Host 'Heslo přenosné zálohy podpisových klíčů' -AsSecureString }
if ($Password.Length -lt 12) { throw 'Zvolte alespoň 12 znaků.' }
if (-not $Jdk) { $Jdk = "$env:LOCALAPPDATA\Vlacky\tools\jdk-17" }
$path = [IO.Path]::GetFullPath($Output)
if (Test-Path -LiteralPath $path) { throw 'Výstup už existuje; zálohu nepřepisuji.' }
$credentials = Get-SigningConfig
$directory = Get-SigningDirectory
$work = Join-Path $directory ('backup-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$env:VLACKY_SOURCE_PASSWORD = Get-PlainPassword $credentials.Password
$env:VLACKY_BACKUP_PASSWORD = Get-PlainPassword $Password
try {
    Invoke-Checked (Join-Path $Jdk 'bin\keytool.exe') @('-importkeystore','-srckeystore',"$directory\release.keystore",'-srcstorepass:env','VLACKY_SOURCE_PASSWORD','-srckeypass:env','VLACKY_SOURCE_PASSWORD','-srcalias','vlacky','-destkeystore',"$work\release.p12",'-deststoretype','PKCS12','-deststorepass:env','VLACKY_BACKUP_PASSWORD','-destkeypass:env','VLACKY_BACKUP_PASSWORD','-noprompt')
    Invoke-Checked 'openssl' @('pkey','-in',"$directory\feed.private.pem",'-aes-256-cbc','-passout','env:VLACKY_BACKUP_PASSWORD','-out',"$work\feed.encrypted.pem")
    Copy-Item -LiteralPath "$PSScriptRoot\..\updates\release_public.pem" -Destination "$work\release_public.pem"
    Write-Utf8 "$work\README.txt" "Oba soukromé klíče jsou zašifrované zvoleným heslem. release.p12: alias vlacky, PKCS12. feed.encrypted.pem: openssl pkey -in feed.encrypted.pem -out feed.private.pem. Heslo není součástí archivu."
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path) | Out-Null
    Compress-Archive -Path "$work\*" -DestinationPath $path
} finally {
    Remove-Item Env:\VLACKY_SOURCE_PASSWORD, Env:\VLACKY_BACKUP_PASSWORD -ErrorAction SilentlyContinue
}
Write-Output "Přenosná zašifrovaná záloha: $path"
