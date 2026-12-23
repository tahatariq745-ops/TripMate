param([string]$ProjectRoot = (Get-Location).Path)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
if (-not (Test-Path -LiteralPath (Join-Path $root 'pubspec.yaml'))) { throw 'Run this script from your TripMate project root.' }
$rows = foreach ($name in @('hunza','attabad','skardu','murree','islamabad','gilgit','fairy_meadows','deosai','baltit','hiking','mountain_sunset')) {
    $file = Join-Path $root "assets\images\$name.jpg"
    if (-not (Test-Path -LiteralPath $file)) { [pscustomobject]@{Photo=$name; Pixels='Missing'; KB=0; Result='Missing'}; continue }
    $img = $null
    try {
        $img = [System.Drawing.Image]::FromFile($file)
        $short = [Math]::Min($img.Width,$img.Height)
        $long = [Math]::Max($img.Width,$img.Height)
        $result = if ($short -ge 1000 -and $long -ge 1500) { 'Good for HD phone frames' } elseif ($short -ge 650) { 'Usable; HD recommended' } else { 'Small source; likely blurry' }
        [pscustomobject]@{Photo=$name; Pixels="$($img.Width) x $($img.Height)"; KB=[Math]::Round((Get-Item -LiteralPath $file).Length/1KB); Result=$result}
    } catch { [pscustomobject]@{Photo=$name; Pixels='Unreadable'; KB=0; Result=$_.Exception.Message} }
    finally { if($img){$img.Dispose()} }
}
$rows | Format-Table -AutoSize
Write-Host 'Pixel dimensions alone cannot prove sharpness. A compressed thumbnail can remain blurry even after upscaling.'
