# Run this to update uv lockfile and .pre-commit-config.yaml to latest published
# versions of packages.

& $($PsScriptRoot + '\..\setup_venv.ps1') -UpgradeDependencies
if (-not $?) { throw 'Environment setup failed.' }

Write-Host 'Updating pre-commit...'
pre-commit autoupdate
if (-not $?) { throw 'pre-commit autoupdate failed.' }
pre-commit gc       # garbage collect unused pre-commit hooks
if (-not $?) { throw 'pre-commit gc failed.' }
pre-commit clean    # remove any cached/prepared pre-commit environments
if (-not $?) { throw 'pre-commit clean failed.' }
