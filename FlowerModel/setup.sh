#!/bin/bash
# Installs what the trained Flower model needs into its own folder. Flower runs
# this from Settings. Nothing outside the folder is changed; delete the folder
# to undo it. Lines starting with STEP are shown in the app.
set -euo pipefail
SHIPPED="$(cd "$(dirname "$0")" && pwd)"
ROOT="${1:?usage: setup.sh FOLDER}"
mkdir -p "$ROOT/adapters" "$ROOT/models"
cd "$ROOT"
rm -f ready

export UV_PYTHON_INSTALL_DIR="$ROOT/python" UV_CACHE_DIR="$ROOT/cache" UV_NO_CONFIG=1

echo "STEP 1 of 3: installing the tools…"
[[ -x tools/bin/python3 ]] || python3 -m venv tools
tools/bin/python3 -m pip install --quiet --disable-pip-version-check uv
[[ -x runtime/bin/python ]] || tools/bin/uv venv --quiet --managed-python --python 3.12 runtime
# Fixed versions, because Flower reads this version's output while training.
tools/bin/uv pip install --quiet --python runtime/bin/python 'mlx-lm[train]==0.32.2' 'mlx==0.32.5'
rm -rf cache

echo "STEP 2 of 3: downloading the model (about 900 MB)…"
runtime/bin/python - <<'PY'
from huggingface_hub import snapshot_download
snapshot_download("mlx-community/Qwen2.5-1.5B-Instruct-4bit", local_dir="models/base")
PY

echo "STEP 3 of 3: adding Flower's training…"
cp "$SHIPPED"/adapters/* adapters/
cp "$SHIPPED"/NOTICE.txt "$SHIPPED"/QWEN-LICENSE.txt .
touch ready
