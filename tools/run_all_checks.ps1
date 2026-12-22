# VRK_Mage v7.2.0 (#1521) — Unified CI Check Runner
$ErrorActionPreference = "Stop"
$Tools = Split-Path -Parent $MyInvocation.MyCommand.Path
Write-Host "=== 1. Syntax & Tag Suite (#1323) ==="
python "$Tools\test_vrk_mage.py"
if ($LASTEXITCODE -ne 0) { exit 1 }
Write-Host "=== 2. Duplicate Function Audit (#1327) ==="
python "$Tools\audit_code.py"
Write-Host "=== 3. Deep DEFAULTS / Events / Locale / HotPath Audit (#1522-#1524,#1528) ==="
python "$Tools\audit_defaults_events.py"
if ($LASTEXITCODE -ne 0) { exit 1 }
Write-Host "=== 4. Regenerate docs/API.md (#1328) ==="
python "$Tools\generate_docs.py"
Write-Host "ALL CHECKS PASSED!" -ForegroundColor Green
