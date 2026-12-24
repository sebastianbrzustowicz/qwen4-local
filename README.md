# Qwen4-35B-A3B (Local · Basalt + OpenCode)

Run **Qwen4-35B-A3B NVFP4** locally (with DFlash 2 speculative decoding, `131K` context, and `reasoning-effort: xhigh`) using [Basalt](https://github.com/jesdga95/basalt) and **OpenCode** with a single `qwen4` command.

## Requirements

- Linux x86-64 + NVIDIA **RTX 50 (Blackwell, `sm_120`, 12 GB+ VRAM)** with R580+ driver
- `libcublas.so.13` (CUDA 13)
- ~32 GB RAM and ~35 GB free disk space
- [OpenCode](https://opencode.ai) (for the coding agent)

## Install

```bash
git clone https://github.com/sebastianbrzustowicz/qwen4-local.git
cd qwen4-local
./install.sh
```

The script automatically:
1. downloads the **Basalt** release (`v0.11.0`) if missing and applies the wider Web UI chat patch,
2. installs `uv` (into `.tools/`) and creates the `.venv` environment,
3. downloads `Qwen4-35B-A3B-NVFP4.basalt` (~32 GiB) into `models/`,
4. links the `qwen4` command to `~/.local/bin/qwen4`,
5. registers the `basalt/qwen4` provider in `~/.config/opencode/opencode.json` and runs `basalt doctor`.

## Start

From any project directory:

```bash
qwen4
```

Starts the Basalt server, opens **OpenCode** in the current directory, and automatically stops the server on exit to free VRAM and RAM.

Other options:
- `qwen4 --keep` — keep the Basalt server running in the background after closing OpenCode
- `qwen4 mini` — launch OpenCode in *mini* mode (`-m basalt/qwen4`)
- `qwen4 run "task"` — run a one-shot prompt from the terminal
- `qwen4 web` — start only the server + Web UI (`http://127.0.0.1:8080/`)
- `qwen4 status` / `qwen4 stop` — check or stop a background server

## Endpoints (while running)

- **Web UI:** `http://127.0.0.1:8080/`
- **OpenAI API:** `http://127.0.0.1:8080/v1` (model: `qwen4`)
- **Anthropic API:** `http://127.0.0.1:8080`
