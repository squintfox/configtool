<#
.SYNOPSIS
    Runs the Configtool workspace validation suite.

.DESCRIPTION
    Checks test layout, syncs dependencies, runs strict Pyright, and runs pytest.
    All steps are attempted; the script exits 1 if any step fails. Full pytest
    runs enforce the coverage threshold in pyproject.toml; custom pytest
    arguments disable that threshold unless they explicitly set another one.

.PARAMETER SkipSync
    Use the existing environment without syncing dependencies.

.PARAMETER JUnitXml
    Write JUnit XML results to this path.

.PARAMETER PytestArgs
    Additional pytest arguments, such as a test path or '-x'.
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$SkipSync,
    [string]$JUnitXml,
    [string[]]$PytestArgs = @()
)

$ErrorActionPreference = 'Stop'
$env:UV_SYSTEM_CERTS = 'true'
$failures = New-Object System.Collections.Generic.List[string]

function Invoke-Step {
    param([string]$Name, [scriptblock]$Command)

    Write-Host "`n==> $Name" -ForegroundColor Cyan
    $global:LASTEXITCODE = 0
    try {
        & $Command
        if ($LASTEXITCODE -ne 0) {
            $failures.Add("$Name (exit code $LASTEXITCODE)")
        }
    }
    catch {
        $failures.Add("${Name}: $($_.Exception.Message)")
    }
}

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
Push-Location $repoRoot
try {
    Write-Host "`n==> Check test file layout" -ForegroundColor Cyan
    foreach ($package in @(
        'configtool',
        'configtool-client/configtool_client',
        'configtool-secrets/configtool_secrets'
    )) {
        try {
            $misplacedTests = Get-ChildItem -LiteralPath $package -Recurse -File -Force -Filter '*.py' |
                Where-Object {
                    $_.Name -like 'test_*.py' -or $_.Name -like '*_test.py' -or $_.Name -eq 'conftest.py'
                }
            foreach ($testFile in $misplacedTests) {
                $relativePath = Resolve-Path -LiteralPath $testFile.FullName -Relative
                $failures.Add("Misplaced pytest file: $relativePath (move it under tests/)")
            }
        }
        catch {
            $failures.Add("Test layout check for ${package}: $($_.Exception.Message)")
        }
    }

    if (-not $SkipSync) {
        Invoke-Step 'Sync dev dependencies' { uv sync --all-packages --group dev }
    }

    Invoke-Step 'Run strict Pyright' { uv run --no-sync pyright -p pyrightconfig.strict.json }

    $pytestArguments = @('--cov-report=xml')
    if ($JUnitXml) {
        $pytestArguments += "--junitxml=$JUnitXml"
    }
    if ($PytestArgs.Count -gt 0) {
        $pytestArguments += '--cov-fail-under=0'
        Write-Host 'Skipping the default coverage threshold for custom pytest arguments.' -ForegroundColor Yellow
    }
    $pytestArguments += $PytestArgs
    Invoke-Step 'Run pytest' { uv run --no-sync pytest @pytestArguments }
}
finally {
    Pop-Location
}

Write-Host "`n$('=' * 80)" -ForegroundColor Cyan
if ($failures.Count -eq 0) {
    Write-Host 'SUCCESS: all checks passed.' -ForegroundColor Green
    exit 0
}
Write-Host 'FAILED:' -ForegroundColor Red
foreach ($failure in $failures) {
    Write-Host "  - $failure" -ForegroundColor Red
}
exit 1
