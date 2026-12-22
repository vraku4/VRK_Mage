<#
.SYNOPSIS
    VRK_Mage Auto-Updater & Installer for World of Warcraft: Forever
.DESCRIPTION
    Auto-detects where WoW Forever is installed (or asks you to enter the path),
    then installs or updates VRK_Mage from GitHub without touching SavedVariables.
#>

$ErrorActionPreference = "Stop"
$RepoUrl = "https://github.com/vraku4/VRK_Mage.git"
$ZipUrl  = "https://github.com/vraku4/VRK_Mage/archive/refs/heads/main.zip"
$AddonName = "VRK_Mage"

Write-Host ""
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "   VRK_Mage Auto-Updater / Installer (WoW Forever)   " -ForegroundColor Cyan
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host ""

function Find-WoWForeverPath {
    $candidates = @(
        "C:\Program Files (x86)\World of Warcraft\_forever_",
        "C:\Program Files\World of Warcraft\_forever_",
        "D:\World of Warcraft\_forever_",
        "D:\Games\World of Warcraft\_forever_",
        "E:\World of Warcraft\_forever_",
        "E:\Games\World of Warcraft\_forever_"
    )

    # Check Windows Registry for Blizzard WoW install path
    $regPaths = @(
        "HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft",
        "HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft",
        "HKCU:\SOFTWARE\Blizzard Entertainment\World of Warcraft"
    )
    foreach ($rp in $regPaths) {
        if (Test-Path $rp) {
            try {
                $installPath = (Get-ItemProperty -Path $rp -Name "InstallPath" -ErrorAction SilentlyContinue).InstallPath
                if ($installPath) {
                    $trimmed = $installPath.TrimEnd('\')
                    if ($trimmed -match '_forever_$') {
                        $candidates = @($trimmed) + $candidates
                    } else {
                        $parent = Split-Path $trimmed -Parent
                        if ($parent) {
                            $candidates = @((Join-Path $parent "_forever_")) + $candidates
                        }
                        $candidates = @((Join-Path $trimmed "_forever_")) + $candidates
                    }
                }
            } catch {}
        }
    }

    foreach ($c in ($candidates | Select-Object -Unique)) {
        if ($c -and (Test-Path $c)) {
            return $c
        }
    }
    return $null
}

$wowPath = Find-WoWForeverPath
if ($wowPath) {
    Write-Host "[OK] Detected WoW Forever at: " -ForegroundColor Green -NoNewline
    Write-Host $wowPath -ForegroundColor Yellow
    $choice = Read-Host "Press ENTER to use this path, or paste a different WoW Forever folder"
    if (-not [string]::IsNullOrWhiteSpace($choice)) {
        $wowPath = $choice.Trim().Trim('"')
    }
} else {
    Write-Host "[!] Could not auto-detect WoW Forever." -ForegroundColor Yellow
    $wowPath = (Read-Host "Please paste your WoW Forever folder path (e.g. C:\Program Files (x86)\World of Warcraft\_forever_)").Trim().Trim('"')
}

if (-not (Test-Path $wowPath)) {
    Write-Host "[ERROR] Folder not found: $wowPath" -ForegroundColor Red
    Pause
    exit 1
}

$addonsDir = Join-Path $wowPath "Interface\AddOns"
if (-not (Test-Path $addonsDir)) {
    New-Item -ItemType Directory -Path $addonsDir -Force | Out-Null
    Write-Host "[OK] Created AddOns directory: $addonsDir" -ForegroundColor Green
}

$targetDir = Join-Path $addonsDir $AddonName
$hasGit = $null -ne (Get-Command git -ErrorAction SilentlyContinue)

if ((Test-Path (Join-Path $targetDir ".git")) -and $hasGit) {
    Write-Host ""
    Write-Host "Existing git install found. Updating via git pull..." -ForegroundColor Cyan
    Push-Location $targetDir
    try {
        git pull --ff-only origin main
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[WARN] Fast-forward pull failed. Try checking local changes or re-running." -ForegroundColor Yellow
        } else {
            Write-Host "[OK] VRK_Mage updated successfully via Git!" -ForegroundColor Green
        }
    } finally {
        Pop-Location
    }
} elseif ($hasGit -and -not (Test-Path $targetDir)) {
    Write-Host ""
    Write-Host "Installing VRK_Mage via git clone..." -ForegroundColor Cyan
    git clone $RepoUrl $targetDir
    if ($LASTEXITCODE -eq 0) {
        Write-Host "[OK] VRK_Mage installed successfully via Git!" -ForegroundColor Green
    } else {
        Write-Host "[ERROR] git clone failed." -ForegroundColor Red
        Pause
        exit 1
    }
} else {
    Write-Host ""
    Write-Host "Downloading latest VRK_Mage ZIP from GitHub..." -ForegroundColor Cyan
    $tmpZip = Join-Path $env:TEMP "VRK_Mage_update.zip"
    $tmpExtract = Join-Path $env:TEMP "VRK_Mage_extract"
    if (Test-Path $tmpZip) { Remove-Item $tmpZip -Force }
    if (Test-Path $tmpExtract) { Remove-Item $tmpExtract -Recurse -Force }

    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $ZipUrl -OutFile $tmpZip -UseBasicParsing
    Expand-Archive -Path $tmpZip -DestinationPath $tmpExtract -Force

    $extractedFolder = Get-ChildItem -Path $tmpExtract -Directory | Select-Object -First 1
    if (-not $extractedFolder) {
        Write-Host "[ERROR] ZIP extraction failed (no folder found)." -ForegroundColor Red
        Pause
        exit 1
    }

    if (-not (Test-Path $targetDir)) {
        New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
    }
    Copy-Item -Path (Join-Path $extractedFolder.FullName "*") -Destination $targetDir -Recurse -Force

    Remove-Item $tmpZip -Force -ErrorAction SilentlyContinue
    Remove-Item $tmpExtract -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "[OK] VRK_Mage installed / updated successfully at: $targetDir" -ForegroundColor Green
}

Write-Host ""
Write-Host "Done! SavedVariables were NOT modified." -ForegroundColor Green
Write-Host "If WoW Forever is running, type /reload in chat!" -ForegroundColor Yellow
Write-Host ""
Read-Host "Press ENTER to exit"
