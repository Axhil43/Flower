#!/bin/zsh
# Install the optional local runtime and download the Qwen base model.
set -euo pipefail
cd "$(dirname "$0")"
if [[ ! -x runtime/bin/python ]]; then
  python3 -m venv runtime
fi
runtime/bin/python -m pip install 'mlx-lm[train]'
runtime/bin/python - <<'PY'
from huggingface_hub import snapshot_download
snapshot_download("mlx-community/Qwen2.5-1.5B-Instruct-4bit", local_dir="models/base")
PY
echo "Flower model runtime is ready. Select Flower model in the app's API settings."
