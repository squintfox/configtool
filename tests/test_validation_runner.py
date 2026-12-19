import os
import shutil
import subprocess
from pathlib import Path

import pytest

PWSH = shutil.which('pwsh')
pytestmark = pytest.mark.skipif(PWSH is None, reason='PowerShell is not installed')


@pytest.fixture
def runner(tmp_path):
    root = tmp_path / 'repo'
    build = root / 'build'
    build.mkdir(parents=True)
    source = Path(__file__).resolve().parents[1] / 'build' / 'run_all_tests.ps1'
    shutil.copyfile(source, build / source.name)
    for package in (
        'configtool',
        'configtool-client/configtool_client',
        'configtool-secrets/configtool_secrets',
    ):
        (root / package).mkdir(parents=True)

    harness = tmp_path / 'harness.ps1'
    harness.write_text(
        '''
function uv {
    $call = $args -join ' '
    Add-Content -LiteralPath $env:UV_TRACE -Value $call
    $global:LASTEXITCODE = 0
    if ($env:FAIL_STEPS) {
        if ($call -like 'sync *') { $global:LASTEXITCODE = 2 }
        if ($call -like '* pyright *') { throw 'type checker unavailable' }
        if ($call -like '* pytest *') { $global:LASTEXITCODE = 4 }
    }
}
$arguments = @{}
if ($env:PARTIAL_RUN) {
    $arguments.SkipSync = $true
    $arguments.JUnitXml = 'results.xml'
    $arguments.PytestArgs = @('-x', 'tests/test_db.py')
}
& $env:RUNNER_PATH @arguments
exit $LASTEXITCODE
''',
        encoding='utf-8',
    )
    trace = tmp_path / 'trace'

    def run(**settings):
        env = os.environ.copy()
        env.pop('PARTIAL_RUN', None)
        env.pop('FAIL_STEPS', None)
        env.update(RUNNER_PATH=str(build / source.name), UV_TRACE=str(trace), **settings)
        return subprocess.run(
            [PWSH, '-NoLogo', '-NoProfile', '-File', str(harness)],
            cwd=tmp_path,
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )

    return root, trace, run


def test_full_run_keeps_project_coverage_gate(runner):
    _, trace, run = runner
    result = run()

    assert result.returncode == 0, result.stderr
    assert trace.read_text().splitlines() == [
        'sync --all-packages --group dev',
        'run --no-sync pyright -p pyrightconfig.strict.json',
        'run --no-sync pytest --cov-report=xml',
    ]


def test_partial_run_skips_sync_and_coverage_gate(runner):
    _, trace, run = runner
    result = run(PARTIAL_RUN='1')

    assert result.returncode == 0, result.stderr
    assert trace.read_text().splitlines() == [
        'run --no-sync pyright -p pyrightconfig.strict.json',
        (
            'run --no-sync pytest --cov-report=xml --junitxml=results.xml '
            '--cov-fail-under=0 -x tests/test_db.py'
        ),
    ]


def test_failures_are_reported_without_skipping_later_steps(runner):
    root, trace, run = runner
    (root / 'configtool' / 'test_misplaced.py').touch()
    result = run(FAIL_STEPS='1')

    assert result.returncode == 1
    assert 'Misplaced pytest file:' in result.stdout
    assert 'Sync dev dependencies (exit code 2)' in result.stdout
    assert 'Run strict Pyright: type checker unavailable' in result.stdout
    assert 'Run pytest (exit code 4)' in result.stdout
    assert len(trace.read_text().splitlines()) == 3
