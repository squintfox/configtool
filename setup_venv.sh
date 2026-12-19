#!/usr/bin/env bash
# This can be run to set up your local machine with all requirements (or update them)

set -euo pipefail

upgrade_dependencies=false
case "${1:-}" in
  "") ;;
  --upgrade-dependencies) upgrade_dependencies=true; shift ;;
  *) echo "Usage: $0 [--upgrade-dependencies]" >&2; exit 2 ;;
esac
if (( $# > 0 )); then
  echo "Usage: $0 [--upgrade-dependencies]" >&2
  exit 2
fi

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$project_root"

echo ""
echo "Please wait, installing/upgrading environment... (this may take a few minutes)"
echo ""

unset VIRTUAL_ENV

# install/upgrade uv (assumes Linux/macOS; for Windows use winget)
curl -LsSf https://astral.sh/uv/install.sh | sh
export PATH="$HOME/.local/bin:$PATH"
if ! command -v uv >/dev/null 2>&1; then
  echo "uv not found. Setup unsuccessful." >&2
  exit 1
fi

# shell completion for uv and uvx (bash)
PROFILE_FILE="$HOME/.bashrc"
if [[ ! -f "$PROFILE_FILE" ]]; then
  touch "$PROFILE_FILE"
fi
COMPLETION_LINE='eval "$(uv generate-shell-completion bash)"'
grep -qxF "$COMPLETION_LINE" "$PROFILE_FILE" || echo "$COMPLETION_LINE" >> "$PROFILE_FILE"
COMPLETION_LINE_UVX='eval "$(uvx --generate-shell-completion bash)"'
grep -qxF "$COMPLETION_LINE_UVX" "$PROFILE_FILE" || echo "$COMPLETION_LINE_UVX" >> "$PROFILE_FILE"

PY_VERSION="$(tr -d '\r\n' < .python-version)"
if [[ -z "$PY_VERSION" ]]; then
  echo ".python-version must not be empty." >&2
  exit 1
fi

export UV_SYSTEM_CERTS=true

uv python install "$PY_VERSION" --force
uv python upgrade

# create venv if it doesn't exist
if [[ ! -d ".venv" ]]; then
  uv venv --python "$PY_VERSION"
fi
# activate venv
source .venv/bin/activate

if [[ "$upgrade_dependencies" == true ]]; then
  echo "Updating uv lockfile and syncing dependencies..."
  uv sync --all-packages --all-groups --upgrade
else
  uv sync --all-packages --all-groups
fi

uv pip install --upgrade --requirements configtool-client/pyproject.toml
uv pip install --upgrade --requirements configtool-secrets/pyproject.toml

# install the local packages in editable mode
uv pip install -e ./configtool-client -e ./configtool-secrets

# install local pre-commit hooks
.venv/bin/pre-commit install

echo ""
echo "Completed environment setup."
echo ""
