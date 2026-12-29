# HEXAPULSE

A fast, Super Hexagon-style reflex game for the browser with 7 levels, saved high scores, volume options and plenty of funny death voice lines.

**Live:** https://hexapulse.coolsolutions.ch · Part of the AI projects on [CoolSolutions.ch](https://coolsolutions.ch) · This repository is the source of truth.

## Setup & Secrets

No secrets, environment variables or databases are needed. The only Worker binding is `ASSETS` (Static Assets). Deploying needs a Cloudflare account (`npx wrangler login`).

The GDAI MCP editor plugin (`addons/gdai-mcp-plugin-godot/`) is licensed software and is deliberately **not** in this repository. `project.godot` still references it; Godot only warns when it is missing, and `export-web.sh` removes those lines for the export. Voice lines were generated with [Piper](https://github.com/rhasspy/piper) (`en_GB-alan-medium`); to regenerate them, put the model in `tools/voice/models/` and run `tools/voice/gen.py`.

## Build & deploy

Needs Godot 4.7.2 with web export templates (on PATH as `godot`) and [uv](https://docs.astral.sh/uv/).

```bash
./export-web.sh                 # Godot web export to build/web
bash deploy/prepare.sh          # deploy/public + precompressed wasm
cd deploy && npx wrangler deploy
```

## Testing & CI

```bash
cd ci && npm ci
npm test
```

Requires Godot 4.7 on `PATH` (or set `GODOT`). `npm test` runs static project and Worker checks, compiles every GDScript, runs the headless gameplay tests. The Godot engine version is pinned in `ci/install_godot.py` and upgraded manually.

GitHub Actions (`.github/workflows/ci.yml`) runs these checks on every push to `main` and every pull request. No secrets are needed. Dependabot (`.github/dependabot.yml`) checks for updates monthly, groups minor and patch updates into one PR and keeps major updates separate.
