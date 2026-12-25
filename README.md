# PvZ Fusion Remake (Godot 4 — iOS & Windows Demo)

An original, data-driven recreation of **Plants vs. Zombies Fusion** built in **Godot 4.3+ / 4.4** (strictly statically typed GDScript, Mobile renderer) targeting **iPhone (iOS Landscape, 60 FPS)** with a playable **Windows desktop demo** running directly from the same project.

## Repository Layout

- [`HANDOFF.md`](HANDOFF.md) — **Start here if you are an AI agent or developer continuing Phases 2–4.** Contains exact status, locked interfaces, Godot 4.3 verification commands, and remaining implementation checklist.
- [`docs/phase1_architecture.md`](docs/phase1_architecture.md) — Complete Godot 4 architecture specification, decoupled `Node2D` vs. `CanvasLayer` contracts, `LaneSimulator` design, iOS SafeArea math, and touch ergonomics.
- [`docs/evidence/`](docs/evidence/) — Phase 0 reverse-engineering reports ([`code_analysis.md`](docs/evidence/code_analysis.md), [`asset_analysis.md`](docs/evidence/asset_analysis.md)) and raw evidence dumps from `PC_PVZ-Fusion-4.2` (using `morluto/rea` + read-only IL2CPP & UnityFS inspection).
- [`pvz_fusion_godot/`](pvz_fusion_godot/) — Clean, self-contained Godot 4 project (`res://`).

## Current Milestone Status

- **Phase 0 (Reverse Engineering & Evidence)**: Complete & verified.
- **Phase 1 (Godot 4 Architecture, Typed Schemas, `EventBus`, `FusionRegistry`, `GameDataLoader`, `game_data.json`)**: Complete, user-approved, and passing under real Godot 4.3-stable headless validation.
- **Phases 2–4 & Windows Playable Demo**: Ready to build — see [`HANDOFF.md`](HANDOFF.md).

## Quick Verification (Godot 4.3-stable)

If `tools/godot/` is not present locally, download `Godot_v4.3-stable_win64.exe.zip` from [Godot 4.3-stable Releases](https://github.com/godotengine/godot/releases/tag/4.3-stable) and extract into `tools/godot/`.

```powershell
# Import project & verify zero GDScript strict-typing compile errors
.\tools\godot\Godot_v4.3-stable_win64_console.exe --headless --path pvz_fusion_godot --import --quit

# Run data/schema/fusion/almanac validation suite
.\tools\godot\Godot_v4.3-stable_win64_console.exe --headless --path pvz_fusion_godot --script res://tests/validate_game_data.gd
```
