# VRK_Mage v7.1.0 (#1330) — Versioned Addon Backup Script
param(
    [string]$OutDir = "c:\Users\iorda\.gemini\antigravity\scratch\WoW\backups"
)
$Src = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\VRK_Mage"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$Zip = Join-Path $OutDir "VRK_Mage_snapshot_$Stamp.zip"
Compress-Archive -Path "$Src\*" -DestinationPath $Zip -Force
Write-Host "Snapshot saved: $Zip ($((Get-Item $Zip).Length) bytes)"
