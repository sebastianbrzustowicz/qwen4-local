# Qwen4-35B-A3B (local · Basalt + OpenCode)

Lokalne uruchamianie modelu **Qwen4-35B-A3B NVFP4** (z DFlash 2, kontekstem `131K` i `reasoning-effort: xhigh`) przez silnik [Basalt](https://github.com/jesdga95/basalt) + agenta **OpenCode** jedną komendą `qwen4`.

## Wymagania

- Linux x86-64 + karta NVIDIA **RTX 50 (Blackwell, `sm_120`)** ze sterownikiem R580+
- Zainstalowane `libcublas.so.13` (CUDA 13)
- ~32 GB RAM i ~35 GB wolnego miejsca na dysku
- [OpenCode](https://opencode.ai) (do trybu agentowego)

## Install

```bash
./install.sh
```

Skrypt automatycznie:
1. pobiera binarki **Basalt** (`bin/`), jeśli ich brakuje,
2. instaluje `uv` (do `.tools/`) i tworzy środowisko `.venv`,
3. pobiera model `Qwen4-35B-A3B-NVFP4.basalt` (~32 GiB) do `models/`,
4. dodaje komendę `qwen4` do `~/.local/bin/qwen4`,
5. dopisuje providera `basalt/qwen4` do `~/.config/opencode/opencode.json` i uruchamia `basalt doctor`.

## Start

Z dowolnego katalogu projektu:

```bash
qwen4
```

Uruchamia serwer Basalt, otwiera **OpenCode** w bieżącym katalogu, a po wyjściu automatycznie zamyka serwer i zwalnia VRAM/RAM.

Pozostałe warianty:
- `qwen4 --keep` — zostawia serwer Basalt działający w tle po zamknięciu OpenCode
- `qwen4 mini` — tryb *mini* OpenCode (`-m basalt/qwen4`)
- `qwen4 run "zadanie"` — pojedyncze polecenie z terminala
- `qwen4 web` — uruchamia tylko serwer + Web UI (`http://127.0.0.1:8080/`)
- `qwen4 status` / `qwen4 stop` — sprawdzenie lub zatrzymanie serwera w tle

## Endpointy (gdy serwer działa)

- **Web UI:** `http://127.0.0.1:8080/`
- **OpenAI API:** `http://127.0.0.1:8080/v1` (model: `qwen4`)
- **Anthropic API:** `http://127.0.0.1:8080`
