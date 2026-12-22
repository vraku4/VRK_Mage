# VRK_Mage v7.2.0 (#1530) — Release Packager with SHA-256 Checksum
param(
    [string]$Version = "7.2.0",
    [string]$OutDir = "c:\Users\iorda\.gemini\antigravity\scratch\WoW\releases"
)
$ErrorActionPreference = "Stop"
$Src = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\VRK_Mage"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$Zip = Join-Path $OutDir "VRK_Mage_v$Version.zip"
if (Test-Path $Zip) { Remove-Item $Zip -Force }
Compress-Archive -Path "$Src\*" -DestinationPath $Zip -Force
$Hash = (Get-FileHash -Path $Zip -Algorithm SHA256).Hash
$Notes = Join-Path $OutDir "VRK_Mage_v$Version.sha256.txt"
"$Hash  VRK_Mage_v$Version.zip" | Out-File -FilePath $Notes -Encoding utf8
Write-Host "Packaged: $Zip ($((Get-Item $Zip).Length) bytes)"
Write-Host "SHA-256 : $Hash"
