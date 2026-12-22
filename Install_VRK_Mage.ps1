<#
.SYNOPSIS
    VRK_Mage Auto-Updater & Installer for World of Warcraft: Forever
.DESCRIPTION
    Auto-detects where WoW Forever is installed (or asks you to enter the path),
    then installs or updates VRK_Mage from GitHub without touching SavedVariables.
    Supports both public ZIP downloads and authenticated Git clones/pulls (private repo).
#>

param(
    [switch]$NonInteractive
)

$ErrorActionPreference = "Stop"
$RepoUrl   = "https://github.com/vraku4/VRK_Mage.git"
$ZipUrl    = "https://github.com/vraku4/VRK_Mage/archive/refs/heads/main.zip"
$AddonName = "VRK_Mage"

function Wait-Exit([int]$Code = 0) {
    if (-not $NonInteractive) {
        Write-Host ""
        Read-Host "Press ENTER to exit" | Out-Null
    }
    exit $Code
}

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
                        if ($parent) { $candidates = @((Join-Path $parent "_forever_")) + $candidates }
                        $candidates = @((Join-Path $trimmed "_forever_")) + $candidates
                    }
                }
            } catch {}
        }
    }

    foreach ($c in ($candidates | Select-Object -Unique)) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return $null
}

$wowPath = Find-WoWForeverPath
if ($wowPath) {
    Write-Host "[OK] Detected WoW Forever at: " -ForegroundColor Green -NoNewline
    Write-Host $wowPath -ForegroundColor Yellow
    if (-not $NonInteractive) {
        $choice = Read-Host "Press ENTER to use this path, or paste a different WoW Forever folder"
        if (-not [string]::IsNullOrWhiteSpace($choice)) {
            $wowPath = $choice.Trim().Trim('"')
        }
    }
} else {
    Write-Host "[!] Could not auto-detect WoW Forever." -ForegroundColor Yellow
    if ($NonInteractive) {
        Write-Host "[ERROR] Non-interactive mode failed: WoW Forever path not found." -ForegroundColor Red
        Wait-Exit 1
    }
    $wowPath = (Read-Host "Please paste your WoW Forever folder path (e.g. C:\Program Files (x86)\World of Warcraft\_forever_)").Trim().Trim('"')
}

if (-not (Test-Path $wowPath)) {
    Write-Host "[ERROR] Folder not found: $wowPath" -ForegroundColor Red
    Wait-Exit 1
}

$addonsDir = Join-Path $wowPath "Interface\AddOns"
if (-not (Test-Path $addonsDir)) {
    New-Item -ItemType Directory -Path $addonsDir -Force | Out-Null
    Write-Host "[OK] Created AddOns directory: $addonsDir" -ForegroundColor Green
}

# Auto-backup SavedVariables (VRK_Mage.lua) before updating!
$wtfRoot = Join-Path $wowPath "WTF\Account"
if (Test-Path $wtfRoot) {
    $svFiles = Get-ChildItem -Path $wtfRoot -Filter "VRK_Mage.lua" -Recurse -ErrorAction SilentlyContinue
    if ($svFiles) {
        $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $backupDir = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "VRK_Mage_Backups\$stamp"
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
        foreach ($sv in $svFiles) {
            $safeName = ($sv.FullName -replace '[:\\\/]', '_')
            Copy-Item -Path $sv.FullName -Destination (Join-Path $backupDir $safeName) -Force
        }
        Write-Host "[OK] Backed up $($svFiles.Count) SavedVariables file(s) -> $backupDir" -ForegroundColor Green
    }
}

$targetDir = Join-Path $addonsDir $AddonName
$hasGit = $null -ne (Get-Command git -ErrorAction SilentlyContinue)
$updated = $false

# Method 1: Existing Git repo -> git pull
if ((Test-Path (Join-Path $targetDir ".git")) -and $hasGit) {
    Write-Host ""
    Write-Host "[1/2] Existing Git install found. Updating via git pull..." -ForegroundColor Cyan
    Push-Location $targetDir
    try {
        git pull --ff-only origin main
        if ($LASTEXITCODE -eq 0) {
            Write-Host "[OK] VRK_Mage updated successfully via Git!" -ForegroundColor Green
            $updated = $true
        } else {
            Write-Host "[WARN] Fast-forward pull failed (you may have local uncommitted changes)." -ForegroundColor Yellow
        }
    } finally {
        Pop-Location
    }
}

# Method 2: Git clone (handles both public AND private repos if signed in!)
if (-not $updated -and $hasGit) {
    Write-Host ""
    if (-not (Test-Path $targetDir)) {
        Write-Host "[1/2] Installing VRK_Mage via git clone..." -ForegroundColor Cyan
        git clone $RepoUrl $targetDir
        if ($LASTEXITCODE -eq 0) {
            Write-Host "[OK] VRK_Mage installed successfully via Git!" -ForegroundColor Green
            $updated = $true
        }
    } else {
        Write-Host "[1/2] Downloading latest VRK_Mage via Git temp clone..." -ForegroundColor Cyan
        $tmpClone = Join-Path $env:TEMP "VRK_Mage_git_tmp"
        if (Test-Path $tmpClone) { Remove-Item $tmpClone -Recurse -Force }
        git clone --depth 1 $RepoUrl $tmpClone
        if ($LASTEXITCODE -eq 0) {
            Copy-Item -Path (Join-Path $tmpClone "*") -Destination $targetDir -Recurse -Force -Exclude ".git"
            Remove-Item $tmpClone -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "[OK] VRK_Mage updated via Git!" -ForegroundColor Green
            $updated = $true
        }
    }
}

# Method 3: Public ZIP fallback (works without Git when repo is Public)
if (-not $updated) {
    Write-Host ""
    Write-Host "[2/2] Downloading latest VRK_Mage ZIP from GitHub..." -ForegroundColor Cyan
    $tmpZip = Join-Path $env:TEMP "VRK_Mage_update.zip"
    $tmpExtract = Join-Path $env:TEMP "VRK_Mage_extract"
    if (Test-Path $tmpZip) { Remove-Item $tmpZip -Force }
    if (Test-Path $tmpExtract) { Remove-Item $tmpExtract -Recurse -Force }

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $ZipUrl -OutFile $tmpZip -UseBasicParsing -TimeoutSec 30
        Expand-Archive -Path $tmpZip -DestinationPath $tmpExtract -Force

        $extractedFolder = Get-ChildItem -Path $tmpExtract -Directory | Select-Object -First 1
        if (-not $extractedFolder) { throw "ZIP extraction found no folder." }

        if (-not (Test-Path $targetDir)) {
            New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
        }
        Copy-Item -Path (Join-Path $extractedFolder.FullName "*") -Destination $targetDir -Recurse -Force
        Remove-Item $tmpZip -Force -ErrorAction SilentlyContinue
        Remove-Item $tmpExtract -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "[OK] VRK_Mage installed / updated via ZIP!" -ForegroundColor Green
        $updated = $true
    } catch {
        Write-Host "[ERROR] ZIP download failed: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "        If the repo is PRIVATE on GitHub, either:" -ForegroundColor Yellow
        Write-Host "          1. Set https://github.com/vraku4/VRK_Mage to Public, OR" -ForegroundColor Yellow
        Write-Host "          2. Install Git for Windows and sign in to GitHub." -ForegroundColor Yellow
        Wait-Exit 1
    }
}

# Final verification
$tocPath = Join-Path $targetDir "VRK_Mage.toc"
if (Test-Path $tocPath) {
    Write-Host ""
    Write-Host "[VERIFIED] $tocPath is present!" -ForegroundColor Green
    Write-Host "Done! SavedVariables were NOT modified." -ForegroundColor Green
    Write-Host "If WoW Forever is running, type /reload in chat!" -ForegroundColor Yellow
    Wait-Exit 0
} else {
    Write-Host "[ERROR] Install finished but VRK_Mage.toc was not found at $tocPath" -ForegroundColor Red
    Wait-Exit 1
}
