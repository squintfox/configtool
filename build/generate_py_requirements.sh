#!/usr/bin/env bash
# Run this to update uv lockfile and .pre-commit-config.yaml to latest published
# versions of packages.

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_root="$(cd -- "$script_dir/.." && pwd)"

cd "$project_root"

"$project_root/setup_venv.sh" --upgrade-dependencies

echo 'Updating pre-commit...'
"$project_root/.venv/bin/pre-commit" autoupdate
"$project_root/.venv/bin/pre-commit" gc
"$project_root/.venv/bin/pre-commit" clean