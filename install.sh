#!/usr/bin/env bash
set -euo pipefail

# Setup script for Qwen4-35B-A3B NVFP4 (Basalt + OpenCode + qwen4 command)
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
cd "$SCRIPT_DIR"

MODEL_REPO="jesdga/Qwen4-35B-A3B-Basalt"
MODEL_FILE="Qwen4-35B-A3B-NVFP4.basalt"
MODEL_PATH="$SCRIPT_DIR/models/$MODEL_FILE"
BASALT_VERSION="v0.11.0"
BASALT_URL="https://github.com/jesdga95/basalt/releases/download/${BASALT_VERSION}/basalt-${BASALT_VERSION}-linux-x64.tar.gz"
LINK_PATH="$HOME/.local/bin/qwen4"
OPENCODE_CFG="$HOME/.config/opencode/opencode.json"

echo "==> Install directory: $SCRIPT_DIR"

# 1. Basalt release files (when missing after git clone)
if [[ ! -x "$SCRIPT_DIR/bin/basalt" || ! -d "$SCRIPT_DIR/serve" || ! -f "$SCRIPT_DIR/pyproject.toml" ]]; then
  echo "==> Downloading Basalt (${BASALT_VERSION})..."
  TMP_TAR="$(mktemp /tmp/basalt-XXXXXX.tar.gz)"
  curl -fL --progress-bar -o "$TMP_TAR" "$BASALT_URL"
  tar -xzf "$TMP_TAR" --strip-components=1 -C "$SCRIPT_DIR" --exclude="*/README.md" --exclude="*/LICENSE"
  rm -f "$TMP_TAR"
fi

# 2. Optional wider/full-width chat drawer patch for Web UI
if [[ -f "$SCRIPT_DIR/patches/wide-chat.patch" ]] && ! grep -q "resize-h" "$SCRIPT_DIR/serve/web/app.css" 2>/dev/null; then
  echo "==> Applying Web UI patch (wide-chat.patch)..."
  git apply --directory=. "$SCRIPT_DIR/patches/wide-chat.patch" 2>/dev/null \
    || patch -p1 -d "$SCRIPT_DIR" < "$SCRIPT_DIR/patches/wide-chat.patch" \
    || echo "Warning: failed to apply wide-chat.patch (skipping)."
fi

# 3. uv
if command -v uv >/dev/null 2>&1; then
  UV_BIN="$(command -v uv)"
elif [[ -x "$SCRIPT_DIR/.tools/uv" ]]; then
  UV_BIN="$SCRIPT_DIR/.tools/uv"
else
  echo "==> Installing uv locally into .tools/..."
  mkdir -p "$SCRIPT_DIR/.tools"
  curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR="$SCRIPT_DIR/.tools" UV_NO_MODIFY_PATH=1 sh
  UV_BIN="$SCRIPT_DIR/.tools/uv"
fi

# 4. Python environment (.venv)
echo "==> Syncing Python environment (.venv)..."
rm -rf "$SCRIPT_DIR/.venv"
"$UV_BIN" sync

# 5. Model pack download (skipped if already present unless --download is passed)
if [[ ! -f "$MODEL_PATH" ]] || [[ "${1:-}" == "--download" ]]; then
  echo "==> Downloading $MODEL_FILE (~32 GiB) from Hugging Face..."
  mkdir -p "$SCRIPT_DIR/models"
  "$UV_BIN" tool run --from "huggingface-hub[hf_xet]" \
    hf download "$MODEL_REPO" "$MODEL_FILE" --local-dir "$SCRIPT_DIR/models"
else
  echo "==> Model already downloaded: $MODEL_PATH"
fi

# 6. Install qwen4 launcher symlink in ~/.local/bin
echo "==> Linking qwen4 command -> $LINK_PATH"
mkdir -p "$(dirname "$LINK_PATH")"
chmod +x "$SCRIPT_DIR/qwen4.sh"
ln -sf "$SCRIPT_DIR/qwen4.sh" "$LINK_PATH"

# 7. Register basalt/qwen4 provider in OpenCode config (if missing)
if command -v python3 >/dev/null 2>&1; then
  mkdir -p "$(dirname "$OPENCODE_CFG")"
  python3 - "$OPENCODE_CFG" <<'PY'
import json, pathlib, sys
p = pathlib.Path(sys.argv[1])
data = json.loads(p.read_text(encoding="utf-8")) if p.exists() else {"$schema": "https://opencode.ai/config.json"}
providers = data.setdefault("provider", {})
if "basalt" not in providers:
    providers["basalt"] = {
        "npm": "@ai-sdk/openai-compatible",
        "name": "Basalt (local)",
        "options": {"baseURL": "http://127.0.0.1:8080/v1"},
        "models": {
            "qwen4": {
                "name": "Qwen4-35B-A3B NVFP4 (Basalt)",
                "limit": {"context": 131072, "output": 32768},
                "modalities": {"input": ["text", "image"], "output": ["text"]},
            }
        },
    }
    data.setdefault("model", "basalt/qwen4")
    p.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    print(f"==> Added basalt/qwen4 provider to {p}")
else:
    print(f"==> Provider basalt is already configured in {p}")
PY
fi

# 8. Diagnostics check
echo "==> Running basalt doctor..."
"$SCRIPT_DIR/bin/basalt" doctor --config "$SCRIPT_DIR/basalt_config.json"

echo ""
echo "Done! Run 'qwen4' from any directory."
