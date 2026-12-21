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
    Invoke-GodotStep -Label "1/17 Headless resource import (--import --quit)" -GodotArgs @("--headless", "--path", ".", "--import", "--quit")
    Invoke-GodotStep -Label "2/17 Main scene smoke check (--quit-after 30)" -GodotArgs @("--headless", "--path", ".", "--quit-after", "30")

    Invoke-GodotStep -Label "3/17 Tutorial tests (run_tutorial_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_tutorial_tests.gd")
    Invoke-GodotStep -Label "4/17 Stage 2 tests (run_stage2_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_stage2_tests.gd")
    Invoke-GodotStep -Label "5/17 Stage 2 challenger probes (challenger_probes.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/challenger_probes.gd")
    Invoke-GodotStep -Label "6/17 Stage 3 tests (run_stage3_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_stage3_tests.gd")
    Invoke-GodotStep -Label "7/17 Stage 3 challenger probes (challenger_s3_probes.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/challenger_s3_probes.gd")
    Invoke-GodotStep -Label "8/17 Stage 4 tests (run_stage4_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_stage4_tests.gd")
    Invoke-GodotStep -Label "9/17 Stage 4 challenger probes (challenger_s4_probes.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/challenger_s4_probes.gd")
    Invoke-GodotStep -Label "10/17 P1 & P2 VFX smoke tests (run_vfx_smoke_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_vfx_smoke_tests.gd")
    Invoke-GodotStep -Label "11/17 P1 & P2 VFX challenger probes (challenger_vfx_probes.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/challenger_vfx_probes.gd")
    Invoke-GodotStep -Label "12/17 P0 performance contracts (test_p0_perf_contracts.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/test_p0_perf_contracts.gd")
    Invoke-GodotStep -Label "13/17 P1 performance contracts (test_p1_perf_contracts.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/test_p1_perf_contracts.gd")
    Invoke-GodotStep -Label "14/17 Flow & pacing E2E telemetry (test_flow_pacing_e2e.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/test_flow_pacing_e2e.gd")
    Invoke-GodotStep -Label "15/17 Impact juice & closeup tests (run_impact_juice_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_impact_juice_tests.gd")
    Invoke-GodotStep -Label "16/17 Direct-gameplay UX tests (run_gameplay_ux_tests.gd)" -GodotArgs @("--headless", "--path", ".", "--script", "res://tests/run_gameplay_ux_tests.gd")

    Invoke-GodotStep -Label "17/17 Export resource pack (build/arc_loop.pck)" -GodotArgs @("--headless", "--path", ".", "--export-pack", "Windows Desktop", "build/arc_loop.pck")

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
            Write-Host "[package_release] Bonus smoke check: $ExePath --headless --quit-after 10" -ForegroundColor Cyan
            & $ExePath --headless --quit-after 10
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[ERROR] Exported executable smoke check failed with exit code $LASTEXITCODE" -ForegroundColor Red
                exit $LASTEXITCODE
            }
            Write-Host "[OK] Exported standalone executable smoke check passed." -ForegroundColor Green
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
