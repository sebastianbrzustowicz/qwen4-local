#!/usr/bin/env bash
set -euo pipefail

# Kompletny skrypt instalacyjny dla Qwen4-35B-A3B (Basalt + OpenCode + alias qwen4)
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
cd "$SCRIPT_DIR"

MODEL_REPO="jesdga/Qwen4-35B-A3B-Basalt"
MODEL_FILE="Qwen4-35B-A3B-NVFP4.basalt"
MODEL_PATH="$SCRIPT_DIR/models/$MODEL_FILE"
BASALT_VERSION="v0.11.0"
BASALT_URL="https://github.com/jesdga95/basalt/releases/download/${BASALT_VERSION}/basalt-${BASALT_VERSION}-linux-x64.tar.gz"
LINK_PATH="$HOME/.local/bin/qwen4"
OPENCODE_CFG="$HOME/.config/opencode/opencode.json"

echo "==> Katalog instalacji: $SCRIPT_DIR"

# 0. Paczka Basalt (jeśli brak po git clone)
if [[ ! -x "$SCRIPT_DIR/bin/basalt" || ! -d "$SCRIPT_DIR/serve" || ! -f "$SCRIPT_DIR/pyproject.toml" ]]; then
  echo "==> Pobieram Basalt (${BASALT_VERSION})..."
  TMP_TAR="$(mktemp /tmp/basalt-XXXXXX.tar.gz)"
  curl -fL --progress-bar -o "$TMP_TAR" "$BASALT_URL"
  tar -xzf "$TMP_TAR" --strip-components=1 -C "$SCRIPT_DIR" --exclude="*/README.md"
  rm -f "$TMP_TAR"
fi

# 0b. Opcjonalny patch na szerszy/pełnoekranowy czat w Web UI
if [[ -f "$SCRIPT_DIR/patches/wide-chat.patch" ]] && ! grep -q "resize-h" "$SCRIPT_DIR/serve/web/app.css" 2>/dev/null; then
  echo "==> Nakładam patch na Web UI (wide-chat.patch)..."
  git apply --directory=. "$SCRIPT_DIR/patches/wide-chat.patch" 2>/dev/null \
    || patch -p1 -d "$SCRIPT_DIR" < "$SCRIPT_DIR/patches/wide-chat.patch" \
    || echo "Uwaga: nie udało się nałożyć wide-chat.patch (pomijam)."
fi

# 1. uv
if command -v uv >/dev/null 2>&1; then
  UV_BIN="$(command -v uv)"
elif [[ -x "$SCRIPT_DIR/.tools/uv" ]]; then
  UV_BIN="$SCRIPT_DIR/.tools/uv"
else
  echo "==> Instaluję uv lokalnie do .tools/"
  mkdir -p "$SCRIPT_DIR/.tools"
  curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR="$SCRIPT_DIR/.tools" UV_NO_MODIFY_PATH=1 sh
  UV_BIN="$SCRIPT_DIR/.tools/uv"
fi

# 2. Środowisko Python (.venv)
echo "==> Synchronizuję środowisko Python (.venv)..."
rm -rf "$SCRIPT_DIR/.venv"
"$UV_BIN" sync

# 3. Pobranie modelu (jeśli jeszcze go nie ma)
if [[ ! -f "$MODEL_PATH" ]] || [[ "${1:-}" == "--download" ]]; then
  echo "==> Pobieram $MODEL_FILE (~32 GiB) z Hugging Face..."
  mkdir -p "$SCRIPT_DIR/models"
  "$UV_BIN" tool run --from "huggingface-hub[hf_xet]" \
    hf download "$MODEL_REPO" "$MODEL_FILE" --local-dir "$SCRIPT_DIR/models"
else
  echo "==> Model już pobrany: $MODEL_PATH"
fi

# 4. Alias / komenda qwen4 w ~/.local/bin
echo "==> Instaluję komendę qwen4 -> $LINK_PATH"
mkdir -p "$(dirname "$LINK_PATH")"
chmod +x "$SCRIPT_DIR/qwen4.sh"
ln -sf "$SCRIPT_DIR/qwen4.sh" "$LINK_PATH"

# 5. Konfiguracja providera basalt/qwen4 w OpenCode (jeśli brak)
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
    print(f"==> Dodano providera basalt/qwen4 do {p}")
else:
    print(f"==> Provider basalt jest już skonfigurowany w {p}")
PY
fi

# 6. Test diagnostyczny Basalt
echo "==> Sprawdzam konfigurację (basalt doctor)..."
"$SCRIPT_DIR/bin/basalt" doctor --config "$SCRIPT_DIR/basalt_config.json"

echo ""
echo "Gotowe! Uruchom z dowolnego katalogu: qwen4"
