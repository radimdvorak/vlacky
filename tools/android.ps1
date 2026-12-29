[CmdletBinding()]
param(
    [switch]$Install, [switch]$Check, [switch]$InstallTemplates,
    [switch]$Release, [switch]$InitializeSigning, [switch]$PerformanceProbe, [switch]$View3DProbe, [switch]$WalkProbe, [switch]$CrashProbe, [switch]$ShadowProbe, [switch]$UploadProbe, [switch]$GameBenchmark,
    [ValidateSet('arm64','x86_64')][string]$Architecture = 'arm64',
    [ValidateSet('gl_compatibility','mobile','forward_plus')][string]$RenderingMethod = '',
    [ValidateRange(0,4)][double]$PictureFactor = 0,
    [ValidateSet('shader','rigid','a7','a7r','a7s','a7x','a7l','joint','jointr','scale','closeup','a7wish','a7wish_live','a7res','a7res80','a7sync','a7final')][string]$WalkMode = '',
    [ValidateSet('0','8','16','32')][string]$WalkLimit = '',
    [string]$Godot = $env:GODOT_CONSOLE, [string]$Device, [string]$Jdk, [string]$Sdk,
    [string]$Version, [string]$SentryDsn = $env:SENTRY_DSN,
    # CI builds the release APK without any key; apksigner signs it afterwards.
    [switch]$Unsigned,
    # Only for tools/gradle-verification.ps1: record dependency checksums instead of enforcing them.
    [switch]$WriteGradleVerification,
    [string]$Output = (Join-Path ([IO.Path]::GetTempPath()) ('vlacky-android-' + [guid]::NewGuid().ToString('N') + '\vlacky.apk'))
)
. "$PSScriptRoot\android-common.ps1"
if ($GameBenchmark) {
    if ($PerformanceProbe -or $WalkProbe -or $View3DProbe -or $CrashProbe -or $ShadowProbe -or $UploadProbe) { throw 'GameBenchmark nelze kombinovat s jinými sondami.' }
    if ($Release) { throw 'GameBenchmark je ladicí balíček; nekombinujte s -Release.' }
}
if ($View3DProbe) { $PerformanceProbe = $true }
if ($WalkProbe) { $PerformanceProbe = $true }
if ($WalkProbe -and ($CrashProbe -or $ShadowProbe -or $UploadProbe -or $View3DProbe -or $Install)) { throw 'WalkProbe je samostatné měřicí APK; nekombinujte s ostatními sondami.' }
if ($Unsigned -and (-not $Release -or $Install -or $PerformanceProbe -or $ShadowProbe)) { throw 'Unsigned je jen pro samostatné release APK; použijte s -Release, bez Install a sond.' }
if ($ShadowProbe -and ($CrashProbe -or $PerformanceProbe -or $Install)) { throw 'ShadowProbe je samostatné APK; nekombinujte s CrashProbe, PerformanceProbe ani Install.' }
if ($UploadProbe -and ($CrashProbe -or $PerformanceProbe -or $ShadowProbe -or $Install -or $Release)) { throw 'UploadProbe je samostatné ladicí APK; nekombinujte s ostatními volbami.' }
if ($CrashProbe -and ($PerformanceProbe -or $Release -or $Install)) { throw 'CrashProbe je samostatné ladicí APK; nekombinujte s Release, Install ani PerformanceProbe.' }
if ($PerformanceProbe -and $Install) { throw 'Měření používá samostatný balíček; spusťte tools/performance_android.ps1.' }
$projectRoot = Split-Path -Parent $PSScriptRoot
$tools = Resolve-AndroidTools $Godot $Jdk $Sdk
$sourceGodot = $tools.Godot
$env:JAVA_HOME = $tools.Jdk
$env:ANDROID_HOME = $tools.Sdk
$env:ANDROID_SDK_ROOT = $tools.Sdk
Write-Output "Godot $($tools.Version), JDK 17, SDK $($tools.Sdk)"
if ($InitializeSigning) { & "$PSScriptRoot\android-signing.ps1" -Jdk $tools.Jdk; return }
if ($InstallTemplates) { & "$PSScriptRoot\android-templates.ps1" -Version $tools.Version }
foreach ($required in @('android_source.zip', 'android_debug.apk', 'android_release.apk')) {
    if (-not (Test-Path -LiteralPath (Join-Path $tools.Templates $required))) { throw 'Chybí exportní šablony. Spusťte s -InstallTemplates.' }
}
if ($Check) { Write-Output 'Předpoklady exportu jsou připravené.'; return }
# Build provenance is captured before the staged export and published next to the final APK as a
# sidecar bound to its SHA-256, so launchers can distinguish the APK build from their own checkout.
$buildSourceStart = Get-SourceProvenance -ProjectRoot $projectRoot
$buildGodotVersion = Get-GodotVersionText $sourceGodot
# Godot reads Android paths from EditorSettings, not JAVA_HOME alone. Use a
# portable editor copy so export never changes the user's editor preferences.
$portable = Join-Path ([IO.Path]::GetTempPath()) "vlacky-godot-$($tools.Version)"
$editorData = Join-Path $portable 'editor_data'
New-Item -ItemType Directory -Force -Path $editorData | Out-Null
Write-Utf8 (Join-Path $portable '_sc_') ''
$enginePaths = @($tools.Godot, ($tools.Godot -replace '_console\.exe$', '.exe')) | Select-Object -Unique
foreach ($enginePath in $enginePaths) {
    $portableExe = Join-Path $portable ([IO.Path]::GetFileName($enginePath))
    if (-not (Test-Path -LiteralPath $portableExe)) { Copy-Item -LiteralPath $enginePath -Destination $portableExe }
}
$portableTemplates = Join-Path $editorData "export_templates\$($tools.Version).stable"
New-Item -ItemType Directory -Force -Path $portableTemplates | Out-Null
foreach ($name in @('android_source.zip','android_debug.apk','android_release.apk')) {
    $copyPath = Join-Path $portableTemplates $name
    if (-not (Test-Path -LiteralPath $copyPath)) { Copy-Item -LiteralPath (Join-Path $tools.Templates $name) -Destination $copyPath }
}
$minor = ($tools.Version -split '\.')[0..1] -join '.'
$settings = '[gd_resource type="EditorSettings" format=3]' + "`n`n[resource]`n"
$settings += 'export/android/java_sdk_path = "' + $tools.Jdk.Replace('\','/') + '"' + "`n"
$settings += 'export/android/android_sdk_path = "' + $tools.Sdk.Replace('\','/') + '"' + "`n"
# Keep an attached phone and its scoped logcat capture connected after export.
$settings += 'export/android/shutdown_adb_on_exit = false' + "`n"
Write-Utf8 (Join-Path $editorData "editor_settings-$minor.tres") $settings
$tools.Godot = Join-Path $portable ([IO.Path]::GetFileName($tools.Godot))
$metadata = Get-Content -LiteralPath "$projectRoot\updates\release.json" -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not $Version) { $Version = $metadata.version }
$versionCode = Get-ReleaseCode $Version
$stage = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-export-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
# Isolated export: versions, build templates and Android settings stay outside the checkout.
$files = @(& git -C $projectRoot ls-files)
if ($LASTEXITCODE) { throw 'Nelze vypsat soubory projektu.' }
$files += @(& git -C $projectRoot ls-files --others --exclude-standard)
foreach ($relative in ($files | Select-Object -Unique)) {
    if ($relative -match '^(\.git/|tests/|tools/|work/)' -or $relative -match '\.md$') { continue }
    $source = Join-Path $projectRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { continue }
    $destination = Join-Path $stage $relative
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
    Copy-Item -LiteralPath $source -Destination $destination
}
$androidBuild = Join-Path $stage 'android\build'
New-Item -ItemType Directory -Force -Path $androidBuild | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $tools.Templates 'android_source.zip'), $androidBuild)
Write-Utf8 (Join-Path $stage 'android\.build_version') "$($tools.Version).stable"
Write-Utf8 (Join-Path $stage 'android\.gdignore') ''
$gradleProperties = Join-Path $androidBuild 'gradle.properties'
$gradleText = [IO.File]::ReadAllText($gradleProperties)
Write-Utf8 $gradleProperties ($gradleText + "`norg.gradle.daemon=false`norg.gradle.workers.max=2`norg.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8`n")
# Optional pin of the Gradle distribution the wrapper downloads (CI starts with an empty cache).
if ($env:GRADLE_DISTRIBUTION_SHA256) {
    $wrapper = Join-Path $androidBuild 'gradle\wrapper\gradle-wrapper.properties'
    Write-Utf8 $wrapper ([IO.File]::ReadAllText($wrapper) + "`ndistributionSha256Sum=$($env:GRADLE_DISTRIBUTION_SHA256)`n")
}
# The APK that gets the production signature is built only from Maven artifacts with known
# checksums (Gradle Dependency Verification). Local signed and debug builds are not affected.
$verificationSource = Join-Path $PSScriptRoot 'gradle-verification-metadata.xml'
$verificationTarget = Join-Path $androidBuild 'gradle\verification-metadata.xml'
if ($WriteGradleVerification) {
    if (-not $Unsigned) { throw 'WriteGradleVerification vyžaduje -Release -Unsigned.' }
    $gradlew = Join-Path $androidBuild 'gradlew.bat'
    $launcher = [IO.File]::ReadAllText($gradlew)
    $patched = $launcher.Replace('org.gradle.wrapper.GradleWrapperMain %*', 'org.gradle.wrapper.GradleWrapperMain %* --write-verification-metadata sha256')
    if ($patched -eq $launcher) { throw 'Neznámý tvar gradlew.bat; upravte zápis kontrolních součtů.' }
    Write-Utf8 $gradlew $patched
} elseif ($Unsigned) {
    Copy-Item -LiteralPath $verificationSource -Destination $verificationTarget
}
& "$PSScriptRoot\build-android-plugin.ps1" -Tools $tools -Destination (Join-Path $stage 'addons\android_updates\bin\updates.aar')
& "$PSScriptRoot\sentry-sdk.ps1" -Destination $stage -Dsn $SentryDsn
$presetPath = Join-Path $stage 'export_presets.cfg'
$preset = Get-Content -LiteralPath $presetPath -Raw -Encoding UTF8
$preset = $preset -replace 'version/code=\d+', "version/code=$versionCode"
$preset = $preset -replace 'version/name="[^"]*"', "version/name=`"$Version`""
if ($Unsigned) { $preset = $preset.Replace('package/signed=true', 'package/signed=false') }
if ($Architecture -eq 'x86_64') {
    $preset = $preset.Replace('architectures/arm64-v8a=true', 'architectures/arm64-v8a=false').Replace('architectures/x86_64=false', 'architectures/x86_64=true')
}
$preset += "`nkeystore/debug=`"$($env:APPDATA.Replace('\','/'))/Godot/keystores/debug.keystore`"`nkeystore/debug_user=`"androiddebugkey`"`nkeystore/debug_password=`"android`"`n"
Write-Utf8 $presetPath $preset
if ($PerformanceProbe) {
    # A separate app/data directory protects the child's real saved railway.
    Copy-Item -LiteralPath "$PSScriptRoot\performance_scene.gd" -Destination (Join-Path $stage 'performance_scene.gd')
    Copy-Item -LiteralPath "$PSScriptRoot\simulation_fixture.gd" -Destination (Join-Path $stage 'simulation_fixture.gd')
    $probeScene = "[gd_scene load_steps=2 format=3]`n`n[ext_resource type=`"Script`" path=`"res://performance_scene.gd`" id=`"1`"]`n`n[node name=`"PerformanceProbe`" type=`"Node`"]`nscript = ExtResource(`"1`")`n"
    Write-Utf8 (Join-Path $stage 'performance_probe.tscn') $probeScene
    if ($View3DProbe) {
        Copy-Item -LiteralPath (Join-Path $projectRoot 'experiments\view3d\tablet_entry.tscn') -Destination (Join-Path $stage 'performance_probe.tscn')
        $preset = $preset -replace ', experiments/\*', ''
    }
    if ($WalkProbe) {
        # Character Art VI-A walk benchmark: committed scene under experiments/,
        # so the export exclusion for experiments/ must go like View3DProbe.
        Copy-Item -LiteralPath (Join-Path $projectRoot 'experiments\view3d\walk_benchmark.tscn') -Destination (Join-Path $stage 'performance_probe.tscn')
        $preset = $preset -replace ', experiments/\*', ''
    }
    $preset = $preset.Replace('package/unique_name="cz.vlacky.hra"', 'package/unique_name="cz.vlacky.hra.benchmark"')
    $preset = $preset.Replace('package/name="Vláčky"', 'package/name="Vláčky – měření"')
    # Sentry's Android backend requires Gradle, including in 3D experiments.
    Write-Utf8 $presetPath $preset
}
if ($CrashProbe) {
    Copy-Item -LiteralPath "$PSScriptRoot\crash_probe.gd" -Destination (Join-Path $stage 'crash_probe.gd')
    Write-Utf8 (Join-Path $stage 'crash_probe.tscn') "[gd_scene load_steps=2 format=3]`n[ext_resource type=`"Script`" path=`"res://crash_probe.gd`" id=`"1`"]`n[node name=`"CrashProbe`" type=`"Node`"]`nscript = ExtResource(`"1`")`n"
    $preset = $preset.Replace('package/unique_name="cz.vlacky.hra"', 'package/unique_name="cz.vlacky.hra.crashprobe"').Replace('package/name="Vláčky"', 'package/name="Vláčky – diagnostika"').Replace('custom_features=""', 'custom_features="crash_probe"')
    Write-Utf8 $presetPath $preset
}
if ($ShadowProbe) {
    Copy-Item -LiteralPath "$PSScriptRoot\shadow_probe.gd" -Destination (Join-Path $stage 'shadow_probe.gd')
    Write-Utf8 (Join-Path $stage 'shadow_probe.tscn') "[gd_scene load_steps=2 format=3]`n[ext_resource type=`"Script`" path=`"res://shadow_probe.gd`" id=`"1`"]`n[node name=`"ShadowProbe`" type=`"Node`"]`nscript = ExtResource(`"1`")`n"
    $preset = $preset.Replace('package/unique_name="cz.vlacky.hra"', 'package/unique_name="cz.vlacky.hra.shadowprobe"').Replace('package/name="Vláčky"', 'package/name="Vláčky – stíny"').Replace('custom_features=""', 'custom_features="crash_probe,shadow_probe"')
    Write-Utf8 $presetPath $preset
}
if ($UploadProbe) {
    Copy-Item -LiteralPath "$PSScriptRoot\upload_probe.gd" -Destination (Join-Path $stage 'upload_probe.gd')
    Write-Utf8 (Join-Path $stage 'upload_probe.tscn') "[gd_scene load_steps=2 format=3]`n[ext_resource type=`"Script`" path=`"res://upload_probe.gd`" id=`"1`"]`n[node name=`"UploadProbe`" type=`"Node`"]`nscript = ExtResource(`"1`")`n"
    $preset = $preset.Replace('package/unique_name="cz.vlacky.hra"', 'package/unique_name="cz.vlacky.hra.uploadprobe"').Replace('package/name="Vláčky"', 'package/name="Vláčky – posílání"')
    Write-Utf8 $presetPath $preset
}
$stageProject = Join-Path $stage 'project.godot'
$projectText = Get-Content -LiteralPath $stageProject -Raw -Encoding UTF8
if ($GameBenchmark) {
    # Real game (main scene unchanged) in the benchmark package/data
    # directory, for production-default first-run measurements.
    $preset = $preset.Replace('package/unique_name="cz.vlacky.hra"', 'package/unique_name="cz.vlacky.hra.benchmark"')
    $preset = $preset.Replace('package/name="Vláčky"', 'package/name="Vláčky – měření"')
    # export-debug APK, so a seeded test world can be copied in with run-as.
    # The script signs it with the debug key; installing over a release-signed
    # benchmark package needs a manual re-sign (apksigner).
    $preset = $preset.Replace('package/unique_name="cz.vlacky.hra.benchmark"', "package/unique_name=`"cz.vlacky.hra.benchmark`"`npackage/debuggable=true")
    Write-Utf8 $presetPath $preset
    $projectText = $projectText.Replace('enabled=PackedStringArray("res://addons/android_updates/plugin.cfg")', 'enabled=PackedStringArray()')
}
if ($CrashProbe) { $projectText = $projectText.Replace('run/main_scene="res://main.tscn"', 'run/main_scene="res://crash_probe.tscn"') }
if ($UploadProbe) { $projectText = $projectText.Replace('run/main_scene="res://main.tscn"', 'run/main_scene="res://upload_probe.tscn"') }
if ($ShadowProbe) { $projectText = $projectText.Replace('run/main_scene="res://main.tscn"', 'run/main_scene="res://shadow_probe.tscn"') }
if ($PerformanceProbe) {
    $projectText = $projectText.Replace('run/main_scene="res://main.tscn"', 'run/main_scene="res://performance_probe.tscn"')
    $projectText = $projectText.Replace('enabled=PackedStringArray("res://addons/android_updates/plugin.cfg")', 'enabled=PackedStringArray()')
}
if ($RenderingMethod) {
    # An isolated build for one renderer only; the checkout keeps its own.
    $feature = @{'gl_compatibility'='GL Compatibility'; 'mobile'='Mobile'; 'forward_plus'='Forward Plus'}[$RenderingMethod]
    $projectText = $projectText.Replace('renderer/rendering_method="gl_compatibility"', "renderer/rendering_method=`"$RenderingMethod`"")
    $projectText = $projectText.Replace('renderer/rendering_method.mobile="gl_compatibility"', "renderer/rendering_method.mobile=`"$RenderingMethod`"")
    $projectText = $projectText.Replace('config/features=PackedStringArray("4.7", "GL Compatibility")', "config/features=PackedStringArray(`"4.7`", `"$feature`")")
    Write-Output "Renderer in this build: $RenderingMethod"
}
if ($WalkProbe -and $WalkMode) {
    # VI-A2: bake the walk variant (shader vs rigid parts) into the probe.
    $projectText += "`n[experiment]`n`nwalk_mode=`"$WalkMode`"`n"
}
if ($WalkProbe -and $WalkLimit) {
    # VI-A3 limit: bake the requested animated limit into the probe.
    $projectText += "`n[experiment]`n`nwalk_limit=$WalkLimit`n"
}
if ($PictureFactor -gt 0) {
    # One picture size for every build, so two renderers draw the same pixels.
    $projectText += "`n[experiment]`n`npicture_factor=$PictureFactor`n"
    Write-Output "Fixed picture factor: $PictureFactor"
}
Write-Utf8 $stageProject (($projectText -replace 'config/version="[^"]*"', "config/version=`"$Version`"") + $singleThreadImport)
$metadata.version = $Version
$metadata.version_code = $versionCode
Write-Utf8 (Join-Path $stage 'updates\release.json') ($metadata | ConvertTo-Json)
if (-not $Release -or $Unsigned) {
    $debugKey = Join-Path $env:APPDATA 'Godot\keystores\debug.keystore'
    if (-not (Test-Path -LiteralPath $debugKey)) {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $debugKey) | Out-Null
        Invoke-Checked (Join-Path $tools.Jdk 'bin\keytool.exe') @('-genkeypair','-keystore',$debugKey,'-alias','androiddebugkey','-keyalg','RSA','-keysize','2048','-validity','10000','-storepass','android','-keypass','android','-dname','CN=Android Debug,O=Android,C=US')
    }
}
$outPath = [IO.Path]::GetFullPath($Output)
$buildRecordPath = Get-ApkBuildRecordPath $outPath
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $outPath) | Out-Null
if (Test-Path -LiteralPath $outPath) { Remove-Item -LiteralPath $outPath }
# Never leave an old sidecar next to a rebuilt or failed APK.
if (Test-Path -LiteralPath $buildRecordPath) { Remove-Item -LiteralPath $buildRecordPath -Force -ErrorAction SilentlyContinue }
$log = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-export-' + [guid]::NewGuid().ToString('N') + '.log')
$completed = $false
try {
    if ($Release -and -not $Unsigned) {
        $credentials = Get-SigningConfig
        $env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = Join-Path (Get-SigningDirectory) 'release.keystore'
        $env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = 'vlacky'
        $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = Get-PlainPassword $credentials.Password
    }
    Invoke-Checked $tools.Godot @('--headless','--path',$stage,'--editor','--import','--quit','--log-file',$log) -Step 'Android import'
    $mode = if ($Release) { '--export-release' } else { '--export-debug' }
    Invoke-Checked $tools.Godot @('--headless','--path',$stage,'--log-file',$log,$mode,'Android',$outPath) -Step 'Android export'
    if (-not (Test-Path -LiteralPath $outPath)) { throw "Export nevytvořil APK. Log: $log" }
    if ($WriteGradleVerification) { Copy-Item -LiteralPath $verificationTarget -Destination $verificationSource -Force }
    if (-not $Unsigned) { Invoke-Checked (Join-Path $tools.BuildTools 'apksigner.bat') @('verify','--verbose',$outPath) }
    Write-Output ('APK: {0} ({1:N1} MB), verze {2}, kód {3}' -f $outPath, ((Get-Item -LiteralPath $outPath).Length / 1MB), $Version, $versionCode)
    $effectiveBuildSource = Get-SourceProvenanceAfterRun -Start $buildSourceStart -ProjectRoot $projectRoot
    $buildRecord = Write-ApkBuildRecord -Apk $outPath -Source $effectiveBuildSource -GodotVersion $buildGodotVersion
    Write-Output ('APK build record: {0} ({1})' -f $buildRecord.Status, (Split-Path -Leaf $buildRecord.Path))
    $completed = $true
    $machineConfig = Join-Path $env:LOCALAPPDATA 'Vlacky\android-tools.json'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $machineConfig) | Out-Null
    Write-Utf8 $machineConfig (@{Godot=$sourceGodot; Jdk=$tools.Jdk; Sdk=$tools.Sdk} | ConvertTo-Json)
} finally {
    Remove-Item Env:\GODOT_ANDROID_KEYSTORE_RELEASE_PATH, Env:\GODOT_ANDROID_KEYSTORE_RELEASE_USER, Env:\GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD -ErrorAction SilentlyContinue
    if ($completed) {
        $null = Remove-AndroidExportStage $stage
    }
}
if ($Install) { & "$PSScriptRoot\install-android.ps1" -Apk $outPath -Device $Device -Sdk $tools.Sdk }
