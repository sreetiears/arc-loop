# ARC LOOP (Stage 4 / v1.0) Windows Release Verification & Packaging Script
# Compatible with Windows PowerShell 5.1+

$ErrorActionPreference = "Continue"

$ProjectDir = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent $ProjectDir
$GodotExe = Join-Path $RepoRoot "tools\godot\Godot_v4.7.2-stable_win64_console.exe"
$TemplateDir = Join-Path $RepoRoot "tools\godot\editor_data\export_templates\4.7.2.stable"
$TemplateExe = Join-Path $TemplateDir "windows_release_x86_64.exe"
$BuildDir = Join-Path $ProjectDir "build"

if (-not (Test-Path $GodotExe)) {
    Write-Error "Godot console executable not found at: $GodotExe"
    exit 1
}

if (-not (Test-Path $BuildDir)) {
    New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null
}

function Invoke-GodotStep {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string[]]$GodotArgs
    )
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor DarkCyan
    Write-Host "[package_release] $Label" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor DarkCyan
    & $GodotExe @GodotArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] Step '$Label' failed with exit code $LASTEXITCODE" -ForegroundColor Red
        exit $LASTEXITCODE
    }
}

Push-Location $ProjectDir
try {
    Invoke-GodotStep -Label "1/11 Headless resource import (--import --quit)" -GodotArgs @("--headless", "--path", ".", "--import", "--quit")
    Invoke-GodotStep -Label "2/11 Main scene smoke check (--quit-after 30)" -GodotArgs @("--headless", "--path", ".", "--quit-after", "30")

    Invoke-GodotStep -Label "3/11 Stage 2 tests (run_stage2_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_stage2_tests.gd")
    Invoke-GodotStep -Label "4/11 Stage 2 challenger probes (challenger_probes.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/challenger_probes.gd")
    Invoke-GodotStep -Label "5/11 Stage 3 tests (run_stage3_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_stage3_tests.gd")
    Invoke-GodotStep -Label "6/11 Stage 3 challenger probes (challenger_s3_probes.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/challenger_s3_probes.gd")
    Invoke-GodotStep -Label "7/11 Stage 4 tests (run_stage4_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_stage4_tests.gd")
    Invoke-GodotStep -Label "8/11 Stage 4 challenger probes (challenger_s4_probes.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/challenger_s4_probes.gd")
    Invoke-GodotStep -Label "9/11 P1 & P2 VFX smoke tests (run_vfx_smoke_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_vfx_smoke_tests.gd")
    Invoke-GodotStep -Label "10/11 P1 & P2 VFX challenger probes (challenger_vfx_probes.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/challenger_vfx_probes.gd")

    Invoke-GodotStep -Label "11/11 Export resource pack (build/arc_loop.pck)" -GodotArgs @("--headless", "--path", ".", "--export-pack", "Windows Desktop", "build/arc_loop.pck")

    $PckPath = Join-Path $BuildDir "arc_loop.pck"
    if (Test-Path $PckPath) {
        $PckSize = (Get-Item $PckPath).Length
        Write-Host "[OK] Exported resource pack: $PckPath ($PckSize bytes)" -ForegroundColor Green
    }

    Write-Host ""
    if (Test-Path $TemplateExe) {
        Invoke-GodotStep -Label "Bonus: Export Windows Desktop release executable (build/arc_loop.exe)" -GodotArgs @("--headless", "--path", ".", "--export-release", "Windows Desktop", "build/arc_loop.exe")
        $ExePath = Join-Path $BuildDir "arc_loop.exe"
        if (Test-Path $ExePath) {
            $ExeSize = (Get-Item $ExePath).Length
            Write-Host "[OK] Exported standalone Windows release: $ExePath ($ExeSize bytes)" -ForegroundColor Green
        }
    } else {
        Write-Host "[INFO] Official Godot 4.7.2 export template not found at:" -ForegroundColor Yellow
        Write-Host "       $TemplateExe" -ForegroundColor Yellow
        Write-Host "[INFO] Skipping --export-release (build/arc_loop.exe will NOT be faked)." -ForegroundColor Yellow
        Write-Host "[INFO] To produce build/arc_loop.exe:" -ForegroundColor Yellow
        Write-Host "       1. Download Godot 4.7.2 Standard Export Templates (.tpz)." -ForegroundColor Yellow
        Write-Host "       2. Extract templates into: $TemplateDir" -ForegroundColor Yellow
        Write-Host "       3. Re-run this script: .\tools\package_release.ps1" -ForegroundColor Yellow
    }

    Write-Host ""
    Write-Host "[package_release] ALL VERIFICATION & PACKAGING STEPS COMPLETED SUCCESSFULLY." -ForegroundColor Green
    exit 0
}
finally {
    Pop-Location
}
