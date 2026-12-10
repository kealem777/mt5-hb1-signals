# Project Standards (Portable Rules)

1. **Storage & Caches:** Store projects and build artifacts on Drive `D:` when available (`D:\Projects\<ProjectName>`). Never store secrets or large temporary build caches on Drive `C:`.
2. **Project Context (`docs/`):** Maintain `docs/architecture.md`, `docs/progress.md`, and `docs/notes.md`. Read `docs/` first before scanning the whole repository. Update `docs/progress.md` after milestones.
3. **Security & `.gitignore`:**
   - NEVER commit Telegram Bot Tokens, Chat IDs, API keys, `.env*`, or personal MT5 `.set` presets (`*_VIP_*.set`, `*_Personal_*.set`, `*.local.set`, `*.secret.set`).
   - Run `git status` and a secret scan before every commit/push.
4. **MQL5 Encoding:** Keep `.mq5` and `.set` files in **UTF-16LE with BOM (`FF FE`)** so MetaEditor 5 and MetaTrader 5 preserve Russian labels and Telegram messages cleanly.
5. **Post-Edit Verification:** After editing `.mq5` source files, recompile with `metaeditor64.exe /compile` and confirm `0 errors, 0 warnings` before copying `.ex5` to MT5 or committing.
