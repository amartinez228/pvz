# PvZ Fusion Remake (Godot 4 — iOS & Windows Demo)

An original, data-driven recreation of **Plants vs. Zombies Fusion** styled with **Plants vs. Zombies 2** polish, widescreen layout, and snappy game feel — built in **Godot 4.3+ / 4.4** (strictly statically typed GDScript, Mobile renderer) targeting **iPhone (iOS Landscape, 60 FPS)** plus a standalone **Windows desktop demo** exported from the same project.

## Repository Layout

- [`HANDOFF.md`](HANDOFF.md) — **Start here if you are an AI agent or developer continuing Phases 2–4.** Contains current verified state, locked interfaces, non-negotiable PvZ Fusion constraints, and the step-by-step completion plan.
- [`docs/phase1_architecture.md`](docs/phase1_architecture.md) — Complete Godot 4 architecture specification, decoupled `Node2D` vs. `CanvasLayer` contracts, `LaneSimulator` design, iOS SafeArea math, and touch ergonomics.
- [`docs/evidence/`](docs/evidence/) — Phase 0 reverse-engineering reports ([`code_analysis.md`](docs/evidence/code_analysis.md), [`asset_analysis.md`](docs/evidence/asset_analysis.md)) and raw dumps from `PC_PVZ-Fusion-4.2`.
- [`pvz_fusion_godot/`](pvz_fusion_godot/) — Clean, self-contained Godot 4 project (`res://`).
- [`tools/verify_pvz_fusion.ps1`](tools/verify_pvz_fusion.ps1) — Automated Godot 4.3 isolated import, validation suite, and Windows release export checker.

## Current Milestone Status (~50% Overall)

- **Phase 0 (Reverse Engineering & Evidence)**: Complete & verified (`100%`).
- **Phase 1 (Godot 4 Architecture, Typed Schemas, `EventBus`, `FusionRegistry`, `GameDataLoader`)**: Complete, hardened & verified (`100%`).
- **Toolchain & Export Presets (Godot 4.3 + Windows/iOS templates)**: Ready (`100%`).
- **Phase 2 (Core Gameplay)**: 4 engine primitives (`LawnGrid`, `LaneSimulator`, `TouchInputController`, `WaveManager`) + 6 passing Godot 4.3 suites complete (`~45%`); modular behaviors, `FusionRegistry`/`EventBus` gameplay wiring, sun orbs, lawnmowers, and `lawn.tscn` next.
- **Phase 3 (PvZ2 Visuals, Rigs, Shaders, `GPUParticles2D`, `CanvasLayer` HUD & Fusion Almanac)**: Pending.
- **Phase 4 (Adventure Levels 1–5 & Playable Windows Demo)**: Levels 1–2 in `game_data.json`; Levels 3–5, `main.tscn`, and `PvZ_Fusion_Demo.exe` next.

## Quick Verification (Godot 4.3-stable)

If `tools/godot/` is not present locally, download `Godot_v4.3-stable_win64.exe.zip` (and `Godot_v4.3-stable_export_templates.tpz` for `-BuildWindows`) from [Godot 4.3-stable Releases](https://github.com/godotengine/godot/releases/tag/4.3-stable) and extract into `tools/godot/`.

```powershell
# Isolated import + all 6 headless validation suites
powershell.exe -NoProfile -File tools/verify_pvz_fusion.ps1

# Add -BuildWindows once scenes/world/main.tscn is wired
powershell.exe -NoProfile -File tools/verify_pvz_fusion.ps1 -BuildWindows
```
