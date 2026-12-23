# Run once with internet from the V7 project folder. No runtime font downloads.
# The source archive intentionally contains no font binary files.
param([string]$FromProject = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$pub = Join-Path $root 'pubspec.yaml'
$config = Join-Path $root 'lib\theme\font_config.dart'
if (!(Test-Path -LiteralPath $pub) -or !(Test-Path -LiteralPath $config)) { throw 'This is not the TripMate V7 project.' }
$stage = Join-Path ([System.IO.Path]::GetTempPath()) ('TripMate-fonts-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$base = 'https://raw.githubusercontent.com/google/fonts/main/ofl'
$files = @(
 @{Name='PlusJakartaSans.ttf'; Url="$base/plusjakartasans/PlusJakartaSans%5Bwght%5D.ttf"; Font=$true},
 @{Name='DMSerifDisplay.ttf'; Url="$base/dmserifdisplay/DMSerifDisplay-Regular.ttf"; Font=$true},
 @{Name='PlusJakartaSans-OFL.txt'; Url="$base/plusjakartasans/OFL.txt"; Font=$false},
 @{Name='DMSerifDisplay-OFL.txt'; Url="$base/dmserifdisplay/OFL.txt"; Font=$false}
)
try {
  foreach ($f in $files) {
    Write-Host "Preparing $($f.Name)..."
    $out = Join-Path $stage $f.Name
    $existing = if ($FromProject) { Join-Path (Join-Path $FromProject 'assets\fonts') $f.Name } else { '' }
    if ($existing -and (Test-Path -LiteralPath $existing -PathType Leaf)) {
      Copy-Item -LiteralPath $existing -Destination $out -Force
    } elseif ($FromProject) {
      throw "Missing file in previous project: $($f.Name). Run again without -FromProject to download."
    } else {
      Invoke-WebRequest -UseBasicParsing -Uri $f.Url -OutFile $out -TimeoutSec 60
    }
    if ($f.Font) {
      $bytes = [IO.File]::ReadAllBytes($out)
      if ($bytes.Length -lt 10000 -or ($bytes[0] -ne 0 -or $bytes[1] -ne 1 -or $bytes[2] -ne 0 -or $bytes[3] -ne 0)) { throw "Invalid TTF file: $($f.Name)" }
    } elseif ((Get-Content -Raw -LiteralPath $out) -notmatch 'SIL OPEN FONT LICENSE') { throw "License check failed: $($f.Name)" }
  }
  $yaml = [IO.File]::ReadAllText($pub)
  if ($yaml -notmatch '(?m)^  fonts:\s*$') {
    $yaml = $yaml.TrimEnd() + "`n  fonts:`n    - family: TripMateSans`n      fonts:`n        - asset: assets/fonts/PlusJakartaSans.ttf`n    - family: TripMateEditorial`n      fonts:`n        - asset: assets/fonts/DMSerifDisplay.ttf`n"
  } elseif ($yaml -notmatch 'family: TripMateSans' -or $yaml -notmatch 'family: TripMateEditorial') { throw 'Unexpected fonts section. Please merge font entries manually.' }
  $target = Join-Path $root 'assets\fonts'
  New-Item -ItemType Directory -Force -Path $target | Out-Null
  foreach ($f in $files) { Copy-Item -LiteralPath (Join-Path $stage $f.Name) -Destination (Join-Path $target $f.Name) -Force }
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  [IO.File]::WriteAllText($pub,$yaml,$utf8)
  [IO.File]::WriteAllText($config,([IO.File]::ReadAllText($config).Replace('customFontsInstalled = false','customFontsInstalled = true')),$utf8)
  Write-Host 'Custom fonts installed. Run flutter pub get --offline and restart the app.' -ForegroundColor Green
} catch {
  Write-Warning "Font download or setup failed: $($_.Exception.Message). The base project uses system font fallbacks."
  exit 1
} finally { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
