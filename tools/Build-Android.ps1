param(
    [string]$ProjectPath = (Split-Path -Parent $PSScriptRoot),
    [switch]$Release,
    [switch]$NoPub,
    [switch]$SkipChecks
)

$ErrorActionPreference = 'Stop'
$ProjectPath = (Resolve-Path -LiteralPath $ProjectPath).Path
if (-not (Test-Path -LiteralPath (Join-Path $ProjectPath 'pubspec.yaml'))) {
    throw 'ProjectPath must point to the complete TripMate Flutter project.'
}
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter is not on PATH. Open a terminal where flutter doctor works.'
}
if ($Release -and -not (Test-Path -LiteralPath (Join-Path $ProjectPath 'android/key.properties'))) {
    throw 'A release needs your own signing key. Read docs/ANDROID_NOTIFICATIONS.md and copy android/key.properties.example to android/key.properties. Run without -Release for the debug lab APK.'
}

function Run-Flutter([string[]]$FlutterArguments) {
    & flutter @FlutterArguments
    if ($LASTEXITCODE -ne 0) { throw ('Flutter failed: ' + ($FlutterArguments -join ' ')) }
}

Push-Location -LiteralPath $ProjectPath
try {
    if (-not $NoPub) { Run-Flutter -FlutterArguments @('pub', 'get') }
    if (-not $SkipChecks) {
        Run-Flutter -FlutterArguments @('analyze', '--no-pub')
        Run-Flutter -FlutterArguments @('test', '--no-pub')
    }
    $Mode = if ($Release) { 'release' } else { 'debug' }
    Run-Flutter -FlutterArguments @('build', 'apk', "--$Mode", '--no-pub')
    $ApkPath = Join-Path $ProjectPath "build/app/outputs/flutter-apk/app-$Mode.apk"
    if (-not (Test-Path -LiteralPath $ApkPath)) { throw 'Build finished but the expected APK was not found.' }
    Write-Host ''
    Write-Host "APK ready: $ApkPath"
    if (-not $Release) {
        Write-Host 'This is a debug APK for lab/device testing, signed with your local Android debug key. It is not a Play Store release.'
    }
    Write-Host 'Supabase Authentication redirect allowlist must include: com.tripmate.app://login-callback/**'
    Write-Host 'Test reminders, permissions and background delivery on a physical Android phone before a public release.'
} finally {
    Pop-Location
}
